import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/format.dart';
import '../../data/drive/drive_pack_source.dart';
import '../../data/packs/pack_source.dart';
import 'drive_controller.dart';
import 'install_banner.dart';
import 'install_controller.dart';

class DriveScreen extends ConsumerStatefulWidget {
  const DriveScreen({super.key});

  @override
  ConsumerState<DriveScreen> createState() => _DriveScreenState();
}

class _DriveScreenState extends ConsumerState<DriveScreen> {
  late final TextEditingController _folder;
  late final TextEditingController _clientId;

  @override
  void initState() {
    super.initState();
    final s = ref.read(settingsProvider);
    _folder = TextEditingController(text: s.driveFolderId);
    _clientId = TextEditingController(text: s.googleServerClientId);
    Future.microtask(() => ref.read(driveControllerProvider.notifier).init());
  }

  @override
  void dispose() {
    _folder.dispose();
    _clientId.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final drive = ref.watch(driveControllerProvider);
    final ctl = ref.read(driveControllerProvider.notifier);
    final installing = ref.watch(installControllerProvider.select((s) => s.busy));
    final installed = ref.watch(installedPacksProvider).asData?.value ?? const [];
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Google Drive'),
        actions: [
          if (drive.signedIn)
            IconButton(
              tooltip: 'Làm mới danh sách',
              icon: const Icon(Icons.refresh),
              onPressed: drive.loading || installing ? null : ctl.refresh,
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          const InstallBanner(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _folder,
                    decoration: const InputDecoration(
                      labelText: 'Folder ID thư mục Drive',
                      helperText: 'Dán Folder ID hoặc link thư mục chứa các tệp .jpack',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () async {
                    final ok = await ctl.saveFolderId(_folder.text);
                    if (ok) {
                      _folder.text = ref.read(settingsProvider).driveFolderId;
                      if (drive.signedIn) await ctl.refresh();
                    }
                  },
                  child: const Text('Lưu'),
                ),
              ],
            ),
          ),
          ExpansionTile(
            title: const Text('Cấu hình đăng nhập Google (nâng cao)'),
            subtitle: const Text('Web client ID — xem docs/GOOGLE_CLOUD_SETUP.md'),
            childrenPadding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              TextField(
                controller: _clientId,
                decoration: const InputDecoration(
                  labelText: 'Web client ID (xxxx.apps.googleusercontent.com)',
                  helperText: 'Lưu xong hãy đóng hẳn và mở lại app trước khi đăng nhập',
                  border: OutlineInputBorder(),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () async {
                    await ref.read(settingsProvider.notifier).setGoogleServerClientId(_clientId.text.trim());
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Đã lưu. Hãy khởi động lại app để áp dụng.')),
                      );
                    }
                  },
                  child: const Text('Lưu client ID'),
                ),
              ),
            ],
          ),
          ListTile(
            leading: Icon(drive.signedIn ? Icons.account_circle : Icons.account_circle_outlined),
            title: Text(drive.signedIn ? drive.email! : 'Chưa đăng nhập Google'),
            trailing: drive.signedIn
                ? TextButton(onPressed: ctl.signOut, child: const Text('Đăng xuất'))
                : FilledButton.tonal(
                    onPressed: drive.loading ? null : ctl.signIn,
                    child: const Text('Đăng nhập'),
                  ),
          ),
          if (drive.loading) const LinearProgressIndicator(),
          if (drive.error != null)
            Card(
              color: scheme.errorContainer,
              child: ListTile(
                leading: Icon(Icons.error_outline, color: scheme.onErrorContainer),
                title: Text(drive.error!, style: TextStyle(color: scheme.onErrorContainer)),
              ),
            ),
          if (drive.info != null) Padding(padding: const EdgeInsets.all(16), child: Text(drive.info!)),
          if (drive.remotes != null && drive.remotes!.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('Không thấy tệp .jpack nào trong thư mục này (đã tìm cả thư mục con, bỏ qua thùng rác).',
                  textAlign: TextAlign.center),
            ),
          for (final r in drive.remotes ?? const <RemotePack>[])
            _RemoteTile(remote: r, status: driveStatusFor(r, installed), enabled: !installing),
        ],
      ),
    );
  }
}

class _RemoteTile extends ConsumerWidget {
  const _RemoteTile({required this.remote, required this.status, required this.enabled});

  final RemotePack remote;
  final DriveItemStatus status;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (icon, label, action) = switch (status) {
      DriveItemStatus.notDownloaded => (Icons.cloud_outlined, 'Chưa tải', 'Tải'),
      DriveItemStatus.installed => (Icons.check_circle, 'Đã cài', 'Tải lại'),
      DriveItemStatus.updateAvailable => (Icons.system_update_alt, 'Có bản mới', 'Cập nhật'),
    };
    return Card(
      child: ListTile(
        key: ValueKey('drive_${remote.id}'),
        leading: Icon(icon, color: status == DriveItemStatus.updateAvailable ? Theme.of(context).colorScheme.tertiary : null),
        title: Text(remote.name),
        subtitle: Text('$label${remote.size == null ? '' : ' · ${formatBytes(remote.size!)}'}'),
        trailing: status == DriveItemStatus.installed
            ? TextButton(onPressed: enabled ? () => _go(ref) : null, child: Text(action))
            : FilledButton(onPressed: enabled ? () => _go(ref) : null, child: Text(action)),
      ),
    );
  }

  void _go(WidgetRef ref) =>
      ref.read(installControllerProvider.notifier).installRemote(remote, ref.read(drivePackSourceProvider));
}
