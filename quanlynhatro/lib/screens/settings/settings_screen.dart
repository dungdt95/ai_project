import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../config/constants.dart';
import '../../database/database_helper.dart';
import '../../models/location.dart';
import '../../providers/app_state.dart';
import '../../services/ai/ai_feature_flags.dart';
import '../../services/app_lock_service.dart';
import '../../services/app_update_service.dart';
import '../../utils/app_lock_logic.dart';
import '../../services/backup_service.dart';
import '../../services/notification_service.dart';
import '../../widgets/ai_feature_widgets.dart';
import '../ai/ai_assistant_screen.dart';
import '../ai/ai_settings_screen.dart';
import '../locations/location_form_screen.dart';
import 'reminder_settings_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;
  bool _includeMedia = true;
  bool _lockOn = false;
  bool _showAssistant = false;
  int? _loadedVersion;
  final Authenticator _authenticator = LocalAuthenticator();

  /// Nạp công tắc khóa app + cờ trợ lý AI (tải lại khi dữ liệu/cài đặt AI đổi).
  Future<void> _loadFlags() async {
    final app = context.read<AppState>();
    final flags = await loadAiFlags(context);
    final lock = await AppLockSettings.isEnabled(app.settingsRepo);
    if (!mounted) return;
    setState(() {
      _lockOn = lock;
      _showAssistant = flags.isVisible(AiFeature.assistantChat);
    });
  }

  Future<void> _toggleLock(bool on) async {
    final settings = context.read<AppState>().settingsRepo;
    if (!on) {
      await AppLockSettings.setEnabled(settings, false);
      if (mounted) setState(() => _lockOn = false);
      return;
    }
    if (!await _authenticator.isSupported()) {
      if (mounted) {
        _showSnack(context,
            'Máy chưa cài khóa màn hình, vân tay hoặc khuôn mặt nên chưa thể '
            'bật Khóa app. Hãy cài khóa màn hình trong Cài đặt của điện thoại.');
      }
      return;
    }
    // Xác thực thử một lần trước khi bật để chắc chắn người dùng vào lại được.
    final r = await _authenticator.authenticate('Xác thực để bật Khóa app');
    if (!mounted) return;
    if (r == AuthResult.success) {
      await AppLockSettings.setEnabled(settings, true);
      if (mounted) setState(() => _lockOn = true);
    } else if (r == AuthResult.systemError) {
      _showSnack(context,
          'Không xác thực được trên máy này nên chưa thể bật Khóa app.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (_loadedVersion != app.dataVersion) {
      _loadedVersion = app.dataVersion;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadFlags();
      });
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Cài đặt')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _sectionHeader('Địa điểm'),
          const SizedBox(height: 8),
          ...app.locations.map((loc) => _locationTile(context, loc, app)),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _openForm(context, null, app),
            icon: const Icon(Icons.add_location_alt_outlined),
            label: const Text('Thêm địa điểm'),
          ),
          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 8),
          _sectionHeader('Trợ lý AI'),
          const SizedBox(height: 8),
          ListTile(
            leading: const Icon(Icons.auto_awesome, color: AppColors.primary),
            title: const Text('Trợ lý AI (đọc số công tơ qua ảnh)'),
            subtitle: const Text('Bật/tắt, API key, model, quyền riêng tư'),
            trailing: const Icon(Icons.chevron_right),
            contentPadding: EdgeInsets.zero,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const AiSettingsScreen())),
          ),
          if (_showAssistant)
            ListTile(
              leading: const Icon(Icons.chat_outlined, color: AppColors.primary),
              title: const Text('Hỏi đáp dữ liệu bằng AI'),
              subtitle: const Text('Hỏi về tiền nợ, hợp đồng, điện nước...'),
              trailing: const Icon(Icons.chevron_right),
              contentPadding: EdgeInsets.zero,
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const AiAssistantScreen())),
            ),
          const SizedBox(height: 8),
          const Divider(),
          const SizedBox(height: 8),
          _sectionHeader('Tiện ích'),
          const SizedBox(height: 8),
          ListTile(
            leading:
                const Icon(Icons.notifications_active_outlined, color: AppColors.primary),
            title: const Text('Nhắc lịch'),
            subtitle: const Text(
                'Chốt số điện nước, hợp đồng sắp hết hạn, sao lưu (Android)'),
            trailing: const Icon(Icons.chevron_right),
            contentPadding: EdgeInsets.zero,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const ReminderSettingsScreen())),
          ),
          SwitchListTile(
            value: _lockOn,
            onChanged: _toggleLock,
            secondary: const Icon(Icons.lock_outline, color: AppColors.primary),
            title: const Text('Khóa app bằng vân tay/khuôn mặt/mã máy'),
            subtitle: const Text(
                'Hỏi lại khi mở app hoặc quay lại sau hơn 1 phút. Mặc định tắt.'),
            contentPadding: EdgeInsets.zero,
          ),
          const SizedBox(height: 8),
          const Divider(),
          const SizedBox(height: 8),
          _sectionHeader('Sao lưu & Khôi phục'),
          const SizedBox(height: 4),
          const Text(
            'File backup (.zip) bao gồm toàn bộ địa điểm, phòng, khách, hóa đơn, ảnh QR và (tùy chọn) ảnh công tơ.',
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 12),
          CheckboxListTile(
            value: _includeMedia,
            onChanged:
                _busy ? null : (v) => setState(() => _includeMedia = v ?? true),
            title: const Text('Bao gồm ảnh'),
            subtitle: const Text('Ảnh công tơ đính kèm hóa đơn (file backup sẽ nặng hơn)'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
          ),
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _backupDb(context),
            icon: const Icon(Icons.cloud_download),
            label: const Text('Xuất file backup (.zip)'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _restoreDb(context),
            icon: const Icon(Icons.cloud_upload),
            label: const Text('Khôi phục từ file backup'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _resetDb(context),
            icon: const Icon(Icons.restart_alt, color: Colors.red),
            label: const Text('Reset dữ liệu',
                style: TextStyle(color: Colors.red)),
          ),
          if (_busy) ...[
            const SizedBox(height: 16),
            const Center(child: CircularProgressIndicator()),
          ],
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () => AppUpdateService.checkAndPrompt(context, manual: true),
            icon: const Icon(Icons.system_update_outlined),
            label: const Text('Kiểm tra cập nhật'),
          ),
          const SizedBox(height: 24),
          Center(
            child: Text(
                '${AppConstants.appName} • v${AppConstants.appVersion}',
                style: const TextStyle(color: AppColors.textSecondary)),
          ),
        ],
      ),
    );
  }

  Widget _sectionHeader(String title) => Text(title,
      style: const TextStyle(
          fontWeight: FontWeight.bold,
          fontSize: 16,
          color: AppColors.textPrimary));

  Widget _locationTile(
      BuildContext context, Location loc, AppState app) {
    final isActive = loc.id == app.currentLocationId;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: isActive
            ? const BorderSide(color: AppColors.primary, width: 1.5)
            : BorderSide.none,
      ),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor:
              isActive ? AppColors.primary : Colors.grey.shade200,
          child: Icon(Icons.location_on,
              color: isActive ? Colors.white : AppColors.textSecondary,
              size: 20),
        ),
        title: Text(loc.name,
            style: TextStyle(
                fontWeight:
                    isActive ? FontWeight.bold : FontWeight.normal)),
        subtitle: loc.address != null ? Text(loc.address!) : null,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isActive)
              const Chip(
                label: Text('Đang dùng',
                    style: TextStyle(fontSize: 11, color: AppColors.primary)),
                backgroundColor: Color(0xFFE3F2FD),
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
              ),
            IconButton(
              icon: const Icon(Icons.edit_outlined, size: 20),
              onPressed: () => _openForm(context, loc, app),
            ),
          ],
        ),
        onTap: () async {
          await app.switchLocation(loc.id!);
        },
      ),
    );
  }

  Future<void> _openForm(
      BuildContext context, Location? loc, AppState app) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => LocationFormScreen(location: loc),
    ));
    // reloadLocations đã được gọi trong LocationFormScreen._save/_delete
  }

  Future<void> _backupDb(BuildContext context) async {
    setState(() => _busy = true);
    try {
      final zipPath = await BackupService.createBackup(
          includeMedia: _includeMedia,
          settings: context.read<AppState>().settingsRepo);
      if (!context.mounted) return;
      // Có mốc sao lưu mới -> đặt lại lịch nhắc sao lưu.
      await context.read<ReminderService>().reschedule(skipIfDisabled: true);
      if (!context.mounted) return;
      await Share.shareXFiles([XFile(zipPath)],
          text: 'Backup quản lý nhà trọ');
    } catch (e) {
      if (context.mounted) _showSnack(context, 'Lỗi backup: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreDb(BuildContext context) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['zip'],
    );
    if (result == null || result.files.isEmpty) return;
    final path = result.files.first.path;
    if (path == null) return;

    if (!context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Khôi phục dữ liệu'),
        content: const Text(
            'Toàn bộ dữ liệu hiện tại sẽ bị GHI ĐÈ bằng dữ liệu trong file backup. '
            'Hành động này không thể hoàn tác. Tiếp tục?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Hủy')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Khôi phục',
                  style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;

    setState(() => _busy = true);
    try {
      await BackupService.restoreBackup(path);
      if (!context.mounted) return;
      await context.read<AppState>().loadAll();
      // Cài đặt nhắc có thể khác sau khi khôi phục -> đặt lại lịch.
      if (context.mounted) await context.read<ReminderService>().reschedule();
      if (context.mounted) {
        _showSnack(context, 'Đã khôi phục dữ liệu thành công.');
      }
    } catch (e) {
      if (context.mounted) _showSnack(context, 'Lỗi khôi phục: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resetDb(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Xóa toàn bộ dữ liệu'),
        content: const Text(
            'Hành động này sẽ xóa tất cả địa điểm, phòng, khách thuê, hóa đơn. Không thể khôi phục.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Hủy')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child:
                  const Text('Xóa hết', style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await DatabaseHelper.instance.resetDatabase();
    if (!context.mounted) return;
    _showSnack(context,
        'Đã reset. Vui lòng khởi động lại app để load lại dữ liệu mẫu.');
  }

  void _showSnack(BuildContext context, String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}
