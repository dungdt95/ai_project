import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import '../features/lyrics/domain/lyrics_data.dart';
import '../features/sync/domain/sync_models.dart';
import 'pc_library_store.dart';
import 'pc_web_ui.dart';

/// Máy chủ HTTP + UDP Discovery thuần Dart cho chế độ PC Desktop Web UI & LAN Sync.
class PcMusicServer {
  PcMusicServer({
    required this.store,
    String? deviceName,
    this.onLog,
    YoutubeExplode? youtubeExplode,
    Dio? dio,
    Future<List<String>> Function()? localIpsProvider,
    Future<String?> Function()? folderPicker,
  })  : _deviceName = (deviceName != null && deviceName.trim().isNotEmpty)
            ? deviceName.trim()
            : resolvePcDeviceName(),
        _yt = youtubeExplode,
        _ownsYt = youtubeExplode == null,
        _dio = dio,
        _ownsDio = dio == null,
        _localIpsProvider = localIpsProvider ?? getPcLocalIpv4Addresses,
        _folderPicker = folderPicker;

  static const int defaultPort = 45890;
  static const int discoveryPort = 45892;
  static const String discoverMagic = 'MUSIC_PLAYER_DISCOVER_V1';

  final PcLibraryStore store;
  final String _deviceName;
  final void Function(String message)? onLog;
  final Future<List<String>> Function() _localIpsProvider;
  final Future<String?> Function()? _folderPicker;

  YoutubeExplode? _yt;
  final bool _ownsYt;
  Dio? _dio;
  final bool _ownsDio;

  HttpServer? _httpServer;
  RawDatagramSocket? _udpSocket;
  int _port = defaultPort;
  String _pin = '';

  final List<String> _syncLogs = [];
  final Map<String, String> _uploadedAudioPaths = {};
  final Map<String, String> _uploadedArtworkPaths = {};

  bool get isRunning => _httpServer != null;
  int get port => _port;
  String get pin => _pin;
  String get deviceName => _deviceName;
  List<String> get syncLogs => List.unmodifiable(_syncLogs);

  static String resolvePcDeviceName() {
    try {
      final host = Platform.localHostname.trim();
      if (host.isNotEmpty) return host;
    } catch (_) {}
    return 'Music Player PC';
  }

  /// Khởi động HTTP server trên [preferredPort] (fallback cổng trống nếu bị chiếm)
  /// và mở UDP discovery trên cổng [discoveryPort] (trừ khi [enableUdpDiscovery] = false).
  Future<void> start({
    int preferredPort = defaultPort,
    String? customPin,
    bool enableUdpDiscovery = true,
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
      _httpServer = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    }
    _port = _httpServer!.port;
    _httpServer!.listen(
      _handleHttpRequest,
      onError: (Object e) => _addLog('HTTP server lỗi: $e'),
    );

    if (enableUdpDiscovery) {
      await _startUdpDiscovery();
    }
    _addLog('Máy chủ đã bật trên cổng $_port (PIN: $_pin)');
  }

