import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';

import '../models/release_info.dart';
import '../models/update_check_result.dart';
import 'manifest_client.dart';

/// Token hỗ trợ hủy quá trình tải APK đang diễn ra.
class DownloadCancelToken {
  bool _isCancelled = false;
  final List<void Function()> _listeners = [];

  bool get isCancelled => _isCancelled;

  void cancel() {
    if (_isCancelled) {
      return;
    }
    _isCancelled = true;
    final snapshot = List<void Function()>.of(_listeners);
    _listeners.clear();
    for (final listener in snapshot) {
      listener();
    }
  }

  void onCancel(void Function() listener) {
    if (_isCancelled) {
      listener();
      return;
    }
    _listeners.add(listener);
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }
}

/// Ngoại lệ khi người dùng chủ động hủy tải xuống.
class DownloadCancelledException implements Exception {
  const DownloadCancelledException();

  @override
  String toString() => 'Đã hủy tải bản cập nhật.';
}

/// Lỗi xảy ra trong quá trình tải hoặc kiểm tra toàn vẹn tệp APK.
class ApkDownloadException implements Exception {
  const ApkDownloadException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() => message;
}

/// Giao diện tải và kiểm tra SHA-256 cho tệp APK.
abstract class ApkDownloader {
  Future<File> downloadAndVerify({
    required ReleaseInfo release,
    required Directory cacheRootDir,
    required Duration timeout,
    DownloadCancelToken? cancelToken,
    void Function(DownloadProgress progress)? onProgress,
  });
}

/// Xóa các tệp APK và tệp tải dở (`.apk`, `.apk.part`) trong [dir].
Future<void> cleanupOldApks(
  Directory dir, {
  String? keepFileName,
}) async {
  if (!await dir.exists()) {
    return;
  }

  await for (final entity in dir.list(followLinks: false)) {
    if (entity is! File) {
      continue;
    }
    final name = _fileNameOf(entity.path);
    if (keepFileName != null && name == keepFileName) {
      continue;
    }
    if (name.endsWith('.apk') || name.endsWith('.apk.part')) {
      try {
        await entity.delete();
      } on FileSystemException {
        // Bỏ qua nếu tệp đang bị khóa hoặc đã được xóa trước đó.
      }
    }
  }
}

String _fileNameOf(String path) {
  final normalized = path.replaceAll('\\', '/');
  final index = normalized.lastIndexOf('/');
  return index == -1 ? normalized : normalized.substring(index + 1);
}

/// Triển khai [ApkDownloader] dùng `dart:io` [HttpClient] và `crypto` SHA-256 streaming.
class HttpApkDownloader implements ApkDownloader {
  HttpApkDownloader({
    HttpClientFactory? httpClientFactory,
    int maxRedirects = 5,
  })  : _httpClientFactory = httpClientFactory ?? HttpClient.new,
        _maxRedirects = maxRedirects;

  final HttpClientFactory _httpClientFactory;
  final int _maxRedirects;

