import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/release_info.dart';

/// Factory tạo [HttpClient] để có thể thay thế trong unit test.
typedef HttpClientFactory = HttpClient Function();

/// Lỗi xảy ra khi tải hoặc phân tích `manifest.json`.
class ManifestFetchException implements Exception {
  const ManifestFetchException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() => message;
}

/// Giao diện tải thông tin phát hành từ manifest từ xa.
abstract class ManifestClient {
  Future<ReleaseInfo> fetchRelease({
    required String manifestUrl,
    required String appId,
    required Duration timeout,
  });
}

/// Triển khai [ManifestClient] dùng `dart:io` [HttpClient].
class HttpManifestClient implements ManifestClient {
  HttpManifestClient({
    HttpClientFactory? httpClientFactory,
    int maxRedirects = 5,
    DateTime Function()? clock,
  })  : _httpClientFactory = httpClientFactory ?? HttpClient.new,
        _maxRedirects = maxRedirects,
        _clock = clock ?? DateTime.now;

  final HttpClientFactory _httpClientFactory;
  final int _maxRedirects;
  final DateTime Function() _clock;

  @override
  Future<ReleaseInfo> fetchRelease({
    required String manifestUrl,
    required String appId,
    required Duration timeout,
  }) async {
    final initialUri = Uri.tryParse(manifestUrl.trim());
    if (initialUri == null ||
        (initialUri.scheme != 'https' && initialUri.scheme != 'http') ||
        initialUri.host.isEmpty) {
      throw const ManifestFetchException(
        'Địa chỉ tệp thông tin cập nhật không hợp lệ.',
      );
    }

    // Gắn tham số phá cache CDN (GitHub raw cache max-age=300s) để luôn nhận bản manifest mới nhất.
    final bustUri = initialUri.replace(
      queryParameters: <String, String>{
        ...initialUri.queryParameters,
        't': _clock().millisecondsSinceEpoch.toString(),
      },
    );

    final client = _httpClientFactory();
    client.connectionTimeout = timeout;

    try {
      return await _executeWithTimeout(
        client: client,
        initialUri: bustUri,
        appId: appId,
        timeout: timeout,
      );
    } on TimeoutException catch (e) {
      throw ManifestFetchException(
        'Hết thời gian chờ kết nối tới máy chủ cập nhật.',
        cause: e,
      );
    } on SocketException catch (e) {
      throw ManifestFetchException(
        'Không có kết nối mạng hoặc không thể truy cập máy chủ cập nhật.',
        cause: e,
      );
    } on HttpException catch (e) {
      throw ManifestFetchException(
        'Lỗi kết nối HTTP khi kiểm tra cập nhật.',
        cause: e,
      );
    } on FormatException catch (e) {
      throw ManifestFetchException(
        e.message.isNotEmpty
            ? e.message
            : 'Dữ liệu thông tin cập nhật không đúng định dạng.',
        cause: e,
      );
    } on ManifestFetchException {
      rethrow;
    } catch (e) {
      throw ManifestFetchException(
        'Không thể kiểm tra cập nhật lúc này.',
        cause: e,
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<ReleaseInfo> _executeWithTimeout({
    required HttpClient client,
    required Uri initialUri,
    required String appId,
    required Duration timeout,
  }) async {
    Future<ReleaseInfo> run() async {
      var currentUri = initialUri;
      for (var redirectCount = 0;
          redirectCount <= _maxRedirects;
          redirectCount++) {
        final request = await client.getUrl(currentUri);
        request.followRedirects = false;
        request.headers.set(HttpHeaders.acceptHeader, 'application/json');
        request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');

        final response = await request.close();
        if (_isRedirect(response.statusCode)) {
          final location = response.headers.value(HttpHeaders.locationHeader);
          await response.drain<void>();
          if (location == null || location.trim().isEmpty) {
            throw const ManifestFetchException(
              'Máy chủ chuyển hướng thiếu địa chỉ đích.',
            );
          }
          final nextUri = currentUri.resolve(location.trim());
          if (nextUri.scheme != 'https' && nextUri.scheme != 'http') {
            throw const ManifestFetchException(
              'Giao thức chuyển hướng không được hỗ trợ.',
            );
          }
          currentUri = nextUri;
          continue;
        }

        if (response.statusCode != HttpStatus.ok) {
          await response.drain<void>();
          throw ManifestFetchException(
            'Máy chủ cập nhật phản hồi mã lỗi ${response.statusCode}.',
          );
        }

        final body = await utf8.decodeStream(response);
        final decoded = jsonDecode(body);
        if (decoded is! Map) {
          throw const FormatException(
            'Tệp manifest cập nhật phải là một đối tượng JSON.',
          );
        }
        final rootMap = Map<String, dynamic>.from(decoded);
        return ReleaseInfo.fromManifestJson(rootMap, appId);
      }

      throw const ManifestFetchException(
        'Quá số lần chuyển hướng khi tải thông tin cập nhật.',
      );
    }

    return run().timeout(timeout);
  }

  bool _isRedirect(int statusCode) {
    return statusCode == HttpStatus.movedPermanently ||
        statusCode == HttpStatus.found ||
        statusCode == HttpStatus.seeOther ||
        statusCode == HttpStatus.temporaryRedirect ||
        statusCode == HttpStatus.permanentRedirect;
  }
}
