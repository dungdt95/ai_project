import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import '../../../core/storage/app_dirs.dart';
import '../../lyrics/domain/lyrics_data.dart';
import '../domain/sync_models.dart';
import 'sync_local_store.dart';

/// Máy chủ đồng bộ Wi-Fi / LAN (HTTP + UDP discovery).
class LanSyncServer {
  LanSyncServer({
    SyncLocalStore? store,
    this.onDataChanged,
    this.onLog,
  }) : _store = store ?? const HiveSyncLocalStore();

  static const int defaultPort = 45890;
  static const int discoveryPort = 45892;
  static const String discoverMagic = 'MUSIC_PLAYER_DISCOVER_V1';

  final SyncLocalStore _store;
  final void Function()? onDataChanged;
  final void Function(String message)? onLog;

  HttpServer? _httpServer;
  RawDatagramSocket? _udpSocket;
  int _port = defaultPort;
  String _pin = '';

  // Lưu tạm đường dẫn file vừa được client upload trước khi nhận POST /api/merge.
  final Map<String, String> _uploadedAudioPaths = {};
  final Map<String, String> _uploadedArtworkPaths = {};

  bool get isRunning => _httpServer != null;
  int get port => _port;
  String get pin => _pin;

  String get deviceName => HiveSyncLocalStore.resolveDeviceName();

  /// Mở máy chủ HTTP trên [preferredPort] (tự chuyển cổng khác nếu bị chiếm)
  /// và mở UDP discovery trên cổng [discoveryPort].
  Future<void> start({
    int preferredPort = defaultPort,
    String? customPin,
  }) async {
    if (_httpServer != null) return;
    _pin = (customPin != null && customPin.trim().isNotEmpty)
        ? customPin.trim()
        : generateSyncPin();
    _uploadedAudioPaths.clear();
    _uploadedArtworkPaths.clear();

    try {
      _httpServer = await HttpServer.bind(
        InternetAddress.anyIPv4,
        preferredPort,
      );
    } catch (_) {
      // Cổng mặc định đang bận -> fallback sang cổng trống bất kỳ do OS cấp.
      _httpServer = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    }
    _port = _httpServer!.port;
    _httpServer!.listen(
      _handleHttpRequest,
      onError: (Object e) => debugPrint('LAN HTTP server lỗi: $e'),
    );

    await _startUdpDiscovery();
    _log('Máy chủ đã bật trên cổng $_port (PIN: $_pin)');
  }

  /// Tạo mã PIN mới khi máy chủ đang chạy.
  void regeneratePin() {
    _pin = generateSyncPin();
    _log('Đã tạo mã PIN mới.');
  }

  Future<void> stop() async {
    _udpSocket?.close();
    _udpSocket = null;
    final server = _httpServer;
    _httpServer = null;
    if (server != null) {
      await server.close(force: true);
    }
    _uploadedAudioPaths.clear();
    _uploadedArtworkPaths.clear();
    _log('Đã tắt máy chủ đồng bộ.');
  }