  @override
  Future<File> downloadAndVerify({
    required ReleaseInfo release,
    required Directory cacheRootDir,
    required Duration timeout,
    DownloadCancelToken? cancelToken,
    void Function(DownloadProgress progress)? onProgress,
  }) async {
    if (cancelToken?.isCancelled == true) {
      throw const DownloadCancelledException();
    }

    final initialUri = Uri.tryParse(release.apkUrl);
    if (initialUri == null ||
        (initialUri.scheme != 'https' && initialUri.scheme != 'http') ||
        initialUri.host.isEmpty) {
      throw const ApkDownloadException('Đường dẫn tải APK không hợp lệ.');
    }

    final updatesDir = Directory(
      '${cacheRootDir.path}${Platform.pathSeparator}app_updater',
    );
    if (!await updatesDir.exists()) {
      await updatesDir.create(recursive: true);
    }

    final safeAppId = release.appId.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final fileName = '$safeAppId-${release.buildNumber}.apk';
    final finalFile = File(
      '${updatesDir.path}${Platform.pathSeparator}$fileName',
    );
    final partFile = File(
      '${updatesDir.path}${Platform.pathSeparator}$fileName.part',
    );

    if (await finalFile.exists()) {
      final existingHash = await _computeFileSha256(finalFile);
      if (existingHash == release.sha256.toLowerCase()) {
        final existingSize = await finalFile.length();
        onProgress?.call(
          DownloadProgress(
            receivedBytes: existingSize,
            totalBytes: existingSize,
          ),
        );
        return finalFile;
      }
      await _deleteIfExists(finalFile);
    }

    await _deleteIfExists(partFile);

    final client = _httpClientFactory();
    client.connectionTimeout = timeout;

    void onCancel() {
      client.close(force: true);
    }

    cancelToken?.onCancel(onCancel);

    try {
      await _downloadWithRedirects(
        client: client,
        initialUri: initialUri,
        partFile: partFile,
        expectedSha256: release.sha256.toLowerCase(),
        fallbackSizeBytes: release.sizeBytes,
        timeout: timeout,
        cancelToken: cancelToken,
        onProgress: onProgress,
      );

      if (cancelToken?.isCancelled == true) {
        await _deleteIfExists(partFile);
        throw const DownloadCancelledException();
      }

      if (await finalFile.exists()) {
        await _deleteIfExists(finalFile);
      }
      await partFile.rename(finalFile.path);
      return finalFile;
    } on DownloadCancelledException {
      await _deleteIfExists(partFile);
      rethrow;
    } on TimeoutException catch (e) {
      await _deleteIfExists(partFile);
      if (cancelToken?.isCancelled == true) {
        throw const DownloadCancelledException();
      }
      throw ApkDownloadException(
        'Hết thời gian chờ khi tải bản cập nhật.',
        cause: e,
      );
    } on SocketException catch (e) {
      await _deleteIfExists(partFile);
      if (cancelToken?.isCancelled == true) {
        throw const DownloadCancelledException();
      }
      throw ApkDownloadException(
        'Mất kết nối mạng trong khi tải bản cập nhật.',
        cause: e,
      );
    } on HttpException catch (e) {
      await _deleteIfExists(partFile);
      if (cancelToken?.isCancelled == true) {
        throw const DownloadCancelledException();
      }
      throw ApkDownloadException(
        'Lỗi kết nối HTTP khi tải bản cập nhật.',
        cause: e,
      );
    } on ApkDownloadException {
      await _deleteIfExists(partFile);
      if (cancelToken?.isCancelled == true) {
        throw const DownloadCancelledException();
      }
      rethrow;
    } catch (e) {
      await _deleteIfExists(partFile);
      if (cancelToken?.isCancelled == true) {
        throw const DownloadCancelledException();
      }
      throw ApkDownloadException(
        'Không thể tải bản cập nhật. Vui lòng thử lại.',
        cause: e,
      );
    } finally {
      cancelToken?.removeListener(onCancel);
      client.close(force: true);
    }
  }

  Future<void> _downloadWithRedirects({
    required HttpClient client,
    required Uri initialUri,
    required File partFile,
    required String expectedSha256,
    required int fallbackSizeBytes,
    required Duration timeout,
    required DownloadCancelToken? cancelToken,
    required void Function(DownloadProgress progress)? onProgress,
  }) async {
    Future<void> run() async {
      var currentUri = initialUri;
      for (var redirectCount = 0;
          redirectCount <= _maxRedirects;
          redirectCount++) {
        if (cancelToken?.isCancelled == true) {
          throw const DownloadCancelledException();
        }

        final request = await client.getUrl(currentUri);
        request.followRedirects = false;

        final response = await request.close();
        if (_isRedirect(response.statusCode)) {
          final location = response.headers.value(HttpHeaders.locationHeader);
          await response.drain<void>();
          if (location == null || location.trim().isEmpty) {
            throw const ApkDownloadException(
              'Máy chủ chuyển hướng thiếu đường dẫn tệp APK.',
            );
          }
          final nextUri = currentUri.resolve(location.trim());
          if (nextUri.scheme != 'https' && nextUri.scheme != 'http') {
            throw const ApkDownloadException(
              'Giao thức chuyển hướng tải APK không được hỗ trợ.',
            );
          }
          currentUri = nextUri;
          continue;
        }

        if (response.statusCode != HttpStatus.ok) {
          await response.drain<void>();
          throw ApkDownloadException(
            'Không thể tải tệp APK (mã lỗi ${response.statusCode}).',
          );
        }

        final totalBytes = response.contentLength > 0
            ? response.contentLength
            : fallbackSizeBytes;
        await _streamResponseAndVerify(
          response: response,
          partFile: partFile,
          totalBytes: totalBytes,
          expectedSha256: expectedSha256,
          cancelToken: cancelToken,
          onProgress: onProgress,
        );
        return;
      }

      throw const ApkDownloadException(
        'Quá số lần chuyển hướng khi tải tệp APK.',
      );
    }

    await run().timeout(timeout);
  }

