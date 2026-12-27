import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_info.dart';
import '../../core/providers/app_providers.dart';
import '../../services/ai/ai_client.dart';
import '../../services/ai/gemini_client.dart';
import '../../services/app_update_service.dart';

class SettingsTab extends ConsumerStatefulWidget {
  const SettingsTab({super.key});

  @override
  ConsumerState<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends ConsumerState<SettingsTab> {
  final _keyCtrl = TextEditingController();
  bool _obscureKey = true;
  bool _testing = false;
  bool _aiEnabled = false;
  bool _hasSavedKey = false;
  String _model = kDefaultGeminiModel;
  String? _statusMsg;

  @override
  void initState() {
    super.initState();
    _loadAiConfig();
  }

  @override
  void dispose() {
    _keyCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAiConfig() async {
    final cfg = ref.read(aiConfigServiceProvider);
    final enabled = await cfg.isEnabled();
    final hasKey = await cfg.hasApiKey();
    final model = await cfg.getModel();
    if (!mounted) return;
    setState(() {
      _aiEnabled = enabled;
      _hasSavedKey = hasKey;
      _model =
          kSupportedGeminiModels.contains(model) ? model : kDefaultGeminiModel;
    });
  }

  Future<void> _saveAiConfig() async {
    final cfg = ref.read(aiConfigServiceProvider);
    await cfg.setEnabled(_aiEnabled);
    await cfg.setModel(_model);
    if (_keyCtrl.text.trim().isNotEmpty) {
      await cfg.setApiKey(_keyCtrl.text.trim());
      _keyCtrl.clear();
    }
    bumpDataVersion(ref);
    await _loadAiConfig();
    if (!mounted) return;
    setState(() =>
        _statusMsg = 'Đã lưu cấu hình Gemini Free an toàn vào Secure Storage.');
  }

  Future<void> _testConnection() async {
    setState(() {
      _testing = true;
      _statusMsg = null;
    });
    try {
      final cfg = ref.read(aiConfigServiceProvider);
      final overrideKey =
          _keyCtrl.text.trim().isEmpty ? null : _keyCtrl.text.trim();
      final msg = await cfg.testConnection(
        overrideKey: overrideKey,
        overrideModel: _model,
      );
      if (!mounted) return;
      setState(() => _statusMsg = msg);
    } on AiException catch (e) {
      if (!mounted) return;
      setState(() => _statusMsg = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _statusMsg =
          'Không thể kết nối tới Gemini. Kiểm tra mạng và thử lại.');
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _clearKey() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa khóa API?'),
        content: const Text(
            'Khóa Gemini sẽ bị xóa khỏi bộ nhớ bảo mật của thiết bị.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Hủy')),
          FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Xóa')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await ref.read(aiConfigServiceProvider).clearApiKey();
    bumpDataVersion(ref);
    await _loadAiConfig();
    if (!mounted) return;
    setState(() => _statusMsg = 'Đã xóa khóa API.');
  }

  Future<void> _exportBackup() async {
    final jsonStr = await ref.read(backupServiceProvider).exportBackupJson();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sao lưu Dữ liệu JSON'),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Bản sao lưu chứa toàn bộ Tướng, Chiến pháp, Đồ, Ngựa, 5 Đội, Meta & Chiến báo (KHÔNG chứa API Key).',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 180,
                child: SingleChildScrollView(
                  child: SelectableText(jsonStr,
                      style: const TextStyle(fontSize: 11)),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Đóng')),
          FilledButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: jsonStr));
              if (ctx.mounted) {
                Navigator.of(ctx).pop();
              }
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                      content:
                          Text('Đã sao chép JSON sao lưu vào bộ nhớ tạm!')),
                );
              }
            },
            icon: const Icon(Icons.copy, size: 18),
            label: const Text('Sao chép'),
          ),
        ],
      ),
    );
  }

  Future<void> _importBackup() async {
    final inputCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Khôi phục từ JSON'),
        content: TextField(
          controller: inputCtrl,
          maxLines: 6,
          decoration: const InputDecoration(
            hintText: 'Dán nội dung JSON sao lưu vào đây...',
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Hủy')),
          FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Khôi phục')),
        ],
      ),
    );
    final raw = inputCtrl.text.trim();
    inputCtrl.dispose();
    if (ok != true || raw.isEmpty || !mounted) return;
    try {
      await ref.read(backupServiceProvider).importBackupJson(raw);
      bumpDataVersion(ref);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Khôi phục dữ liệu thành công!')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('JSON không hợp lệ. Không thể khôi phục.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final scheme = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Trợ lý AI — Gemini Free Tier',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 4),
                Text(
                  'Tạo khóa miễn phí 30 giây tại aistudio.google.com/apikey. Khóa chỉ lưu trong Secure Storage của máy.',
                  style:
                      TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Bật tính năng Quét ảnh & Đề xuất AI'),
                  value: _aiEnabled,
                  onChanged: (v) => setState(() => _aiEnabled = v),
                ),
                DropdownButtonFormField<String>(
                  initialValue: _model,
                  decoration:
                      const InputDecoration(labelText: 'Model Gemini Free'),
                  items: [
                    for (final m in kSupportedGeminiModels)
                      DropdownMenuItem(value: m, child: Text(m)),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _model = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _keyCtrl,
                  obscureText: _obscureKey,
                  decoration: InputDecoration(
                    labelText: _hasSavedKey
                        ? 'Khóa API (đã lưu — nhập mới để thay)'
                        : 'Nhập khóa Gemini API Key',
                    suffixIcon: IconButton(
                      icon: Icon(_obscureKey
                          ? Icons.visibility_off
                          : Icons.visibility),
                      onPressed: () =>
                          setState(() => _obscureKey = !_obscureKey),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton(
                        onPressed: _saveAiConfig,
                        child: const Text('Lưu cấu hình')),
                    FilledButton.tonal(
                      onPressed: _testing ? null : _testConnection,
                      child: Text(_testing ? 'Đang thử...' : 'Test kết nối'),
                    ),
                    if (_hasSavedKey)
                      TextButton(
                          onPressed: _clearKey, child: const Text('Xóa khóa')),
                  ],
                ),
                if (_statusMsg != null) ...[
                  const SizedBox(height: 10),
                  Text(_statusMsg!,
                      style: TextStyle(fontSize: 12.5, color: scheme.primary)),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Giao diện (Dark / Light Mode)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 10),
                SegmentedButton<ThemeMode>(
                  segments: const [
                    ButtonSegment(
                        value: ThemeMode.system, label: Text('Hệ thống')),
                    ButtonSegment(value: ThemeMode.light, label: Text('Sáng')),
                    ButtonSegment(value: ThemeMode.dark, label: Text('Tối')),
                  ],
                  selected: {themeMode},
                  onSelectionChanged: (s) =>
                      ref.read(themeModeProvider.notifier).setMode(s.first),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Sao lưu & Khôi phục dữ liệu',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _exportBackup,
                        icon: const Icon(Icons.upload_file_outlined, size: 18),
                        label: const Text('Xuất JSON'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _importBackup,
                        icon: const Icon(Icons.download_outlined, size: 18),
                        label: const Text('Nhập JSON'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    onPressed: () =>
                        AppUpdateService.checkAndPrompt(context, manual: true),
                    icon: const Icon(Icons.system_update_outlined, size: 18),
                    label: const Text('Kiểm tra cập nhật (GitHub Releases)'),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '$kAppName v$kAppVersion · Tài khoản khởi tạo: $kDefaultAccount',
                  style:
                      TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
