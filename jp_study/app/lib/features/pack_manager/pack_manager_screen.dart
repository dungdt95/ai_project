import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import '../../core/format.dart';
import '../../data/content_db/content_database.dart';
import 'install_banner.dart';
import 'install_controller.dart';

class PackManagerScreen extends ConsumerWidget {
  const PackManagerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final packs = ref.watch(installedPacksProvider);
    final busy = ref.watch(installControllerProvider.select((s) => s.busy));

    return Scaffold(
      appBar: AppBar(title: const Text('Gói nội dung')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: busy ? null : () => ref.read(installControllerProvider.notifier).installFromLocalFile(),
        icon: const Icon(Icons.folder_open),
        label: const Text('Nạp từ file'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          const InstallBanner(),
          ListTile(
            leading: const Icon(Icons.cloud_download_outlined),
            title: const Text('Google Drive'),
            subtitle: const Text('Tải / cập nhật gói từ thư mục Drive của bạn'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.drive),
          ),
          const Divider(),
          packs.when(
            loading: () => const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
            error: (e, _) => Padding(padding: const EdgeInsets.all(16), child: Text('Không đọc được danh sách gói: $e')),
            data: (list) => list.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(32),
                    child: Text('Chưa có gói nào. Bấm "Nạp từ file" để chọn tệp .jpack, hoặc dùng Google Drive.',
                        textAlign: TextAlign.center),
                  )
                : Column(children: [for (final p in list) _PackTile(pack: p)]),
          ),
        ],
      ),
    );
  }
}

class _PackTile extends ConsumerWidget {
  const _PackTile({required this.pack});

  final PackRow pack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(appEnvProvider).packRepository;
    final level = pack.jlptLevel == null ? 'Hỗn hợp' : pack.jlptLevel!;
    return Card(
      child: ListTile(
        key: ValueKey('pack_${pack.packId}'),
        title: Text(pack.name),
        subtitle: Text('v${pack.version} · ${packTypeLabel(pack.packType)} · $level · ${formatBytes(pack.sizeBytes)}'
            '${pack.source == 'drive' ? ' · Drive' : ''}'),
        isThreeLine: false,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Switch(
              value: pack.isEnabled,
              onChanged: (v) => repo.setEnabled(pack.packId, v),
            ),
            IconButton(
              tooltip: 'Xoá gói',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _confirmDelete(context, ref),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(appEnvProvider).packRepository;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xoá gói?'),
        content: Text('Xoá "${pack.name}" khỏi máy (nội dung và file âm thanh/hình ảnh).\n\n'
            'Tiến độ học và lịch ôn của bạn được GIỮ NGUYÊN; cài lại gói sẽ dùng lại được.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Xoá')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await repo.remove(pack.packId);
      messenger.showSnackBar(SnackBar(content: Text('Đã xoá "${pack.name}".')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Không xoá được gói: $e')));
    }
  }
}
