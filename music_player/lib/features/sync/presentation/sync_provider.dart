import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/audio/player_provider.dart';
import '../../../core/database/hive_boxes.dart';
import '../../lyrics/presentation/lyrics_provider.dart';
import '../data/lan_sync_client.dart';
import '../data/lan_sync_server.dart';
import '../domain/sync_models.dart';

const _keyLastSyncHost = 'last_sync_host';
const _keyLastSyncPort = 'last_sync_port';

class SyncState {
  const SyncState({
    this.serverRunning = false,
    this.serverAddresses = const [],
    this.serverPort = LanSyncServer.defaultPort,
    this.serverPin = '',
    this.serverLogs = const [],
    this.host = '',
    this.port = LanSyncServer.defaultPort,
    this.pin = '',
    this.direction = SyncDirection.twoWay,
    this.discovering = false,
    this.discoveredDevices = const [],
    this.loadingPreview = false,
    this.previewPlan,
    this.remoteDeviceName,
    this.remotePlatform,
    this.syncing = false,
    this.progress,
    this.summary,
    this.error,
  });

  final bool serverRunning;
  final List<String> serverAddresses;
  final int serverPort;
  final String serverPin;
  final List<String> serverLogs;

  final String host;
  final int port;
  final String pin;
  final SyncDirection direction;
  final bool discovering;
  final List<SyncDeviceInfo> discoveredDevices;
  final bool loadingPreview;
  final SyncPlan? previewPlan;
  final String? remoteDeviceName;
  final String? remotePlatform;
  final bool syncing;
  final SyncProgress? progress;
  final SyncSummary? summary;
  final String? error;

  SyncState copyWith({
    bool? serverRunning,
    List<String>? serverAddresses,
    int? serverPort,
    String? serverPin,
    List<String>? serverLogs,
    String? host,
    int? port,
    String? pin,
    SyncDirection? direction,
    bool? discovering,
    List<SyncDeviceInfo>? discoveredDevices,
    bool? loadingPreview,
    SyncPlan? previewPlan,
    bool clearPreview = false,
    String? remoteDeviceName,
    String? remotePlatform,
    bool? syncing,
    SyncProgress? progress,
    bool clearProgress = false,
    SyncSummary? summary,
    bool clearSummary = false,
    String? error,
    bool clearError = false,
  }) =>
      SyncState(
        serverRunning: serverRunning ?? this.serverRunning,
        serverAddresses: serverAddresses ?? this.serverAddresses,
        serverPort: serverPort ?? this.serverPort,
        serverPin: serverPin ?? this.serverPin,
        serverLogs: serverLogs ?? this.serverLogs,
        host: host ?? this.host,
        port: port ?? this.port,
        pin: pin ?? this.pin,
        direction: direction ?? this.direction,
        discovering: discovering ?? this.discovering,
        discoveredDevices: discoveredDevices ?? this.discoveredDevices,
        loadingPreview: loadingPreview ?? this.loadingPreview,
        previewPlan: clearPreview ? null : (previewPlan ?? this.previewPlan),
        remoteDeviceName:
            clearPreview ? null : (remoteDeviceName ?? this.remoteDeviceName),
        remotePlatform:
            clearPreview ? null : (remotePlatform ?? this.remotePlatform),
        syncing: syncing ?? this.syncing,
        progress: clearProgress ? null : (progress ?? this.progress),
        summary: clearSummary ? null : (summary ?? this.summary),
        error: clearError ? null : (error ?? this.error),
      );
}

class SyncNotifier extends StateNotifier<SyncState> {
  SyncNotifier(this._ref, {LanSyncClient? client})
      : _client = client ?? LanSyncClient(),
        super(_initialState()) {
    _server = LanSyncServer(
      onDataChanged: _refreshAppProviders,
      onLog: _appendLog,
    );
  }

  final Ref _ref;
  final LanSyncClient _client;
  late final LanSyncServer _server;
  CancelToken? _cancelToken;

  static SyncState _initialState() {
    String savedHost = '';
    int savedPort = LanSyncServer.defaultPort;
    try {
      final h = HiveBoxes.settings.get(_keyLastSyncHost);
      final p = HiveBoxes.settings.get(_keyLastSyncPort);
      if (h is String) savedHost = h;
      if (p is int && p > 0) savedPort = p;
    } catch (_) {}
    return SyncState(host: savedHost, port: savedPort);
  }

  @override
  void dispose() {
    _cancelToken?.cancel('Ngưng đồng bộ');
    _server.stop();
    super.dispose();
  }

  void _refreshAppProviders() {
    if (!mounted) return;
    _ref
        .read(libraryProvider.notifier)
        .setSongs(HiveBoxes.songs.values.toList());
    _ref.read(playlistProvider.notifier).reloadFromHive();
    _ref.invalidate(lyricsProvider);
  }