  String regeneratePin() {
    _pin = generateSyncPin();
    _addLog('Đã tạo mã PIN mới.');
    return _pin;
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
    if (_ownsYt) {
      _yt?.close();
      _yt = null;
    }
    if (_ownsDio) {
      _dio?.close();
      _dio = null;
    }
    _addLog('Đã tắt máy chủ.');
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
            'deviceName': _deviceName,
            'platform': 'windows',
            'port': _port,
          }));
          _udpSocket?.send(payload, dg.address, dg.port);
        },
        onError: (Object e) => _addLog('UDP discovery lỗi: $e'),
      );
    } catch (e) {
      _addLog('Không mở được UDP discovery cổng $discoveryPort: $e');
    }
  }

  Future<void> _handleHttpRequest(HttpRequest request) async {
    try {
      final path = request.uri.path;
      final method = request.method.toUpperCase();

      if (path.startsWith('/api/')) {
        await _handleApiRequest(request, method, path);
        return;
      }

      if (path == '/' || path.startsWith('/local/')) {
        if (!isLoopbackRequest(request)) {
          await _sendJson(request.response, HttpStatus.forbidden, {
            'error': 'Chỉ cho phép truy cập giao diện từ localhost.',
          });
          return;
        }
        await _handleLocalRequest(request, method, path);
        return;
      }

      await _sendJson(request.response, HttpStatus.notFound, {
        'error': 'Đường dẫn không tồn tại.',
      });
    } catch (e) {
      _addLog('Lỗi xử lý request: $e');
      try {
        await _sendJson(request.response, HttpStatus.internalServerError, {
          'error': 'Lỗi máy chủ nội bộ.',
        });
      } catch (_) {}
    }
  }

  // ── LAN Sync API (/api/*) ─────────────────────────────────────────────────

  Future<void> _handleApiRequest(
    HttpRequest request,
    String method,
    String path,
  ) async {
    if (method == 'GET' && path == '/api/ping') {
      await _sendJson(request.response, HttpStatus.ok, {
        'app': 'music_player',
        'deviceName': _deviceName,
        'platform': 'windows',
        'version': SyncManifest.currentVersion,
        'port': _port,
      });
      return;
    }

    final reqPin = request.headers.value('x-sync-pin') ?? '';
    if (reqPin != _pin) {
      await _sendJson(request.response, HttpStatus.unauthorized, {
        'error': 'Sai mã PIN đồng bộ.',
      });
      return;
    }

    if (method == 'GET' && path == '/api/manifest') {
      final manifest = await store.buildManifest(_deviceName);
      await _sendJson(request.response, HttpStatus.ok, manifest.toJson());
      _addLog('Đã gửi danh sách thư viện (${manifest.songs.length} bài).');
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
        await _handleGetAudio(request, songId, includeFileNameHeader: true);
        return;
      }
      if (method == 'POST') {
        await _handleApiPostAudio(request, songId);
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
        await _handleApiPostArtwork(request, songId);
        return;
      }
    }

    if (method == 'POST' && path == '/api/merge') {
      await _handleApiPostMerge(request);
      return;
    }

    await _sendJson(request.response, HttpStatus.notFound, {
      'error': 'Endpoint không được hỗ trợ.',
    });
  }

  Future<void> _handleApiPostAudio(HttpRequest request, String songId) async {
    final rawHeader = request.headers.value('x-file-name') ?? '';
    var decodedName = rawHeader;
    if (rawHeader.isNotEmpty) {
      try {
        decodedName = Uri.decodeComponent(rawHeader);
      } catch (_) {}
    }

    final String targetPath;
    try {
      targetPath = await store.prepareSyncedAudioPath(
        songId,
        decodedName.trim().isEmpty ? '$songId.mp3' : decodedName,
      );
    } on FormatException catch (e) {
      await _sendJson(request.response, HttpStatus.forbidden, {
        'error': e.message,
      });
      return;
    }

    await _saveStreamToFile(request, targetPath);
    _uploadedAudioPaths[songId] = targetPath;
    _addLog('Đã nhận file nhạc: ${p.basename(targetPath)}');
    await _sendJson(request.response, HttpStatus.ok, {
      'ok': true,
      'saved': true,
      'path': targetPath,
      'fileName': p.basename(targetPath),
    });
  }

  Future<void> _handleApiPostArtwork(HttpRequest request, String songId) async {
    final String targetPath;
    try {
      targetPath = await store.prepareArtworkPath(songId);
    } on FormatException catch (e) {
      await _sendJson(request.response, HttpStatus.forbidden, {
        'error': e.message,
      });
      return;
    }

    await _saveStreamToFile(request, targetPath);
    _uploadedArtworkPaths[songId] = targetPath;
    await _sendJson(request.response, HttpStatus.ok, {
      'ok': true,
      'saved': true,
      'path': targetPath,
    });
  }

  Future<void> _handleApiPostMerge(HttpRequest request) async {
    final decoded = await _readJsonBody(request);
    if (decoded == null) {
      await _sendJson(request.response, HttpStatus.badRequest, {
        'error': 'Payload merge phải là JSON object hợp lệ.',
      });
      return;
    }

    final result = await store.applyRemoteMerge(
      decoded,
      uploadedAudioPaths: Map<String, String>.from(_uploadedAudioPaths),
      uploadedArtworkPaths: Map<String, String>.from(_uploadedArtworkPaths),
    );
    _uploadedAudioPaths.clear();
    _uploadedArtworkPaths.clear();

    _addLog(
      'Đã đồng bộ: +${result.addedSongs} bài, '
      '${result.updatedSongs} cập nhật, '
      '${result.mergedPlaylists} playlist, '
      '${result.savedLyrics} lời.',
    );
    await _sendJson(request.response, HttpStatus.ok, {'ok': true});
  }

  // ── Localhost Desktop UI (/ & /local/*) ───────────────────────────────────

  Future<void> _handleLocalRequest(
    HttpRequest request,
    String method,
    String path,
  ) async {
    if (method == 'GET' && path == '/') {
      request.response.statusCode = HttpStatus.ok;
      request.response.headers.contentType = ContentType.html;
      request.response.write(buildPcWebUiHtml());
      await request.response.close();
      return;
    }

    if (method == 'GET' && path == '/local/state') {
      final ips = await _localIpsProvider();
      final songsJson = <Map<String, dynamic>>[];
      for (final s in store.songs) {
        var hasArt = false;
        final art = s.artworkPath;
        if (art != null && art.isNotEmpty) {
          try {
            hasArt = await File(art).exists();
          } catch (_) {}
        }
        songsJson.add(s.toClientJson(hasArtwork: hasArt));
      }
      await _sendJson(request.response, HttpStatus.ok, {
        'songs': songsJson,
        'playlists': store.playlists.map((pl) => pl.toJson()).toList(),
        'deviceName': _deviceName,
        'ips': ips,
        'port': _port,
        'pin': _pin,
        'syncLogs': _syncLogs,
        'musicDir': store.baseDir.path,
      });
      return;
    }

    if (method == 'GET' && path.startsWith('/local/audio/')) {
      final songId = _decodeSegment(path.substring('/local/audio/'.length));
      if (songId == null) {
        await _sendJson(request.response, HttpStatus.badRequest, {
          'error': 'Thiếu mã bài hát.',
        });
        return;
      }
      await _handleGetAudio(request, songId);
      return;
    }

    if (method == 'GET' && path.startsWith('/local/artwork/')) {
      final songId = _decodeSegment(path.substring('/local/artwork/'.length));
      if (songId == null) {
        await _sendJson(request.response, HttpStatus.badRequest, {
          'error': 'Thiếu mã bài hát.',
        });
        return;
      }
      await _handleGetArtwork(request, songId);
      return;
    }

    if (method == 'POST' && path == '/local/scan') {
      final body = await _readJsonBody(request, allowEmpty: true);
      final rawPath = body?['path'];
      var addedCount = 0;
      if (rawPath is String && rawPath.trim().isNotEmpty) {
        addedCount = await store.scanDirectory(rawPath.trim());
      } else {
        final dirs = _defaultMusicFolders(store.baseDir.path);
        for (final dirPath in dirs) {
          addedCount += await store.scanDirectory(dirPath);
        }
      }
      await _sendJson(request.response, HttpStatus.ok, {
        'addedCount': addedCount,
      });
      return;
    }

    if (method == 'POST' && path == '/local/pick-folder') {
      await _handlePickFolder(request);
      return;
    }

    if (method == 'POST' && path.startsWith('/local/favorite/')) {
      final songId = _decodeSegment(path.substring('/local/favorite/'.length));
      if (songId == null) {
        await _sendJson(request.response, HttpStatus.badRequest, {
          'error': 'Thiếu mã bài hát.',
        });
        return;
      }
      final updated = await store.toggleFavorite(songId);
      if (updated == null) {
        await _sendJson(request.response, HttpStatus.notFound, {
          'error': 'Không tìm thấy bài hát.',
        });
        return;
      }
      await _sendJson(request.response, HttpStatus.ok, {
        'ok': true,
        'isFavorite': updated.isFavorite,
      });
      return;
    }

    if (method == 'POST' && path.startsWith('/local/play/')) {
      final songId = _decodeSegment(path.substring('/local/play/'.length));
      if (songId == null) {
        await _sendJson(request.response, HttpStatus.badRequest, {
          'error': 'Thiếu mã bài hát.',
        });
        return;
      }
      final updated = await store.recordPlay(songId);
      if (updated == null) {
        await _sendJson(request.response, HttpStatus.notFound, {
          'error': 'Không tìm thấy bài hát.',
        });
        return;
      }
      await _sendJson(request.response, HttpStatus.ok, {
        'ok': true,
        'playCount': updated.playCount,
      });
      return;
    }

    if (method == 'DELETE' && path.startsWith('/local/song/')) {
      final songId = _decodeSegment(path.substring('/local/song/'.length));
      if (songId == null) {
        await _sendJson(request.response, HttpStatus.badRequest, {
          'error': 'Thiếu mã bài hát.',
        });
        return;
      }
      final deleteFile = request.uri.queryParameters['deleteFile'] == 'true';
      final ok = await store.removeSong(songId, deleteFile: deleteFile);
      if (!ok) {
        await _sendJson(request.response, HttpStatus.notFound, {
          'error': 'Không tìm thấy bài hát.',
        });
        return;
      }
      await _sendJson(request.response, HttpStatus.ok, {'ok': true});
      return;
    }

    if (method == 'POST' && path == '/local/playlist') {
      final body = await _readJsonBody(request);
      final name = body?['name'];
      if (name is! String || name.trim().isEmpty) {
        await _sendJson(request.response, HttpStatus.badRequest, {
          'error': 'Vui lòng nhập tên playlist.',
        });
        return;
      }
      final playlist = await store.createPlaylist(name);
      await _sendJson(request.response, HttpStatus.ok, {
        'ok': true,
        'playlist': playlist.toJson(),
      });
      return;
    }

    if (path.startsWith('/local/playlist/')) {
      await _handleLocalPlaylistRoutes(request, method, path);
      return;
    }

    if (path.startsWith('/local/lyrics/')) {
      final songId = _decodeSegment(path.substring('/local/lyrics/'.length));
      if (songId == null) {
        await _sendJson(request.response, HttpStatus.badRequest, {
          'error': 'Thiếu mã bài hát.',
        });
        return;
      }
      if (method == 'GET') {
        final entry = store.getLyrics(songId);
        await _sendJson(request.response, HttpStatus.ok, {
          'found': entry != null,
          'lyrics': entry?.toMap(),
        });
        return;
      }
      if (method == 'POST') {
        final body = await _readJsonBody(request);
        final raw = body?['raw'];
        if (raw is! String || raw.trim().isEmpty) {
          await _sendJson(request.response, HttpStatus.badRequest, {
            'error': 'Nội dung lời bài hát không được để trống.',
          });
          return;
        }
        final offsetRaw = body?['offsetMs'];
        final offsetMs = offsetRaw is num ? offsetRaw.toInt() : 0;
        final useSynced =
            body?['useSynced'] is bool ? body!['useSynced'] as bool : true;
        final source =
            body?['source'] is String ? body!['source'] as String : 'manual';
        final entry = LyricsEntry(
          raw: raw,
          offsetMs: offsetMs,
          useSynced: useSynced,
          source: source,
          updatedAtMs: DateTime.now().millisecondsSinceEpoch,
        );
        await store.saveLyrics(songId, entry);
        await _sendJson(request.response, HttpStatus.ok, {
          'ok': true,
          'lyrics': entry.toMap(),
        });
        return;
      }
    }

    if (method == 'GET' && path == '/local/youtube/search') {
      await _handleYoutubeSearch(request);
      return;
    }

    if (method == 'POST' && path == '/local/youtube/download') {
      await _handleYoutubeDownload(request);
      return;
    }

    if (method == 'POST' && path == '/local/sync/regenerate-pin') {
      final newPin = regeneratePin();
      await _sendJson(request.response, HttpStatus.ok, {
        'ok': true,
        'pin': newPin,
      });
      return;
    }

    await _sendJson(request.response, HttpStatus.notFound, {
      'error': 'Endpoint không được hỗ trợ.',
    });
  }

  Future<void> _handleLocalPlaylistRoutes(
    HttpRequest request,
    String method,
    String path,
  ) async {
    final rest = path.substring('/local/playlist/'.length);
    final segments = rest.split('/');
    if (segments.isEmpty || segments[0].isEmpty) {
      await _sendJson(request.response, HttpStatus.badRequest, {
        'error': 'Thiếu mã playlist.',
      });
      return;
    }

    final playlistId = _decodeSegment(segments[0]);
    if (playlistId == null) {
      await _sendJson(request.response, HttpStatus.badRequest, {
        'error': 'Mã playlist không hợp lệ.',
      });
      return;
    }

    if (segments.length == 1 && method == 'DELETE') {
      final ok = await store.deletePlaylist(playlistId);
      if (!ok) {
        await _sendJson(request.response, HttpStatus.notFound, {
          'error': 'Không tìm thấy playlist.',
        });
        return;
      }
      await _sendJson(request.response, HttpStatus.ok, {'ok': true});
      return;
    }

    if (segments.length == 2 && segments[1] == 'songs' && method == 'POST') {
      final body = await _readJsonBody(request);
      final songId = body?['songId'];
      if (songId is! String || songId.trim().isEmpty) {
        await _sendJson(request.response, HttpStatus.badRequest, {
          'error': 'Thiếu mã bài hát.',
        });
        return;
      }
      final ok = await store.addSongToPlaylist(playlistId, songId.trim());
      if (!ok) {
        await _sendJson(request.response, HttpStatus.notFound, {
          'error': 'Không tìm thấy playlist hoặc bài hát.',
        });
        return;
      }
      await _sendJson(request.response, HttpStatus.ok, {'ok': true});
      return;
    }

    if (segments.length == 3 && segments[1] == 'songs' && method == 'DELETE') {
      final songId = _decodeSegment(segments[2]);
      if (songId == null) {
        await _sendJson(request.response, HttpStatus.badRequest, {
          'error': 'Thiếu mã bài hát.',
        });
        return;
      }
      final ok = await store.removeSongFromPlaylist(playlistId, songId);
      if (!ok) {
        await _sendJson(request.response, HttpStatus.notFound, {
          'error': 'Không tìm thấy playlist.',
        });
        return;
      }
      await _sendJson(request.response, HttpStatus.ok, {'ok': true});
      return;
    }

    await _sendJson(request.response, HttpStatus.notFound, {
      'error': 'Endpoint playlist không được hỗ trợ.',
    });
  }

  Future<void> _handlePickFolder(HttpRequest request) async {
    final picker = _folderPicker;
    final String? selectedFolder;
    if (picker != null) {
      selectedFolder = await picker();
    } else if (Platform.isWindows) {
      selectedFolder = await _pickWindowsFolder();
    } else {
      await _sendJson(request.response, HttpStatus.notImplemented, {
        'error': 'Chỉ hỗ trợ hộp thoại chọn thư mục trên Windows.',
      });
      return;
    }

    if (selectedFolder == null || selectedFolder.trim().isEmpty) {
      await _sendJson(request.response, HttpStatus.ok, {
        'folder': null,
        'addedCount': 0,
        'cancelled': true,
      });
      return;
    }

    final cleanFolder = selectedFolder.trim();
    final addedCount = await store.scanDirectory(cleanFolder);
    await _sendJson(request.response, HttpStatus.ok, {
      'folder': cleanFolder,
      'addedCount': addedCount,
      'cancelled': false,
    });
  }

  Future<String?> _pickWindowsFolder() async {
    const script = r'[Console]::OutputEncoding = [System.Text.Encoding]::UTF8; '
        r'Add-Type -AssemblyName System.Windows.Forms; '
        r'$dlg = New-Object System.Windows.Forms.FolderBrowserDialog; '
        r'$dlg.Description = "Chọn thư mục chứa nhạc"; '
        r'$dlg.ShowNewFolderButton = $false; '
        r'if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { '
        r'  Write-Output $dlg.SelectedPath '
        r'}';
    final result = await Process.run(
      'powershell',
      ['-NoProfile', '-Sta', '-Command', script],
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
    if (result.exitCode != 0) return null;
    final out = (result.stdout as String).trim();
    return out.isEmpty ? null : out;
  }

  // ── YouTube Search & Download ─────────────────────────────────────────────

  YoutubeExplode get _youtube => _yt ??= YoutubeExplode();
  Dio get _httpClient => _dio ??= Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 20),
      ));

  Future<void> _handleYoutubeSearch(HttpRequest request) async {
    final query = (request.uri.queryParameters['q'] ?? '').trim();
    if (query.isEmpty) {
      await _sendJson(request.response, HttpStatus.badRequest, {
        'error': 'Vui lòng nhập từ khoá tìm kiếm.',
      });
      return;
    }

    try {
      final results = await _youtube.search
          .search(query)
          .timeout(const Duration(seconds: 20));
      final videos = results.whereType<Video>().take(20).map((v) {
        final dur = v.duration;
        return {
          'id': v.id.value,
          'title': v.title,
          'author': v.author,
          'durationMs': dur?.inMilliseconds ?? 0,
          'durationLabel': dur == null ? '' : _formatDuration(dur),
          'thumbnailUrl': v.thumbnails.mediumResUrl,
        };
      }).toList();
      await _sendJson(request.response, HttpStatus.ok, {'results': videos});
    } on TimeoutException {
      await _sendJson(request.response, HttpStatus.gatewayTimeout, {
        'error': 'Tìm kiếm YouTube quá thời gian. Vui lòng thử lại.',
      });
    } catch (e) {
      await _sendJson(request.response, HttpStatus.badGateway, {
        'error': _friendlyYoutubeError(e),
      });
    }
  }

  Future<void> _handleYoutubeDownload(HttpRequest request) async {
    final body = await _readJsonBody(request);
    final videoId = body?['videoId'];
    if (videoId is! String || videoId.trim().isEmpty) {
      await _sendJson(request.response, HttpStatus.badRequest, {
        'error': 'Thiếu mã video YouTube.',
      });
      return;
    }
    final cleanId = videoId.trim();

    try {
      var title =
          body?['title'] is String ? (body!['title'] as String).trim() : '';
      var author =
          body?['author'] is String ? (body!['author'] as String).trim() : '';
      var durationMs =
          body?['durationMs'] is num ? (body!['durationMs'] as num).toInt() : 0;
      var thumbUrl = body?['thumbnailUrl'] is String
          ? (body!['thumbnailUrl'] as String).trim()
          : '';

      if (title.isEmpty || author.isEmpty) {
        final video = await _youtube.videos
            .get(cleanId)
            .timeout(const Duration(seconds: 20));
        if (title.isEmpty) title = video.title;
        if (author.isEmpty) author = video.author;
        if (durationMs <= 0) durationMs = video.duration?.inMilliseconds ?? 0;
        if (thumbUrl.isEmpty) thumbUrl = video.thumbnails.highResUrl;
      }

      final manifest = await _youtube.videos.streamsClient
          .getManifest(cleanId)
          .timeout(const Duration(seconds: 35));
      final audioStreams = manifest.audioOnly.toList();
      if (audioStreams.isEmpty) {
        await _sendJson(request.response, HttpStatus.notFound, {
          'error': 'Không tìm thấy luồng âm thanh cho video này.',
        });
        return;
      }

      final mp4Streams = audioStreams
          .where((s) => s.container.name.toLowerCase() == 'mp4')
          .toList();
      final candidates = mp4Streams.isNotEmpty ? mp4Streams : audioStreams;
      final chosen = candidates.reduce(
        (a, b) => a.bitrate.bitsPerSecond >= b.bitrate.bitsPerSecond ? a : b,
      );

      final ext = chosen.container.name.toLowerCase() == 'mp4' ? 'm4a' : 'webm';
      final fileName = '${sanitizeSyncFileName(title)}.$cleanId.$ext';
      final targetPath = await store.prepareSyncedAudioPath(cleanId, fileName);

      final stream = _youtube.videos.streamsClient.get(chosen);
      await _saveStreamToFile(stream, targetPath);

      String? artPath;
      if (thumbUrl.isNotEmpty) {
        try {
          final candidateArt = await store.prepareArtworkPath(cleanId);
          await _httpClient.download(thumbUrl, candidateArt);
          artPath = candidateArt;
        } catch (_) {}
      }

      final existing = store.getSong(cleanId);
      final song = PcSong(
        id: cleanId,
        title: title.isEmpty ? cleanId : title,
        artist: author.isEmpty ? 'YouTube' : author,
        album: 'YouTube',
        durationMs: durationMs,
        filePath: targetPath,
        artworkPath: artPath ?? existing?.artworkPath,
        addedAtMs: DateTime.now().millisecondsSinceEpoch,
        isFavorite: existing?.isFavorite ?? false,
        playCount: existing?.playCount ?? 0,
        lastPlayedAtMs: existing?.lastPlayedAtMs,
      );
      await store.addOrUpdateSong(song);
      _addLog('Đã tải từ YouTube: ${song.title}');

      await _sendJson(request.response, HttpStatus.ok, {
        'ok': true,
        'song': song.toClientJson(hasArtwork: artPath != null),
      });
    } on TimeoutException {
      await _sendJson(request.response, HttpStatus.gatewayTimeout, {
        'error': 'Tải từ YouTube quá thời gian. Vui lòng thử lại.',
      });
    } catch (e) {
      await _sendJson(request.response, HttpStatus.badGateway, {
        'error': _friendlyYoutubeError(e),
      });
    }
  }

  // ── Media Streaming (HTTP Byte Range 206) ─────────────────────────────────

  Future<void> _handleGetAudio(
    HttpRequest request,
    String songId, {
    bool includeFileNameHeader = false,
  }) async {
    final filePath = await store.getAudioFilePath(songId);
    if (filePath == null) {
      await _sendJson(request.response, HttpStatus.notFound, {
        'error': 'Không tìm thấy file nhạc.',
      });
      return;
    }

    final file = File(filePath);
    final length = await file.length();
    final response = request.response;
    response.headers.set('Accept-Ranges', 'bytes');
    response.headers.contentType = _audioContentType(filePath);
    if (includeFileNameHeader) {
      response.headers.set(
        'X-File-Name',
        Uri.encodeComponent(p.basename(filePath)),
      );
    }

    final rangeHeader = request.headers.value(HttpHeaders.rangeHeader);
    if (rangeHeader == null || rangeHeader.trim().isEmpty || length == 0) {
      response.statusCode = HttpStatus.ok;
      response.headers.contentLength = length;
      await _writeFileSlice(response, file, 0, length);
      return;
    }

    final parsedRange = parseByteRange(rangeHeader, length);
    if (parsedRange == null) {
      response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
      response.headers.set('Content-Range', 'bytes */$length');
      await response.close();
      return;
    }

    final start = parsedRange.start;
    final end = parsedRange.end;
    response.statusCode = HttpStatus.partialContent;
    response.headers.set('Content-Range', 'bytes $start-$end/$length');
    response.headers.contentLength = end - start + 1;
    await _writeFileSlice(response, file, start, end + 1);
  }

  Future<void> _handleGetArtwork(HttpRequest request, String songId) async {
    final artPath = await store.getArtworkFilePath(songId);
    if (artPath == null) {
      await _sendJson(request.response, HttpStatus.notFound, {
        'error': 'Không có ảnh bìa.',
      });
      return;
    }
    final file = File(artPath);
    final length = await file.length();
    request.response.statusCode = HttpStatus.ok;
    request.response.headers.contentType = _imageContentType(artPath);
    request.response.headers.contentLength = length;
    await _writeFileSlice(request.response, file, 0, length);
  }

  Future<void> _writeFileSlice(
    HttpResponse response,
    File file,
    int start,
    int endExclusive,
  ) async {
    try {
      await for (final chunk in file.openRead(start, endExclusive)) {
        response.add(chunk);
      }
      await response.flush();
    } catch (_) {
      // Trình duyệt có thể đóng socket sớm khi người dùng tua nhanh liên tục.
    } finally {
      try {
        await response.close();
      } catch (_) {}
    }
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

  // ── Helpers ───────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>?> _readJsonBody(
    HttpRequest request, {
    bool allowEmpty = false,
  }) async {
    final bodyStr = await utf8.decoder.bind(request).join();
    if (bodyStr.trim().isEmpty) {
      return allowEmpty ? <String, dynamic>{} : null;
    }
    try {
      final decoded = jsonDecode(bodyStr);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
      return null;
    } catch (_) {
      return null;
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

  void _addLog(String message) {
    final now = DateTime.now();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    final ss = now.second.toString().padLeft(2, '0');
    final formatted = '[$hh:$mm:$ss] $message';
    _syncLogs.add(formatted);
    if (_syncLogs.length > 100) {
      _syncLogs.removeAt(0);
    }
    onLog?.call(message);
  }

  static bool isLoopbackRequest(HttpRequest request) {
    final addr = request.connectionInfo?.remoteAddress;
    if (addr == null) return false;
    if (addr.isLoopback) return true;
    final raw = addr.address.toLowerCase();
    return raw == '127.0.0.1' || raw == '::1' || raw == '::ffff:127.0.0.1';
  }

  static ({int start, int end})? parseByteRange(String header, int length) {
    if (length <= 0) return null;
    final trimmed = header.trim();
    if (!trimmed.toLowerCase().startsWith('bytes=')) return null;
    final spec = trimmed.substring(6).split(',').first.trim();
    final dash = spec.indexOf('-');
    if (dash < 0) return null;

    final left = spec.substring(0, dash).trim();
    final right = spec.substring(dash + 1).trim();

    if (left.isEmpty) {
      final suffixLen = int.tryParse(right);
      if (suffixLen == null || suffixLen <= 0) return null;
      final start = suffixLen >= length ? 0 : length - suffixLen;
      return (start: start, end: length - 1);
    }

    final start = int.tryParse(left);
    if (start == null || start < 0 || start >= length) return null;

    if (right.isEmpty) {
      return (start: start, end: length - 1);
    }

    final endRaw = int.tryParse(right);
    if (endRaw == null || endRaw < start) return null;
    final end = endRaw >= length ? length - 1 : endRaw;
    return (start: start, end: end);
  }

  static List<String> _defaultMusicFolders(String storeBasePath) {
    final dirs = <String>[storeBasePath];
    final home = Platform.environment['USERPROFILE'] ??
        Platform.environment['HOME'] ??
        '';
    if (home.isNotEmpty) {
      dirs.add(p.join(home, 'Music'));
    }
    return dirs.toSet().toList();
  }

  static ContentType _audioContentType(String filePath) {
    switch (p.extension(filePath).toLowerCase()) {
      case '.mp3':
        return ContentType('audio', 'mpeg');
      case '.m4a':
      case '.mp4':
        return ContentType('audio', 'mp4');
      case '.wav':
        return ContentType('audio', 'wav');
      case '.flac':
        return ContentType('audio', 'flac');
      case '.ogg':
      case '.opus':
        return ContentType('audio', 'ogg');
      case '.aac':
        return ContentType('audio', 'aac');
      case '.webm':
        return ContentType('audio', 'webm');
      default:
        return ContentType.binary;
    }
  }

  static ContentType _imageContentType(String filePath) {
    switch (p.extension(filePath).toLowerCase()) {
      case '.png':
        return ContentType('image', 'png');
      case '.webp':
        return ContentType('image', 'webp');
      default:
        return ContentType('image', 'jpeg');
    }
  }

  static String _formatDuration(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(h > 0 ? 2 : 1, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  static String _friendlyYoutubeError(Object e) {
    if (e is RequestLimitExceededException) {
      return 'YouTube đang tạm giới hạn do có quá nhiều yêu cầu. Vui lòng thử lại sau ít phút.';
    }
    if (e is VideoUnavailableException) {
      return 'Video không tồn tại, ở chế độ riêng tư hoặc đã bị xoá.';
    }
    if (e is VideoUnplayableException) {
      return 'Video này không thể tải (giới hạn độ tuổi hoặc khu vực).';
    }
    if (e is YoutubeExplodeException) {
      return 'Không lấy được dữ liệu từ YouTube. Vui lòng thử lại.';
    }
    if (e is SocketException || e is HttpException) {
      return 'Không có kết nối Internet. Vui lòng kiểm tra mạng.';
    }
    return 'Không thể xử lý yêu cầu YouTube. Vui lòng thử lại.';
  }
}

/// Lấy danh sách địa chỉ IPv4 nội bộ của PC, ưu tiên dải LAN `192.168.`, `10.`, `172.`.
Future<List<String>> getPcLocalIpv4Addresses() async {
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
  } catch (_) {
    return const [];
  }
}

int _lanPriority(String ip) {
  if (ip.startsWith('192.168.')) return 0;
  if (ip.startsWith('10.')) return 1;
  if (ip.startsWith('172.')) return 2;
  return 3;
}
