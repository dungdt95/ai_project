import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/constants.dart';
import '../../providers/app_state.dart';
import '../../services/notification_service.dart';

/// Màn "Nhắc lịch": công tắc tổng (mặc định TẮT) + 3 loại nhắc.
class ReminderSettingsScreen extends StatefulWidget {
  const ReminderSettingsScreen({super.key});

  @override
  State<ReminderSettingsScreen> createState() => _ReminderSettingsScreenState();
}

class _ReminderSettingsScreenState extends State<ReminderSettingsScreen> {
  ReminderSettings _cfg = const ReminderSettings();
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final cfg =
        await ReminderSettings.load(context.read<AppState>().settingsRepo);
    if (!mounted) return;
    setState(() {
      _cfg = cfg;
      _loading = false;
    });
  }

  Future<void> _toggleMaster(bool on) async {
    final service = context.read<ReminderService>();
    final ok = await service.setEnabled(on);
    if (!mounted) return;
    if (on && !ok) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Chưa được cấp quyền thông báo. Hãy cho phép thông '
              'báo cho app trong Cài đặt của điện thoại rồi bật lại.')));
    }
    await _load();
  }

  Future<void> _setFlag(String key, bool v) async {
    final app = context.read<AppState>();
    final service = context.read<ReminderService>();
    await app.settingsRepo.set(key, v ? '1' : '0');
    await service.reschedule();
    await _load();
  }

  Future<void> _setInt(String key, int v) async {
    final app = context.read<AppState>();
    final service = context.read<ReminderService>();
    await app.settingsRepo.set(key, v.toString());
    await service.reschedule();
    await _load();
  }

  Future<void> _pickDay() async {
    final day = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Chọn ngày trong tháng'),
        children: [
          SizedBox(
            width: 280,
            height: 320,
            child: GridView.count(
              crossAxisCount: 7,
              padding: const EdgeInsets.all(8),
              children: [
                for (var d = 1; d <= 28; d++)
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, d),
                    style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        backgroundColor:
                            d == _cfg.meterDay ? Colors.blue.shade50 : null),
                    child: Text('$d'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    if (day != null) await _setInt(ReminderSettings.keyMeterDay, day);
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(
      context: context,
      initialTime:
          TimeOfDay(hour: _cfg.meterHour, minute: _cfg.meterMinute),
    );
    if (t == null || !mounted) return;
    final settings = context.read<AppState>().settingsRepo;
    final service = context.read<ReminderService>();
    await settings.set(ReminderSettings.keyMeterHour, t.hour.toString());
    await settings.set(ReminderSettings.keyMeterMinute, t.minute.toString());
    await service.reschedule();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final supported = context.read<ReminderService>().isSupported;
    return Scaffold(
      appBar: AppBar(title: const Text('Nhắc lịch')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (!supported)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(12),
                      child: Text(
                          'Chỉ hỗ trợ Android. Trên Windows chưa nhắc lịch được.',
                          style: TextStyle(color: AppColors.textSecondary)),
                    ),
                  ),
                SwitchListTile(
                  value: _cfg.enabled,
                  onChanged: supported ? _toggleMaster : null,
                  title: const Text('Bật nhắc lịch'),
                  subtitle: const Text(
                      'Thông báo có thể trễ vài phút để tiết kiệm pin. '
                      'Tắt thì mọi lịch nhắc đã đặt đều bị hủy.'),
                  contentPadding: EdgeInsets.zero,
                ),
                const Divider(),
                SwitchListTile(
                  value: _cfg.meterOn,
                  onChanged: supported && _cfg.enabled
                      ? (v) => _setFlag(ReminderSettings.keyMeterOn, v)
                      : null,
                  title: const Text('Nhắc chốt số điện nước hằng tháng'),
                  contentPadding: EdgeInsets.zero,
                ),
                ListTile(
                  enabled: supported && _cfg.enabled && _cfg.meterOn,
                  title: Text('Ngày ${_cfg.meterDay} hằng tháng'),
                  subtitle: const Text('Chọn ngày từ 1 đến 28'),
                  trailing: const Icon(Icons.chevron_right),
                  contentPadding: EdgeInsets.zero,
                  onTap: _pickDay,
                ),
                ListTile(
                  enabled: supported && _cfg.enabled && _cfg.meterOn,
                  title: Text(
                      'Lúc ${_cfg.meterHour.toString().padLeft(2, '0')}:'
                      '${_cfg.meterMinute.toString().padLeft(2, '0')}'),
                  trailing: const Icon(Icons.chevron_right),
                  contentPadding: EdgeInsets.zero,
                  onTap: _pickTime,
                ),
                const Divider(),
                SwitchListTile(
                  value: _cfg.contractOn,
                  onChanged: supported && _cfg.enabled
                      ? (v) => _setFlag(ReminderSettings.keyContractOn, v)
                      : null,
                  title: const Text('Nhắc hợp đồng sắp hết hạn'),
                  subtitle: const Text(
                      'Trước 15 ngày và trước 7 ngày, cho từng khách đang thuê (9:00 sáng).'),
                  contentPadding: EdgeInsets.zero,
                ),
                SwitchListTile(
                  value: _cfg.backupOn,
                  onChanged: supported && _cfg.enabled
                      ? (v) => _setFlag(ReminderSettings.keyBackupOn, v)
                      : null,
                  title: const Text('Nhắc sao lưu dữ liệu'),
                  subtitle: const Text(
                      'Nhắc khi quá 30 ngày chưa xuất file backup (9:00 sáng).'),
                  contentPadding: EdgeInsets.zero,
                ),
              ],
            ),
    );
  }
}