  void _appendLog(String msg) {
    if (!mounted) return;
    final now = DateTime.now();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    final ss = now.second.toString().padLeft(2, '0');
    final updated = ['[$hh:$mm:$ss] $msg', ...state.serverLogs];
    if (updated.length > 25) updated.removeRange(25, updated.length);
    state = state.copyWith(serverLogs: updated);
  }

  Future<void> toggleServer() async {
    if (state.serverRunning) {
      await _server.stop();
      if (!mounted) return;
      state = state.copyWith(serverRunning: false, serverPin: '');
      return;
    }
    try {
      await _server.start();
      final ips = await getLocalIpv4Addresses();
      if (!mounted) return;
      state = state.copyWith(
        serverRunning: true,
        serverAddresses: ips,
        serverPort: _server.port,
        serverPin: _server.pin,
        clearError: true,
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        serverRunning: false,
        error: 'Không thể bật máy chủ đồng bộ: $e',
      );
    }
  }

  void regeneratePin() {
    if (!state.serverRunning) return;
    _server.regeneratePin();
    state = state.copyWith(serverPin: _server.pin);
  }

  Future<void> refreshServerIps() async {
    final ips = await getLocalIpv4Addresses();
    if (!mounted) return;
    state = state.copyWith(serverAddresses: ips);
  }

  Future<void> discoverDevices() async {
    if (state.discovering) return;
    state = state.copyWith(discovering: true, clearError: true);
    try {
      final devices = await _client.discoverDevices();
      if (!mounted) return;
      state = state.copyWith(
        discovering: false,
        discoveredDevices: devices,
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        discovering: false,
        error: 'Không quét được thiết bị trên Wi-Fi.',
      );
    }
  }

  void selectDevice(SyncDeviceInfo device) {
    state = state.copyWith(
      host: device.host,
      port: device.port,
      clearPreview: true,
      clearSummary: true,
      clearError: true,
    );
    _saveLastEndpoint(device.host, device.port);
  }

  void updateConnection({String? host, int? port, String? pin}) {
    final nextHost = host ?? state.host;
    final nextPort = port ?? state.port;
    state = state.copyWith(
      host: nextHost,
      port: nextPort,
      pin: pin ?? state.pin,
      clearPreview: true,
      clearError: true,
    );
  }

  void setDirection(SyncDirection direction) {
    if (direction == state.direction) return;
    state = state.copyWith(
      direction: direction,
      clearPreview: true,
      clearSummary: true,
      clearError: true,
    );
  }

  Future<void> previewSync() async {
    if (state.loadingPreview || state.syncing) return;
    _saveLastEndpoint(state.host, state.port);
    state = state.copyWith(
      loadingPreview: true,
      clearPreview: true,
      clearSummary: true,
      clearError: true,
    );
    try {
      final result = await _client.previewSync(
        host: state.host,
        port: state.port,
        pin: state.pin,
        direction: state.direction,
      );
      if (!mounted) return;
      state = state.copyWith(
        loadingPreview: false,
        previewPlan: result.plan,
        remoteDeviceName: result.remote.deviceName,
        remotePlatform: result.remote.platform,
      );
    } on SyncException catch (e) {
      if (!mounted) return;
      state = state.copyWith(loadingPreview: false, error: e.message);
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        loadingPreview: false,
        error: 'Không kiểm tra được dữ liệu đồng bộ.',
      );
    }
  }

  Future<void> startSync() async {
    if (state.syncing || state.loadingPreview) return;
    _saveLastEndpoint(state.host, state.port);
    _cancelToken = CancelToken();
    state = state.copyWith(
      syncing: true,
      clearSummary: true,
      clearError: true,
      progress: const SyncProgress(
        stage: 'Đang chuẩn bị đồng bộ...',
        completed: 0,
        total: 0,
      ),
    );

    try {
      final summary = await _client.executeSync(
        host: state.host,
        port: state.port,
        pin: state.pin,
        direction: state.direction,
        cancelToken: _cancelToken,
        onProgress: (p) {
          if (mounted) state = state.copyWith(progress: p);
        },
      );
      if (!mounted) return;
      _refreshAppProviders();
      state = state.copyWith(
        syncing: false,
        clearProgress: true,
        clearPreview: true,
        summary: summary,
      );
    } on SyncException catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        syncing: false,
        clearProgress: true,
        error: e.message,
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        syncing: false,
        clearProgress: true,
        error: 'Đồng bộ thất bại: $e',
      );
    } finally {
      _cancelToken = null;
    }
  }

  void cancelSync() {
    _cancelToken?.cancel('Người dùng đã huỷ đồng bộ.');
  }

  void _saveLastEndpoint(String host, int port) {
    final cleanHost = host.trim();
    if (cleanHost.isEmpty || port <= 0) return;
    try {
      HiveBoxes.settings.put(_keyLastSyncHost, cleanHost);
      HiveBoxes.settings.put(_keyLastSyncPort, port);
    } catch (_) {}
  }
}

final syncProvider = StateNotifierProvider<SyncNotifier, SyncState>((ref) {
  return SyncNotifier(ref);
});
