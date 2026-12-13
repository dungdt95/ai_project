import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/ai_settings.dart';
import '../../core/ai/gemini_client.dart';
import '../../data/pantry_providers.dart';
import '../../core/utils/daily_reminder.dart';
import '../../data/providers.dart';
import '../../data/stats_providers.dart';
import '../../services/app_update_service.dart';
import '../shared_states.dart';

/// Cài đặt AI: API key (ẩn/xoá/kiểm tra) và chọn model.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _keyController = TextEditingController();
  bool _obscure = true;
  bool _busy = false;
  bool _checkingUpdate = false;
  String? _message;
  bool _messageIsError = false;
  List<String>? _fetchedModels;

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  void _show(String text, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _message = text;
      _messageIsError = error;
    });
  }

  Future<void> _saveKey() async {
    final key = _keyController.text.trim();
    if (key.isEmpty) {
      _show('Hãy dán API Key trước khi lưu.', error: true);
      return;
    }
    await ref.read(apiKeyStatusProvider.notifier).save(key);
    _keyController.clear();
    _show('Đã lưu API Key an toàn trên máy.');
  }

  Future<void> _deleteKey() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xoá API Key?'),
        content: const Text(
          'Các tính năng AI sẽ không dùng được cho đến khi nhập key mới.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Giữ lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Xoá'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(apiKeyStatusProvider.notifier).clear();
    _show('Đã xoá API Key.');
  }

  /// Gọi ListModels bằng key đang nhập (nếu có) hoặc key đã lưu.
  Future<List<String>?> _loadModels({required bool announce}) async {
    setState(() => _busy = true);
    try {
      final typed = _keyController.text.trim();
      final models = await ref
          .read(recipeAiServiceProvider)
          .listModels(apiKey: typed.isEmpty ? null : typed);
      if (!mounted) return null;
      setState(() => _fetchedModels = models);
      if (announce) {
        _show('Key hợp lệ. Có ${models.length} model dùng được.');
      }
      return models;
    } on AiException catch (e) {
      _show(e.message, error: true);
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleReminder(bool value) async {
    final messenger = ScaffoldMessenger.of(context);
    final granted = await ref
        .read(dailyReminderProvider.notifier)
        .setEnabled(value);
    if (!granted && mounted) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Chưa có quyền thông báo. Hãy cho phép thông báo cho Bếp Nhà AI '
            'trong Cài đặt của điện thoại.',
          ),
        ),
      );
    }
  }

  Future<void> _pickReminderTime(int minutes) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
      helpText: 'Giờ nhắc nấu ăn',
    );
    if (picked == null || !mounted) return;
    await ref
        .read(dailyReminderProvider.notifier)
        .setMinutes(picked.hour * 60 + picked.minute);
  }

  Widget _dailyReminderTiles() {
    final reminder = ref.watch(dailyReminderProvider);
    return Column(
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Nhắc nấu ăn hằng ngày'),
          subtitle: const Text(
            'Mặc định tắt. Nhắc món trong thực đơn hôm nay hoặc giữ chuỗi ngày nấu.',
          ),
          value: reminder.enabled,
          onChanged: _toggleReminder,
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          enabled: reminder.enabled,
          leading: const Icon(Icons.schedule),
          title: const Text('Giờ nhắc'),
          trailing: Text(
            formatReminderTime(reminder.minutes),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          onTap: reminder.enabled
              ? () => _pickReminderTime(reminder.minutes)
              : null,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = ref.watch(apiKeyStatusProvider);
    final model = ref.watch(aiSettingsProvider).model;
    final options = <String>{
      ...AiSettings.availableModels,
      ...?_fetchedModels,
      model,
    }.toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Cài đặt AI')),
      body: status.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(
          message: 'Không đọc được trạng thái API Key.',
          onRetry: () => ref.invalidate(apiKeyStatusProvider),
        ),
        data: (hasKey) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Gemini API Key', style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              hasKey
                  ? 'Đã có key được lưu an toàn trên máy.'
                  : 'Chưa có key. Lấy key miễn phí tại aistudio.google.com '
                        'rồi dán vào ô bên dưới.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _keyController,
              obscureText: _obscure,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: hasKey ? 'Thay bằng key mới' : 'Dán API Key',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  tooltip: _obscure ? 'Hiện key' : 'Ẩn key',
                  icon: Icon(
                    _obscure ? Icons.visibility : Icons.visibility_off,
                  ),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: _busy ? null : _saveKey,
                  icon: const Icon(Icons.save),
                  label: const Text('Lưu key'),
                ),
                OutlinedButton.icon(
                  onPressed:
                      _busy || (!hasKey && _keyController.text.trim().isEmpty)
                      ? null
                      : () => _loadModels(announce: true),
                  icon: const Icon(Icons.verified_outlined),
                  label: const Text('Kiểm tra key'),
                ),
                if (hasKey)
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _deleteKey,
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Xoá key'),
                  ),
              ],
            ),
            if (_busy)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: LinearProgressIndicator(),
              ),
            if (_message != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  _message!,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: _messageIsError
                        ? theme.colorScheme.error
                        : theme.colorScheme.primary,
                  ),
                ),
              ),
            const Divider(height: 32),
            Text('Model AI', style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: model,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (final m in options)
                        DropdownMenuItem(value: m, child: Text(m)),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        ref.read(aiSettingsProvider.notifier).setModel(v);
                      }
                    },
                  ),
                ),
                IconButton(
                  tooltip: 'Tải danh sách model',
                  onPressed:
                      _busy || !hasKey && _keyController.text.trim().isEmpty
                      ? null
                      : () => _loadModels(announce: false),
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Key chỉ lưu trong kho an toàn của điện thoại và chỉ được gửi tới '
              'Google khi bạn dùng tính năng AI.',
              style: theme.textTheme.bodyMedium,
            ),
            const Divider(height: 32),
            Text('Tủ lạnh', style: theme.textTheme.titleLarge),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Nhắc hạn dùng'),
              subtitle: const Text(
                'Báo lúc 8 giờ sáng, một ngày trước khi đồ trong tủ hết hạn.',
              ),
              value: ref.watch(pantryRemindersEnabledProvider),
              onChanged: (v) =>
                  ref.read(pantryRemindersEnabledProvider.notifier).set(v),
            ),
            const Divider(height: 32),
            Text('Nhắc nấu ăn', style: theme.textTheme.titleLarge),
            _dailyReminderTiles(),
            const Divider(height: 32),
            Text('Ứng dụng', style: theme.textTheme.titleLarge),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.system_update_outlined),
              title: const Text('Kiểm tra cập nhật'),
              subtitle: const Text('Tải và cài đặt phiên bản mới nhất'),
              trailing: _checkingUpdate
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.chevron_right),
              onTap: _checkingUpdate
                  ? null
                  : () async {
                      setState(() => _checkingUpdate = true);
                      try {
                        await AppUpdateService.checkAndPrompt(
                          context,
                          manual: true,
                        );
                      } finally {
                        if (mounted) setState(() => _checkingUpdate = false);
                      }
                    },
            ),
          ],
        ),
      ),
    );
  }
}
