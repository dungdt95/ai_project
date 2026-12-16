import '../../../core/constants/app_info.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/data_version_provider.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../data/repositories/settings_repository.dart';
import '../../../services/app_update_service.dart';
import '../../../services/auth_service.dart';
import '../../../services/backup_service.dart';
import '../../../services/reminder_scheduler.dart';
import 'export_flow.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _repo = SettingsRepository();
  int _reminderDays = 3;
  bool _loading = true;
  bool _lockEnabled = false;
  bool _lockSupported = false;
  bool _checkingUpdate = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final days = await _repo.getReminderDays();
    final lock = await _repo.isPinEnabled();
    final supported = await AuthService.isAvailable();
    if (!mounted) return;
    setState(() {
      _reminderDays = days;
      _lockEnabled = lock;
      _lockSupported = supported;
      _loading = false;
    });
  }

  Future<void> _toggleLock(bool value) async {
    if (value) {
      final ok = await AuthService.authenticate('Xác thực để bật khóa ứng dụng');
      if (!ok) {
        if (mounted) _showMessage('Chưa xác thực được, khóa ứng dụng vẫn tắt');
        return;
      }
    }
    await _repo.setPinEnabled(value);
    if (mounted) setState(() => _lockEnabled = value);
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _export() async {
    try {
      await BackupService.exportBackup();
      if (mounted) _showMessage('Đã xuất dữ liệu thành công');
    } catch (e) {
      debugPrint('Xuất backup lỗi: ${e.runtimeType}');
      if (mounted) _showMessage('Không xuất được dữ liệu. Vui lòng thử lại.');
    }
  }

  Future<void> _restore() async {
    final ok = await showConfirmDialog(
      context,
      title: 'Xác nhận khôi phục',
      content:
          'Thao tác này sẽ xóa toàn bộ dữ liệu hiện tại và thay bằng dữ liệu từ file backup. Tiếp tục?',
      confirmText: 'Tiếp tục',
      confirmColor: Theme.of(context).colorScheme.primary,
    );
    if (!ok || !mounted) return;

    final result = await BackupService.importBackup();
    if (result.success) {
      // Theme nằm trong bảng settings nên phải nạp lại; thông báo dựa trên dữ liệu mới.
      await ReminderScheduler.rescheduleAll();
      if (!mounted) return;
      ref.invalidate(themePreferenceProvider);
      bumpDataVersion(ref);
      await _load();
    }
    if (mounted && !result.cancelled) _showMessage(result.message);
  }

  Future<void> _checkForUpdate() async {
    if (_checkingUpdate) return;
    setState(() => _checkingUpdate = true);
    try {
      await AppUpdateService.checkAndPrompt(context, manual: true);
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    return Scaffold(
      appBar: AppBar(title: const Text('Cài đặt')),
      body: ListView(
        children: [
          const _SectionHeader('Giao diện'),
          ListTile(
            leading: const Icon(Icons.palette_outlined),
            title: const Text('Theme & màu sắc'),
            subtitle: const Text('Chọn màu chủ đạo và chế độ sáng/tối'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.pushNamed(context, '/theme'),
          ),
          const Divider(),
          const _SectionHeader('Bảo mật'),
          SwitchListTile(
            secondary: const Icon(Icons.lock_outline),
            title: const Text('Khóa ứng dụng'),
            subtitle: Text(_lockSupported
                ? 'Dùng vân tay, khuôn mặt hoặc khóa màn hình của máy'
                : 'Máy chưa cài khóa màn hình hoặc không hỗ trợ'),
            value: _lockEnabled,
            onChanged: _lockSupported ? _toggleLock : null,
          ),
          const Divider(),
          const _SectionHeader('Tài khoản & Danh mục'),
          ListTile(
            leading: const Icon(Icons.account_balance_wallet_outlined),
            title: const Text('Ví'),
            subtitle: const Text('Tiền mặt, tài khoản, thẻ tín dụng'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.pushNamed(context, '/wallets'),
          ),
          ListTile(
            leading: const Icon(Icons.savings_outlined),
            title: const Text('Ngân sách'),
            subtitle: const Text('Hạn mức chi hằng tháng'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.pushNamed(context, '/budgets'),
          ),
          ListTile(
            leading: const Icon(Icons.event_repeat),
            title: const Text('Giao dịch định kỳ'),
            subtitle: const Text('Lương, tiền nhà, hóa đơn hằng tháng/tuần'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.pushNamed(context, '/recurring'),
          ),
          ListTile(
            leading: const Icon(Icons.category_outlined),
            title: const Text('Danh mục thu chi'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.pushNamed(context, '/categories'),
          ),
          ListTile(
            leading: const Icon(Icons.account_balance_outlined),
            title: const Text('Danh sách ngân hàng'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.pushNamed(context, '/banks'),
          ),
          ListTile(
            leading: const Icon(Icons.people_outlined),
            title: const Text('Người vay'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.pushNamed(context, '/borrowers'),
          ),
          const Divider(),
          const _SectionHeader('Trợ lý AI'),
          ListTile(
            leading: const Icon(Icons.auto_awesome),
            title: const Text('Trợ lý AI (Gemini)'),
            subtitle: const Text('Tùy chọn, mặc định tắt. Dùng khóa API của bạn'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.pushNamed(context, '/ai-settings'),
          ),
          const Divider(),
          const _SectionHeader('Thông báo'),
          ListTile(
            leading: const Icon(Icons.notifications_active_outlined),
            title: const Text('Đọc thông báo ngân hàng'),
            subtitle: const Text('Tự động gợi ý chi tiêu từ thông báo trừ tiền'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.pushNamed(context, '/bank-capture-settings'),
          ),
          ListTile(
            leading: const Icon(Icons.notifications_outlined),
            title: const Text('Nhắc trước đáo hạn'),
            subtitle: Text('$_reminderDays ngày trước, lúc 08:00'),
            trailing: DropdownButton<int>(
              value: _reminderDays,
              underline: const SizedBox(),
              items: [1, 2, 3, 5, 7, 14].map((d) => DropdownMenuItem(value: d, child: Text('$d ngày'))).toList(),
              onChanged: (v) async {
                if (v == null) return;
                await _repo.set('due_reminder_days', v.toString());
                if (!mounted) return;
                setState(() => _reminderDays = v);
                await ReminderScheduler.rescheduleAll();
              },
            ),
          ),
          const Divider(),
          const _SectionHeader('Dữ liệu'),
          ListTile(
            leading: const Icon(Icons.table_chart_outlined),
            title: const Text('Xuất Excel'),
            subtitle: const Text('Giao dịch, ví, tiền gửi, vay nợ ra file .xlsx hoặc CSV'),
            onTap: () => startExportFlow(context),
          ),
          ListTile(
            leading: const Icon(Icons.upload_outlined),
            title: const Text('Xuất dữ liệu (Backup)'),
            subtitle: const Text('Lưu file JSON và chia sẻ'),
            onTap: _export,
          ),
          ListTile(
            leading: const Icon(Icons.download_outlined),
            title: const Text('Nhập dữ liệu (Restore)'),
            subtitle: const Text('Khôi phục từ file JSON'),
            onTap: _restore,
          ),
          const Divider(),
          const _SectionHeader('Thông tin'),
          ListTile(
            leading: const Icon(Icons.system_update_outlined),
            title: const Text('Kiểm tra cập nhật'),
            subtitle: const Text('Phiên bản hiện tại: $kAppVersion'),
            trailing: _checkingUpdate
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.chevron_right),
            onTap: _checkingUpdate ? null : _checkForUpdate,
          ),
          const ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('Phiên bản'),
            trailing: Text(kAppVersion),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader(this.title);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Text(title, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.primary)),
      );
}
