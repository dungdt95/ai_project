import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/sync_models.dart';
import 'sync_provider.dart';

class SyncScreen extends ConsumerStatefulWidget {
  const SyncScreen({super.key});

  @override
  ConsumerState<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends ConsumerState<SyncScreen> {
  late final TextEditingController _hostCtrl;
  late final TextEditingController _portCtrl;
  late final TextEditingController _pinCtrl;

  @override
  void initState() {
    super.initState();
    final initial = ref.read(syncProvider);
    _hostCtrl = TextEditingController(text: initial.host);
    _portCtrl = TextEditingController(text: initial.port.toString());
    _pinCtrl = TextEditingController(text: initial.pin);
  }

  @override
  void dispose() {
    _hostCtrl.dispose();
    _portCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  void _copyText(String value, String label) {
    Clipboard.setData(ClipboardData(text: value));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Đã sao chép $label')));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<SyncState>(syncProvider, (prev, next) {
      if (prev?.host != next.host && _hostCtrl.text != next.host) {
        _hostCtrl.text = next.host;
      }
      final portText = next.port.toString();
      if (prev?.port != next.port && _portCtrl.text != portText) {
        _portCtrl.text = portText;
      }
    });

    final state = ref.watch(syncProvider);
    final notifier = ref.read(syncProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Đồng bộ PC ↔ Mobile'),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 800;
          final serverCard = _ServerCard(
            state: state,
            onToggle: notifier.toggleServer,
            onRegeneratePin: notifier.regeneratePin,
            onRefreshIp: notifier.refreshServerIps,
            onCopy: _copyText,
          );
          final clientCard = _ClientCard(
            state: state,
            hostCtrl: _hostCtrl,
            portCtrl: _portCtrl,
            pinCtrl: _pinCtrl,
            onDiscover: notifier.discoverDevices,
            onSelectDevice: notifier.selectDevice,
            onHostChanged: (v) => notifier.updateConnection(host: v),
            onPortChanged: (v) {
              final parsed = int.tryParse(v.trim());
              if (parsed != null && parsed > 0) {
                notifier.updateConnection(port: parsed);
              }
            },
            onPinChanged: (v) => notifier.updateConnection(pin: v),
            onDirectionChanged: notifier.setDirection,
            onPreview: notifier.previewSync,
            onStartSync: notifier.startSync,
            onCancelSync: notifier.cancelSync,
          );

          if (isWide) {
            return SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: serverCard),
                  const SizedBox(width: 20),
                  Expanded(child: clientCard),
                ],
              ),
            );
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                serverCard,
                const SizedBox(height: 14),
                clientCard,
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ServerCard extends StatelessWidget {
  const _ServerCard({
    required this.state,
    required this.onToggle,
    required this.onRegeneratePin,
    required this.onRefreshIp,
    required this.onCopy,
  });

  final SyncState state;
  final VoidCallback onToggle;
  final VoidCallback onRegeneratePin;
  final VoidCallback onRefreshIp;
  final void Function(String value, String label) onCopy;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: const Color(0xFF1E1E1E),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.dns_outlined,
                  color: state.serverRunning
                      ? const Color(0xFF1DB954)
                      : scheme.onSurface.withValues(alpha: 0.7),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Chế độ Máy chủ (Nhận kết nối)',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
                FilledButton.icon(
                  onPressed: onToggle,
                  style: FilledButton.styleFrom(
                    backgroundColor: state.serverRunning
                        ? Colors.redAccent
                        : const Color(0xFF1DB954),
                    foregroundColor: Colors.white,
                  ),
                  icon: Icon(
                    state.serverRunning ? Icons.stop : Icons.play_arrow,
                    size: 18,
                  ),
                  label: Text(state.serverRunning ? 'Tắt' : 'Bật'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Bật máy chủ trên 1 thiết bị (PC hoặc điện thoại), thiết bị còn lại nhập IP, cổng và mã PIN để đồng bộ nhạc 2 chiều qua Wi-Fi.',
              style: TextStyle(
                fontSize: 12.5,
                color: scheme.onSurface.withValues(alpha: 0.65),
              ),
            ),
            if (state.serverRunning) ...[
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF282828),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: const Color(0xFF1DB954).withValues(alpha: 0.4),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              const Text(
                                'Mã PIN:',
                                style: TextStyle(
                                    color: Colors.white70, fontSize: 13),
                              ),
                              SelectableText(
                                state.serverPin,
                                style: const TextStyle(
                                  color: Color(0xFF1DB954),
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 3,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Sao chép PIN',
                          visualDensity: VisualDensity.compact,
                          constraints:
                              const BoxConstraints(minWidth: 36, minHeight: 36),
                          style: IconButton.styleFrom(
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          icon: const Icon(Icons.copy, size: 18),
                          onPressed: () => onCopy(state.serverPin, 'mã PIN'),
                        ),
                        IconButton(
                          tooltip: 'Đổi mã PIN',
                          visualDensity: VisualDensity.compact,
                          constraints:
                              const BoxConstraints(minWidth: 36, minHeight: 36),
                          style: IconButton.styleFrom(
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          icon: const Icon(Icons.refresh, size: 18),
                          onPressed: onRegeneratePin,
                        ),
                      ],
                    ),
                    const Divider(color: Colors.white12),
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Địa chỉ IP & Cổng:',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                TextStyle(color: Colors.white70, fontSize: 13),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Làm mới IP',
                          visualDensity: VisualDensity.compact,
                          constraints:
                              const BoxConstraints(minWidth: 36, minHeight: 36),
                          style: IconButton.styleFrom(
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          icon: const Icon(Icons.sync, size: 18),
                          onPressed: onRefreshIp,
                        ),
                      ],
                    ),
                    if (state.serverAddresses.isEmpty)
                      const Text(
                        'Chưa tìm thấy IP Wi-Fi/LAN. Kiểm tra kết nối mạng.',
                        style:
                            TextStyle(color: Colors.amberAccent, fontSize: 12),
                      )
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          for (final ip in state.serverAddresses)
                            ActionChip(
                              backgroundColor: const Color(0xFF1E1E1E),
                              avatar: const Icon(
                                Icons.wifi,
                                size: 16,
                                color: Color(0xFF1DB954),
                              ),
                              label: Text('$ip:${state.serverPort}'),
                              onPressed: () => onCopy(ip, 'địa chỉ IP $ip'),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
              if (state.serverLogs.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text(
                  'Nhật ký hoạt động',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                Container(
                  constraints: const BoxConstraints(maxHeight: 140),
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF141414),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: state.serverLogs.length,
                    itemBuilder: (_, i) => Text(
                      state.serverLogs[i],
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Colors.white70,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _ClientCard extends StatelessWidget {
  const _ClientCard({
    required this.state,
    required this.hostCtrl,
    required this.portCtrl,
    required this.pinCtrl,
    required this.onDiscover,
    required this.onSelectDevice,
    required this.onHostChanged,
    required this.onPortChanged,
    required this.onPinChanged,
    required this.onDirectionChanged,
    required this.onPreview,
    required this.onStartSync,
    required this.onCancelSync,
  });

  final SyncState state;
  final TextEditingController hostCtrl;
  final TextEditingController portCtrl;
  final TextEditingController pinCtrl;
  final VoidCallback onDiscover;
  final void Function(SyncDeviceInfo) onSelectDevice;
  final ValueChanged<String> onHostChanged;
  final ValueChanged<String> onPortChanged;
  final ValueChanged<String> onPinChanged;
  final ValueChanged<SyncDirection> onDirectionChanged;
  final VoidCallback onPreview;
  final VoidCallback onStartSync;
  final VoidCallback onCancelSync;

  @override
  Widget build(BuildContext context) {
    final busy = state.syncing || state.loadingPreview;
    return Card(
      color: const Color(0xFF1E1E1E),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.devices, color: Color(0xFF1DB954)),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Kết nối & Đồng bộ',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: busy || state.discovering ? null : onDiscover,
                  icon: state.discovering
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.wifi_find, size: 18),
                  label:
                      Text(state.discovering ? 'Đang tìm...' : 'Tìm thiết bị'),
                ),
              ],
            ),
            if (state.discoveredDevices.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final d in state.discoveredDevices)
                    ChoiceChip(
                      selected: state.host == d.host && state.port == d.port,
                      selectedColor:
                          const Color(0xFF1DB954).withValues(alpha: 0.25),
                      label: Text('${d.deviceName} (${d.host}:${d.port})'),
                      onSelected: (_) => onSelectDevice(d),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: hostCtrl,
                    enabled: !busy,
                    decoration: const InputDecoration(
                      labelText: 'Địa chỉ IP máy chủ',
                      hintText: '192.168.1.x',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: onHostChanged,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 1,
                  child: TextField(
                    controller: portCtrl,
                    enabled: !busy,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Cổng',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: onPortChanged,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: pinCtrl,
              enabled: !busy,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Mã PIN (6 chữ số)',
                hintText: 'Nhập PIN hiển thị trên máy chủ',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: onPinChanged,
            ),
            const SizedBox(height: 12),
            const Text(
              'Chiều đồng bộ',
              style: TextStyle(fontSize: 13, color: Colors.white70),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _directionChip(
                  SyncDirection.twoWay,
                  '2 chiều (Gộp)',
                  Icons.sync,
                  busy,
                ),
                _directionChip(
                  SyncDirection.pullFromServer,
                  'Chỉ nhận về máy này',
                  Icons.download,
                  busy,
                ),
                _directionChip(
                  SyncDirection.pushToServer,
                  'Chỉ gửi lên máy chủ',
                  Icons.upload,
                  busy,
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: busy ? null : onPreview,
                  icon: state.loadingPreview
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.preview, size: 18),
                  label: const Text('Kiểm tra trước'),
                ),
                if (state.syncing)
                  FilledButton.icon(
                    onPressed: onCancelSync,
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.redAccent,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.cancel, size: 18),
                    label: const Text('Huỷ đồng bộ'),
                  )
                else
                  FilledButton.icon(
                    onPressed: state.loadingPreview ? null : onStartSync,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF1DB954),
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.sync, size: 18),
                    label: const Text('Bắt đầu đồng bộ'),
                  ),
              ],
            ),
            if (state.error != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.redAccent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: Colors.redAccent.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline,
                        color: Colors.redAccent, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        state.error!,
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                    TextButton(
                      onPressed: busy ? null : onPreview,
                      child: const Text('Thử lại'),
                    ),
                  ],
                ),
              ),
            ],
            if (state.progress != null) ...[
              const SizedBox(height: 12),
              _ProgressBox(progress: state.progress!),
            ],
            if (state.previewPlan != null && !state.syncing) ...[
              const SizedBox(height: 12),
              _PreviewBox(
                plan: state.previewPlan!,
                deviceName: state.remoteDeviceName ?? 'Máy chủ',
              ),
            ],
            if (state.summary != null) ...[
              const SizedBox(height: 12),
              _SummaryBox(summary: state.summary!),
            ],
          ],
        ),
      ),
    );
  }

  Widget _directionChip(
    SyncDirection value,
    String label,
    IconData icon,
    bool disabled,
  ) {
    final selected = state.direction == value;
    return ChoiceChip(
      selected: selected,
      selectedColor: const Color(0xFF1DB954).withValues(alpha: 0.25),
      avatar: Icon(
        icon,
        size: 16,
        color: selected ? const Color(0xFF1DB954) : Colors.white70,
      ),
      label: Text(label),
      onSelected: disabled ? null : (_) => onDirectionChanged(value),
    );
  }
}

