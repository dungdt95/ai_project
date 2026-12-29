import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import '../../lyrics/domain/lyrics_data.dart';
import '../domain/sync_models.dart';
import 'lan_sync_server.dart';
import 'sync_local_store.dart';

class SyncException implements Exception {
  const SyncException(this.message);
  final String message;

  @override
  String toString() => message;
}

class LanSyncClient {
  LanSyncClient({
    Dio? dio,
    SyncLocalStore? store,
  })  : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 120),
              sendTimeout: const Duration(seconds: 120),
            )),
        _store = store ?? const HiveSyncLocalStore();

  final Dio _dio;
  final SyncLocalStore _store;

  /// Tìm các máy chủ Music Player đang bật trên cùng mạng Wi-Fi / LAN qua UDP.
  Future<List<SyncDeviceInfo>> discoverDevices({
    Duration timeout = const Duration(seconds: 3),
  }) async {
    RawDatagramSocket? socket;
    final found = <String, SyncDeviceInfo>{};
    try {
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      socket.broadcastEnabled = true;

      final sub = socket.listen((event) {
        if (event != RawSocketEvent.read) return;
        final dg = socket?.receive();
        if (dg == null) return;
        try {
          final text = utf8.decode(dg.data, allowMalformed: true);
          final decoded = jsonDecode(text);
          if (decoded is! Map || decoded['app'] != 'music_player') return;
          final info = SyncDeviceInfo.fromJson(
            decoded,
            fallbackHost: dg.address.address,
          );
          if (info != null) {
            found['${info.host}:${info.port}'] = info;
          }
        } catch (_) {}
      });

      final probe = utf8.encode(LanSyncServer.discoverMagic);
      final targets = <InternetAddress>{
        InternetAddress('255.255.255.255'),
      };
      // Gửi thêm broadcast theo subnet /24 của từng IP cục bộ để tăng tỷ lệ nhận trên Windows/Android.
      for (final ip in await getLocalIpv4Addresses()) {
        final parts = ip.split('.');
        if (parts.length == 4) {
          targets.add(
            InternetAddress('${parts[0]}.${parts[1]}.${parts[2]}.255'),
          );
        }
      }
      for (final addr in targets) {
        try {
          socket.send(probe, addr, LanSyncServer.discoveryPort);
        } catch (_) {}
      }

      await Future<void>.delayed(timeout);
      await sub.cancel();
    } catch (e) {
      debugPrint('Tìm thiết bị LAN lỗi: $e');
    } finally {
      socket?.close();
    }
    return found.values.toList();
  }

  Future<SyncManifest> buildLocalManifest() => _store.buildManifest();

  Future<SyncManifest> fetchRemoteManifest({
    required String host,
    required int port,
    required String pin,
    CancelToken? cancelToken,
  }) async {
    final cleanHost = host.trim();
    if (cleanHost.isEmpty) {
      throw const SyncException('Vui lòng nhập địa chỉ IP máy chủ.');
    }
    if (port <= 0 || port > 65535) {
      throw const SyncException('Cổng kết nối không hợp lệ.');
    }
    if (pin.trim().isEmpty) {
      throw const SyncException('Vui lòng nhập mã PIN đồng bộ.');
    }

    final baseUrl = 'http://$cleanHost:$port';
    try {
      final res = await _dio.get<Object?>(
        '$baseUrl/api/manifest',
        options: Options(headers: {'X-Sync-Pin': pin.trim()}),
        cancelToken: cancelToken,
      );
      final raw =
          res.data is String ? jsonDecode(res.data as String) : res.data;
      return SyncManifest.fromJson(raw);
    } on DioException catch (e) {
      throw SyncException(_friendlyDioError(e, cleanHost, port));
    } on FormatException catch (e) {
      throw SyncException(e.message);
    } catch (e) {
      throw SyncException('Không đọc được danh sách nhạc từ máy chủ: $e');
    }
  }

  Future<({SyncManifest local, SyncManifest remote, SyncPlan plan})>
      previewSync({
    required String host,
    required int port,
    required String pin,
    required SyncDirection direction,
    CancelToken? cancelToken,
  }) async {
    final results = await Future.wait([
      buildLocalManifest(),
      fetchRemoteManifest(
        host: host,
        port: port,
        pin: pin,
        cancelToken: cancelToken,
      ),
    ]);
    final local = results[0];
    final remote = results[1];
    final plan = computeSyncPlan(
      local: local,
      remote: remote,
      direction: direction,
    );
    return (local: local, remote: remote, plan: plan);
  }

  Future<SyncSummary> executeSync({
    required String host,
    required int port,
    required String pin,
    required SyncDirection direction,
    void Function(SyncProgress progress)? onProgress,
    CancelToken? cancelToken,
  }) async {
    final cleanHost = host.trim();
    final cleanPin = pin.trim();
    final baseUrl = 'http://$cleanHost:$port';
    final headers = {'X-Sync-Pin': cleanPin};

    onProgress?.call(const SyncProgress(
      stage: 'Đang kiểm tra thay đổi...',
      completed: 0,
      total: 0,
    ));

    final ({SyncManifest local, SyncManifest remote, SyncPlan plan}) preview;
    try {
      preview = await previewSync(
        host: cleanHost,
        port: port,
        pin: cleanPin,
        direction: direction,
        cancelToken: cancelToken,
      );
    } on SyncException {
      if (cancelToken?.isCancelled ?? false) {
        return const SyncSummary(
          downloadedSongs: 0,
          uploadedSongs: 0,
          updatedSongs: 0,
          syncedPlaylists: 0,
          syncedLyrics: 0,
          cancelled: true,
        );
      }
      rethrow;
    }
    final plan = preview.plan;
    final totalSteps = plan.totalTransfers + 1;
    var doneSteps = 0;

    var downloadedSongs = 0;
    var uploadedSongs = 0;
    var cancelled = false;
    final errors = <String>[];
    final uploadedItems = <SyncSongItem>[];

    // 1. Tải các bài hát thiếu từ máy chủ về máy này.
    for (final song in plan.songsToDownload) {
      if (cancelToken?.isCancelled ?? false) {
        cancelled = true;
        break;
      }
      onProgress?.call(SyncProgress(
        stage: 'Đang tải về',
        completed: doneSteps,
        total: totalSteps,
        currentItem: song.title,
      ));
      try {
        final audioPath = await _downloadAudio(
          baseUrl: baseUrl,
          headers: headers,
          song: song,
          cancelToken: cancelToken,
        );
        String? artPath;
        if (song.hasArtwork) {
          artPath = await _downloadArtwork(
            baseUrl: baseUrl,
            headers: headers,
            songId: song.id,
            cancelToken: cancelToken,
          );
        }
        await _store.saveDownloadedSong(song, audioPath, artPath);
        downloadedSongs++;
      } on DioException catch (e) {
        if (CancelToken.isCancel(e)) {
          cancelled = true;
          break;
        }
        errors.add('Tải "${song.title}" thất bại: '
            '${_friendlyDioError(e, cleanHost, port)}');
      } catch (e) {
        errors.add('Tải "${song.title}" thất bại: $e');
      }
      doneSteps++;
    }

    // 2. Gửi các bài hát thiếu từ máy này lên máy chủ.
    if (!cancelled) {
      for (final song in plan.songsToUpload) {
        if (cancelToken?.isCancelled ?? false) {
          cancelled = true;
          break;
        }
        onProgress?.call(SyncProgress(
          stage: 'Đang gửi lên máy chủ',
          completed: doneSteps,
          total: totalSteps,
          currentItem: song.title,
        ));
        try {
          await _uploadSong(
            baseUrl: baseUrl,
            headers: headers,
            song: song,
            cancelToken: cancelToken,
          );
          uploadedItems.add(song);
          uploadedSongs++;
        } on DioException catch (e) {
          if (CancelToken.isCancel(e)) {
            cancelled = true;
            break;
          }
          errors.add('Gửi "${song.title}" thất bại: '
              '${_friendlyDioError(e, cleanHost, port)}');
        } catch (e) {
          errors.add('Gửi "${song.title}" thất bại: $e');
        }
        doneSteps++;
      }
    }

    // 3. Áp dụng cập nhật metadata, playlist và lời bài hát.
    var updatedSongs = 0;
    var syncedPlaylists = 0;
    var syncedLyrics = 0;

    if (!cancelled) {
      onProgress?.call(SyncProgress(
        stage: 'Đang gộp playlist & lời bài hát...',
        completed: doneSteps,
        total: totalSteps,
      ));

      final localPlaylists = [
        ...plan.playlistsToPull,
        ...plan.playlistsToMerge
      ];
      await _store.applyLocalMerge(
        songUpdates: plan.localSongUpdates,
        playlists: localPlaylists,
        lyrics: plan.lyricsToPull,
      );
      updatedSongs += plan.localSongUpdates.length;
      syncedPlaylists += localPlaylists.length;
      syncedLyrics += plan.lyricsToPull.length;

      final remotePlaylists = <SyncPlaylistItem>[
        ...plan.playlistsToPush,
        for (final pl in plan.playlistsToMerge)
          SyncPlaylistItem(
            id: plan.localToRemotePlaylistId[pl.id] ?? pl.id,
            name: pl.name,
            songIds: _mapSongIds(pl.songIds, plan.localToRemoteSongId),
            createdAtMs: pl.createdAtMs,
          ),
      ];

      final hasServerChanges = uploadedItems.isNotEmpty ||
          plan.remoteSongUpdates.isNotEmpty ||
          remotePlaylists.isNotEmpty ||
          plan.lyricsToPush.isNotEmpty;

      if (hasServerChanges) {
        try {
          await _dio.post<Object?>(
            '$baseUrl/api/merge',
            data: {
              'songsToAdd': uploadedItems.map((s) => s.toJson()).toList(),
              'songUpdates':
                  plan.remoteSongUpdates.map((u) => u.toJson()).toList(),
              'playlists': remotePlaylists.map((p) => p.toJson()).toList(),
              'lyrics': {
                for (final e in plan.lyricsToPush.entries)
                  e.key: e.value.toMap(),
              },
            },
            options: Options(headers: headers),
            cancelToken: cancelToken,
          );
          updatedSongs += plan.remoteSongUpdates.length;
          syncedPlaylists += plan.playlistsToPush.length;
          syncedLyrics += plan.lyricsToPush.length;
        } on DioException catch (e) {
          if (CancelToken.isCancel(e)) {
            cancelled = true;
          } else {
            errors.add('Cập nhật metadata lên máy chủ thất bại: '
                '${_friendlyDioError(e, cleanHost, port)}');
          }
        }
      }
      doneSteps++;
    }

    onProgress?.call(SyncProgress(
      stage: cancelled ? 'Đã huỷ đồng bộ' : 'Hoàn tất đồng bộ',
      completed: totalSteps,
      total: totalSteps,
    ));

    return SyncSummary(
      downloadedSongs: downloadedSongs,
      uploadedSongs: uploadedSongs,
      updatedSongs: updatedSongs,
      syncedPlaylists: syncedPlaylists,
      syncedLyrics: syncedLyrics,
      errors: errors,
      cancelled: cancelled,
    );
  }

  Future<String> _downloadAudio({
    required String baseUrl,
    required Map<String, String> headers,
    required SyncSongItem song,
    CancelToken? cancelToken,
  }) async {
    final encodedId = Uri.encodeComponent(song.id);
    final res = await _dio.get<ResponseBody>(
      '$baseUrl/api/audio/$encodedId',
      options: Options(
        headers: headers,
        responseType: ResponseType.stream,
      ),
      cancelToken: cancelToken,
    );
    final body = res.data;
    if (body == null) {
      throw const SyncException('Máy chủ không trả về dữ liệu file nhạc.');
    }

    final headerName = res.headers.value('x-file-name');
    var preferredName = song.fileName;
    if (headerName != null && headerName.trim().isNotEmpty) {
      try {
        preferredName = Uri.decodeComponent(headerName);
      } catch (_) {
        preferredName = headerName;
      }
    }

    final targetPath = await _store.prepareDownloadedAudioPath(
      preferredName,
      song.id,
    );
    await _writeStreamToFile(body.stream, targetPath);
    return targetPath;
  }

  Future<String?> _downloadArtwork({
    required String baseUrl,
    required Map<String, String> headers,
    required String songId,
    CancelToken? cancelToken,
  }) async {
    try {
      final encodedId = Uri.encodeComponent(songId);
      final res = await _dio.get<ResponseBody>(
        '$baseUrl/api/artwork/$encodedId',
        options: Options(
          headers: headers,
          responseType: ResponseType.stream,
        ),
        cancelToken: cancelToken,
      );
      final body = res.data;
      if (body == null) return null;
      final targetPath = await _store.prepareDownloadedArtworkPath(songId);
      await _writeStreamToFile(body.stream, targetPath);
      return targetPath;
    } catch (e) {
      // Lỗi ảnh bìa không được làm hỏng luồng tải bài hát.
      debugPrint('Không tải được ảnh bìa $songId: $e');
      return null;
    }
  }

  Future<void> _uploadSong({
    required String baseUrl,
    required Map<String, String> headers,
    required SyncSongItem song,
    CancelToken? cancelToken,
  }) async {
    final audioPath = await _store.getAudioFilePath(song.id);
    if (audioPath == null) {
      throw const SyncException('Không tìm thấy file nhạc trên máy.');
    }
    final audioFile = File(audioPath);
    final length = await audioFile.length();
    final encodedId = Uri.encodeComponent(song.id);
    final fileName =
        song.fileName.isNotEmpty ? song.fileName : p.basename(audioPath);

    await _dio.post<Object?>(
      '$baseUrl/api/audio/$encodedId',
      data: audioFile.openRead(),
      options: Options(
        headers: {
          ...headers,
          Headers.contentLengthHeader: length,
          'Content-Type': 'application/octet-stream',
          'X-File-Name': Uri.encodeComponent(fileName),
        },
      ),
      cancelToken: cancelToken,
    );

    final artPath = await _store.getArtworkFilePath(song.id);
    if (artPath != null) {
      try {
        final artFile = File(artPath);
        final artLength = await artFile.length();
        await _dio.post<Object?>(
          '$baseUrl/api/artwork/$encodedId',
          data: artFile.openRead(),
          options: Options(
            headers: {
              ...headers,
              Headers.contentLengthHeader: artLength,
              'Content-Type': 'image/jpeg',
            },
          ),
          cancelToken: cancelToken,
        );
      } catch (e) {
        debugPrint('Không gửi được ảnh bìa ${song.id}: $e');
      }
    }
  }

  Future<void> _writeStreamToFile(
    Stream<List<int>> stream,
    String targetPath,
  ) async {
    final partFile = File('$targetPath.part');
    final sink = partFile.openWrite();
    try {
      await for (final chunk in stream) {
        sink.add(chunk);
      }
      await sink.flush();
      await sink.close();
      final finalFile = File(targetPath);
      if (await finalFile.exists()) {
        await finalFile.delete();
      }
      await partFile.rename(targetPath);
    } catch (e) {
      try {
        await sink.close();
      } catch (_) {}
      if (await partFile.exists()) {
        await partFile.delete();
      }
      rethrow;
    }
  }

  List<String> _mapSongIds(List<String> ids, Map<String, String> mapping) {
    final seen = <String>{};
    return [
      for (final id in ids)
        if (seen.add(mapping[id] ?? id)) mapping[id] ?? id,
    ];
  }

  String _friendlyDioError(DioException e, String host, int port) {
    if (CancelToken.isCancel(e)) {
      return 'Đã huỷ đồng bộ.';
    }
    final status = e.response?.statusCode;
    if (status == 401) {
      return 'Sai mã PIN. Vui lòng kiểm tra lại mã PIN trên máy chủ.';
    }
    if (status == 403) {
      return 'Yêu cầu bị từ chối vì đường dẫn không hợp lệ.';
    }
    if (status != null && status >= 500) {
      return 'Máy chủ gặp lỗi (mã $status). Vui lòng thử lại.';
    }
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.sendTimeout ||
        e.type == DioExceptionType.receiveTimeout) {
      return 'Quá thời gian kết nối tới máy chủ ($host:$port).';
    }
    if (e.type == DioExceptionType.connectionError) {
      return 'Không kết nối được máy chủ $host:$port. Hãy kiểm tra cùng mạng Wi-Fi và tường lửa.';
    }
    return 'Không kết nối được máy chủ ($host:$port).';
  }
}

/// Không sử dụng trực tiếp bên ngoài; giữ để export tiện ích cho test.
typedef SyncLyricsMap = Map<String, LyricsEntry>;