  Future<void> _startUdpDiscovery() async {
    try {
      _udpSocket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        discoveryPort,
        reuseAddress: true,
      );
      _udpSocket!.broadcastEnabled = true;
      _udpSocket!.listen(
        (event) {
          if (event != RawSocketEvent.read) return;
          final dg = _udpSocket?.receive();
          if (dg == null) return;
          final msg = utf8.decode(dg.data, allowMalformed: true).trim();
          if (msg != discoverMagic) return;
          final payload = utf8.encode(jsonEncode({
            'app': 'music_player',
            'deviceName': deviceName,
            'platform': Platform.operatingSystem,
            'port': _port,
          }));
          _udpSocket?.send(payload, dg.address, dg.port);
        },
        onError: (Object e) => debugPrint('UDP discovery lỗi: $e'),
      );
    } catch (e) {
      // Lỗi bind UDP (trùng cổng hoặc bị chặn) không được làm sập HTTP server.
      debugPrint('Không mở được UDP discovery cổng $discoveryPort: $e');
    }
  }

  Future<void> _handleHttpRequest(HttpRequest request) async {
    try {
      final path = request.uri.path;
      final method = request.method.toUpperCase();

      if (method == 'GET' && path == '/api/ping') {
        await _sendJson(request.response, HttpStatus.ok, {
          'app': 'music_player',
          'deviceName': deviceName,
          'platform': Platform.operatingSystem,
          'version': SyncManifest.currentVersion,
          'port': _port,
        });
        return;
      }

      if (!path.startsWith('/api/')) {
        await _sendJson(request.response, HttpStatus.notFound, {
          'error': 'Đường dẫn không tồn tại.',
        });
        return;
      }

      // Xác thực mọi endpoint /api/* (trừ /api/ping) bằng header X-Sync-Pin.
      final reqPin = request.headers.value('x-sync-pin') ?? '';
      if (reqPin != _pin) {
        await _sendJson(request.response, HttpStatus.unauthorized, {
          'error': 'Sai mã PIN đồng bộ.',
        });
        return;
      }

      if (method == 'GET' && path == '/api/manifest') {
        final manifest = await _store.buildManifest();
        await _sendJson(request.response, HttpStatus.ok, manifest.toJson());
        _log('Đã gửi danh sách thư viện (${manifest.songs.length} bài).');
        return;
      }

      if (path.startsWith('/api/audio/')) {
        final songId = _decodeSegment(path.substring('/api/audio/'.length));
        if (songId == null) {
          await _sendJson(request.response, HttpStatus.badRequest, {
            'error': 'Thiếu mã bài hát.',
          });
          return;
        }
        if (method == 'GET') {
          await _handleGetAudio(request, songId);
          return;
        }
        if (method == 'POST') {
          await _handlePostAudio(request, songId);
          return;
        }
      }

      if (path.startsWith('/api/artwork/')) {
        final songId = _decodeSegment(path.substring('/api/artwork/'.length));
        if (songId == null) {
          await _sendJson(request.response, HttpStatus.badRequest, {
            'error': 'Thiếu mã bài hát.',
          });
          return;
        }
        if (method == 'GET') {
          await _handleGetArtwork(request, songId);
          return;
        }
        if (method == 'POST') {
          await _handlePostArtwork(request, songId);
          return;
        }
      }

      if (method == 'POST' && path == '/api/merge') {
        await _handlePostMerge(request);
        return;
      }

      await _sendJson(request.response, HttpStatus.notFound, {
        'error': 'Endpoint không được hỗ trợ.',
      });
    } catch (e) {
      debugPrint('Lỗi xử lý request LAN: $e');
      try {
        await _sendJson(request.response, HttpStatus.internalServerError, {
          'error': 'Lỗi máy chủ nội bộ.',
        });
      } catch (_) {}
    }
  }

  Future<void> _handleGetAudio(HttpRequest request, String songId) async {
    final filePath = await _store.getAudioFilePath(songId);
    if (filePath == null) {
      await _sendJson(request.response, HttpStatus.notFound, {
        'error': 'Không tìm thấy file nhạc.',
      });
      return;
    }
    final file = File(filePath);
    final length = await file.length();
    request.response.statusCode = HttpStatus.ok;
    request.response.headers.contentType = ContentType.binary;
    request.response.headers.contentLength = length;
    request.response.headers.set(
      'X-File-Name',
      Uri.encodeComponent(p.basename(filePath)),
    );
    await file.openRead().pipe(request.response);
  }

  Future<void> _handleGetArtwork(HttpRequest request, String songId) async {
    final artPath = await _store.getArtworkFilePath(songId);
    if (artPath == null) {
      await _sendJson(request.response, HttpStatus.notFound, {
        'error': 'Không có ảnh bìa.',
      });
      return;
    }
    final file = File(artPath);
    final length = await file.length();
    request.response.statusCode = HttpStatus.ok;
    request.response.headers.contentType = ContentType('image', 'jpeg');
    request.response.headers.contentLength = length;
    await file.openRead().pipe(request.response);
  }

  Future<void> _handlePostAudio(HttpRequest request, String songId) async {
    final rawHeader = request.headers.value('x-file-name') ?? '';
    var decodedName = rawHeader;
    if (rawHeader.isNotEmpty) {
      try {
        decodedName = Uri.decodeComponent(rawHeader);
      } catch (_) {}
    }
    final safeName = sanitizeSyncFileName(
      decodedName.trim().isEmpty ? '$songId.mp3' : decodedName,
    );
    final syncedDir = await AppDirs.syncedDir();
    var targetPath = p.join(syncedDir.path, safeName);
    if (!isAppOwnedFile(targetPath, syncedDir.path)) {
      await _sendJson(request.response, HttpStatus.forbidden, {
        'error': 'Đường dẫn file không hợp lệ.',
      });
      return;
    }

    if (await File(targetPath).exists()) {
      final base = p.basenameWithoutExtension(safeName);
      final ext = p.extension(safeName);
      for (var i = 1; i < 1000; i++) {
        final candidate = p.join(syncedDir.path, '${base}_$i$ext');
        if (!await File(candidate).exists()) {
          targetPath = candidate;
          break;
        }
      }
    }

    await _saveStreamToFile(request, targetPath);
    _uploadedAudioPaths[songId] = targetPath;
    _log('Đã nhận file nhạc: ${p.basename(targetPath)}');
    await _sendJson(request.response, HttpStatus.ok, {
      'saved': true,
      'fileName': p.basename(targetPath),
    });
  }

  Future<void> _handlePostArtwork(HttpRequest request, String songId) async {
    final artDir = await AppDirs.artworkDir();
    final safeId = sanitizeSyncFileName(songId);
    final targetPath = p.join(artDir.path, '$safeId.jpg');
    if (!isAppOwnedFile(targetPath, artDir.path)) {
      await _sendJson(request.response, HttpStatus.forbidden, {
        'error': 'Đường dẫn ảnh bìa không hợp lệ.',
      });
      return;
    }

    await _saveStreamToFile(request, targetPath);
    _uploadedArtworkPaths[songId] = targetPath;
    await _sendJson(request.response, HttpStatus.ok, {'saved': true});
  }

  Future<void> _handlePostMerge(HttpRequest request) async {
    final bodyStr = await utf8.decoder.bind(request).join();
    final Object? decoded;
    try {
      decoded = jsonDecode(bodyStr);
    } catch (_) {
      await _sendJson(request.response, HttpStatus.badRequest, {
        'error': 'Dữ liệu merge không đúng định dạng JSON.',
      });
      return;
    }
    if (decoded is! Map) {
      await _sendJson(request.response, HttpStatus.badRequest, {
        'error': 'Payload merge phải là JSON object.',
      });
      return;
    }

    final songsToAdd = <SyncSongItem>[];
    if (decoded['songsToAdd'] is List) {
      for (final raw in decoded['songsToAdd'] as List) {
        final item = SyncSongItem.fromJson(raw);
        if (item != null) songsToAdd.add(item);
      }
    }

    final songUpdates = <SyncSongMetadataUpdate>[];
    if (decoded['songUpdates'] is List) {
      for (final raw in decoded['songUpdates'] as List) {
        final u = SyncSongMetadataUpdate.fromJson(raw);
        if (u != null) songUpdates.add(u);
      }
    }

    final playlists = <SyncPlaylistItem>[];
    if (decoded['playlists'] is List) {
      for (final raw in decoded['playlists'] as List) {
        final pl = SyncPlaylistItem.fromJson(raw);
        if (pl != null) playlists.add(pl);
      }
    }

    final lyrics = <String, LyricsEntry>{};
    if (decoded['lyrics'] is Map) {
      for (final e in (decoded['lyrics'] as Map).entries) {
        if (e.key is! String) continue;
        final entry = LyricsEntry.fromMap(e.value);
        if (entry != null) lyrics[e.key as String] = entry;
      }
    }

    await _store.applyServerMerge(
      songsToAdd: songsToAdd,
      uploadedAudioPaths: Map<String, String>.from(_uploadedAudioPaths),
      uploadedArtworkPaths: Map<String, String>.from(_uploadedArtworkPaths),
      songUpdates: songUpdates,
      playlists: playlists,
      lyrics: lyrics,
    );
    _uploadedAudioPaths.clear();
    _uploadedArtworkPaths.clear();

    onDataChanged?.call();
    _log(
      'Đã đồng bộ: +${songsToAdd.length} bài, '
      '${songUpdates.length} cập nhật, '
      '${playlists.length} playlist, '
      '${lyrics.length} lời.',
    );
    await _sendJson(request.response, HttpStatus.ok, {'ok': true});
  }

  Future<void> _saveStreamToFile(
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

  String? _decodeSegment(String raw) {
    if (raw.isEmpty || raw.contains('/')) return null;
    try {
      final decoded = Uri.decodeComponent(raw).trim();
      return decoded.isEmpty ? null : decoded;
    } catch (_) {
      return null;
    }
  }

  Future<void> _sendJson(
    HttpResponse response,
    int statusCode,
    Map<String, dynamic> body,
  ) async {
    response.statusCode = statusCode;
    response.headers.contentType = ContentType.json;
    response.write(jsonEncode(body));
    await response.close();
  }

  void _log(String msg) => onLog?.call(msg);
}

/// Lấy danh sách địa chỉ IPv4 nội bộ của máy hiện tại, ưu tiên dải LAN
/// `192.168.`, `10.`, `172.`.
Future<List<String>> getLocalIpv4Addresses() async {
  try {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
    );
    final addresses = <String>[];
    for (final iface in interfaces) {
      for (final addr in iface.addresses) {
        final ip = addr.address;
        if (ip.startsWith('127.') || ip.startsWith('169.254.')) continue;
        if (!addresses.contains(ip)) addresses.add(ip);
      }
    }
    addresses.sort((a, b) => _lanPriority(a).compareTo(_lanPriority(b)));
    return addresses;
  } catch (e) {
    debugPrint('Không lấy được IP nội bộ: $e');
    return const [];
  }
}

int _lanPriority(String ip) {
  if (ip.startsWith('192.168.')) return 0;
  if (ip.startsWith('10.')) return 1;
  if (ip.startsWith('172.')) return 2;
  return 3;
}