class _ProgressBox extends StatelessWidget {
  const _ProgressBox({required this.progress});
  final SyncProgress progress;

  @override
  Widget build(BuildContext context) {
    final ratio = progress.total > 0
        ? (progress.completed / progress.total).clamp(0.0, 1.0)
        : null;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF282828),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            progress.total > 0
                ? '${progress.stage} (${progress.completed}/${progress.total})'
                : progress.stage,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          if (progress.currentItem != null) ...[
            const SizedBox(height: 2),
            Text(
              progress.currentItem!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: Colors.white60),
            ),
          ],
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: ratio,
            backgroundColor: Colors.white12,
            valueColor: const AlwaysStoppedAnimation(Color(0xFF1DB954)),
          ),
        ],
      ),
    );
  }
}

class _PreviewBox extends StatelessWidget {
  const _PreviewBox({required this.plan, required this.deviceName});
  final SyncPlan plan;
  final String deviceName;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF282828),
        borderRadius: BorderRadius.circular(10),
      ),
      child: plan.isEmpty
          ? Text(
              'Dữ liệu giữa máy này và "$deviceName" đã khớp hoàn toàn.',
              style: const TextStyle(color: Color(0xFF1DB954), fontSize: 13),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Xem trước đồng bộ với "$deviceName"',
                  style: const TextStyle(
                      fontSize: 13.5, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                    '• Tải về máy này: ${plan.songsToDownload.length} bài hát'),
                Text('• Gửi lên máy chủ: ${plan.songsToUpload.length} bài hát'),
                Text(
                  '• Cập nhật yêu thích/lượt nghe: ${plan.localSongUpdates.length + plan.remoteSongUpdates.length}',
                ),
                Text(
                  '• Playlist đồng bộ: ${plan.playlistsToPull.length + plan.playlistsToPush.length + plan.playlistsToMerge.length}',
                ),
                Text(
                  '• Lời bài hát đồng bộ: ${plan.lyricsToPull.length + plan.lyricsToPush.length}',
                ),
              ],
            ),
    );
  }
}

class _SummaryBox extends StatelessWidget {
  const _SummaryBox({required this.summary});
  final SyncSummary summary;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1DB954).withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: const Color(0xFF1DB954).withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            summary.cancelled ? 'Đã huỷ đồng bộ' : 'Đồng bộ hoàn tất',
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              color: Color(0xFF1DB954),
            ),
          ),
          const SizedBox(height: 6),
          Text('• Đã tải về: ${summary.downloadedSongs} bài'),
          Text('• Đã gửi lên: ${summary.uploadedSongs} bài'),
          Text('• Đã cập nhật metadata: ${summary.updatedSongs}'),
          Text('• Playlist đã gộp/tạo: ${summary.syncedPlaylists}'),
          Text('• Lời bài hát đã đồng bộ: ${summary.syncedLyrics}'),
          if (summary.errors.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Lưu ý (${summary.errors.length} lỗi):',
              style: const TextStyle(
                color: Colors.amberAccent,
                fontWeight: FontWeight.w600,
              ),
            ),
            for (final err in summary.errors.take(5))
              Text(
                '- $err',
                style: const TextStyle(fontSize: 12, color: Colors.amberAccent),
              ),
          ],
        ],
      ),
    );
  }
}