  Future<void> _streamResponseAndVerify({
    required HttpClientResponse response,
    required File partFile,
    required int totalBytes,
    required String expectedSha256,
    required DownloadCancelToken? cancelToken,
    required void Function(DownloadProgress progress)? onProgress,
  }) async {
    final fileSink = partFile.openWrite(mode: FileMode.writeOnly);
    final digestSink = _DigestAccumulatorSink();
    final hashInput = sha256.startChunkedConversion(digestSink);
    var receivedBytes = 0;
    var sinkClosed = false;

    Future<void> closeFileSink() async {
      if (sinkClosed) {
        return;
      }
      sinkClosed = true;
      try {
        await fileSink.flush();
      } finally {
        await fileSink.close();
      }
    }

    final completer = Completer<void>();
    late final StreamSubscription<List<int>> subscription;

    void cancelHandler() {
      subscription.cancel();
      if (!completer.isCompleted) {
        completer.completeError(const DownloadCancelledException());
      }
    }

    onProgress?.call(
      DownloadProgress(receivedBytes: 0, totalBytes: totalBytes),
    );

    subscription = response.listen(
      (chunk) {
        if (cancelToken?.isCancelled == true) {
          cancelHandler();
          return;
        }
        fileSink.add(chunk);
        hashInput.add(chunk);
        receivedBytes += chunk.length;
        onProgress?.call(
          DownloadProgress(
            receivedBytes: receivedBytes,
            totalBytes: totalBytes,
          ),
        );
      },
      onError: (Object error, StackTrace stackTrace) {
        if (!completer.isCompleted) {
          if (cancelToken?.isCancelled == true) {
            completer.completeError(const DownloadCancelledException());
          } else {
            completer.completeError(error, stackTrace);
          }
        }
      },
      onDone: () {
        if (!completer.isCompleted) {
          completer.complete();
        }
      },
      cancelOnError: true,
    );

    cancelToken?.onCancel(cancelHandler);

    try {
      await completer.future;
      await closeFileSink();
      hashInput.close();
    } catch (_) {
      await subscription.cancel();
      try {
        hashInput.close();
      } catch (_) {}
      try {
        await closeFileSink();
      } catch (_) {}
      rethrow;
    } finally {
      cancelToken?.removeListener(cancelHandler);
    }

    final actualSha256 = digestSink.value?.toString().toLowerCase();
    if (actualSha256 != expectedSha256) {
      throw const ApkDownloadException(
        'Tệp cài đặt bị hỏng hoặc không khớp mã kiểm tra SHA-256.',
      );
    }
  }

  Future<String?> _computeFileSha256(File file) async {
    try {
      final digest = await sha256.bind(file.openRead()).first;
      return digest.toString().toLowerCase();
    } catch (_) {
      return null;
    }
  }

  Future<void> _deleteIfExists(File file) async {
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } on FileSystemException {
      // Bỏ qua lỗi dọn tệp tạm.
    }
  }

  bool _isRedirect(int statusCode) {
    return statusCode == HttpStatus.movedPermanently ||
        statusCode == HttpStatus.found ||
        statusCode == HttpStatus.seeOther ||
        statusCode == HttpStatus.temporaryRedirect ||
        statusCode == HttpStatus.permanentRedirect;
  }
}

class _DigestAccumulatorSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) {
    value = data;
  }

  @override
  void close() {}
}
