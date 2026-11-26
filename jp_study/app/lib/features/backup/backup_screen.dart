import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/m5_providers.dart';
import '../../core/format.dart';
import '../../data/backup/backup_service.dart';
import '../../data/backup/drive_backup_api.dart';
import 'backup_controller.dart';

/// Sao lưu & khôi phục `progress.db` (thẻ ôn, lịch sử, điểm thi, sổ tay, cài đặt) — cục bộ hoặc Google Drive.
class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key});

  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  @override
  void initState() {
    super.initState();
    // Dọn rác tạm của lần chạy trước (chưa có thao tác nào đang chạy).
    ref.read(backupServiceProvider).cleanupLeftovers();
  }

  Future<void> _restoreFrom(Future<BackupPreview?> Function() preview) async {
    final p = await preview();
    if (p == null || !mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _ConfirmRestoreDialog(preview: p),
    );
    if (ok != true) {
      p.dispose();
      return;
    }
    await ref.read(backupControllerProvider.notifier).applyRestore(p);
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(backupControllerProvider);
    final ctl = ref.read(backupControllerProvider.notifier);
    final last = ref.watch(lastBackupAtProvider).asData?.value;
    final scheme = Theme.of(context).colorScheme;
    final remotes = st.driveBackups;
    return Scaffold(
      appBar: AppBar(title: const Text('Sao lưu & khôi phục')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (st.busy) const Padding(padding: EdgeInsets.only(bottom: 12), child: LinearProgressIndicator()),
          if (st.error != null)
            Card(
              color: scheme.errorContainer,
              child: ListTile(
                key: const ValueKey('backup_error'),
                leading: Icon(Icons.error_outline, color: scheme.onErrorContainer),
                title: Text(st.error!, style: TextStyle(color: scheme.onErrorContainer)),
              ),
            ),
          if (st.info != null)
            Card(
              child: ListTile(
                key: const ValueKey('backup_info'),
                leading: const Icon(Icons.check_circle_outline),
                title: Text(st.info!),
              ),
            ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.history),
              title: Text(
                last == null ? 'Chưa từng sao lưu' : 'Sao lưu gần nhất: ${formatDateTime(last)}',
                key: const ValueKey('backup_last'),
              ),
              subtitle: const Text(
                'Bao gồm thẻ ôn, lịch sử ôn, điểm thi, sổ lỗi sai, sổ tay và cài đặt. Không gồm gói nội dung (nạp lại từ .jpack).',
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text('Trên máy', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          FilledButton.icon(
            key: const ValueKey('backup_export'),
            onPressed: st.busy ? null : ctl.exportLocal,
            icon: const Icon(Icons.save_alt),
            label: const Text('Sao lưu ra file .jpbackup'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const ValueKey('backup_import'),
            onPressed: st.busy ? null : () => _restoreFrom(ctl.previewLocal),
            icon: const Icon(Icons.restore),
            label: const Text('Khôi phục từ file .jpbackup'),
          ),
          const Divider(height: 32),
          Text('Google Drive (thư mục _Backups)', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            key: const ValueKey('backup_drive_upload'),
            onPressed: st.busy ? null : ctl.uploadToDrive,
            icon: const Icon(Icons.cloud_upload_outlined),
            label: const Text('Sao lưu lên Drive'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const ValueKey('backup_drive_list'),
            onPressed: st.busy ? null : ctl.refreshDriveList,
            icon: const Icon(Icons.refresh),
            label: const Text('Xem các bản sao lưu trên Drive'),
          ),
          if (remotes != null && remotes.isEmpty)
            const Padding(padding: EdgeInsets.all(16), child: Text('Chưa có bản sao lưu nào trên Drive.')),
          for (final r in remotes ?? const <RemoteBackup>[])
            ListTile(
              key: ValueKey('remote_${r.id}'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.cloud_outlined),
              title: Text(r.name),
              subtitle: Text(
                [
                  if (r.modifiedTime != null) formatDateTime(r.modifiedTime!),
                  if (r.size != null) formatBytes(r.size!),
                ].join(' · '),
              ),
              trailing: TextButton(
                onPressed: st.busy ? null : () => _restoreFrom(() => ctl.previewDrive(r)),
                child: const Text('Khôi phục'),
              ),
            ),
        ],
      ),
    );
  }
}

class _ConfirmRestoreDialog extends StatelessWidget {
  const _ConfirmRestoreDialog({required this.preview});

  final BackupPreview preview;

  @override
  Widget build(BuildContext context) {
    final m = preview.meta;
    return AlertDialog(
      title: const Text('Khôi phục từ bản sao lưu?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Tạo lúc: ${formatDateTime(m.createdAt)}', key: const ValueKey('restore_date')),
          Text('Thẻ ôn tập: ${m.cardCount}', key: const ValueKey('restore_cards')),
          Text('Lượt làm đề: ${m.attemptCount}'),
          Text('Ghi chú sổ tay: ${m.noteCount}'),
          Text('Phiên bản app: ${m.appVersion}'),
          const SizedBox(height: 12),
          const Text(
            'Toàn bộ dữ liệu học hiện tại sẽ được thay bằng bản này (bản hiện tại được giữ lại thành progress.db.bak). '
            'Gói nội dung không bị ảnh hưởng.',
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Huỷ')),
        FilledButton(
          key: const ValueKey('restore_confirm'),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Khôi phục'),
        ),
      ],
    );
  }
}
