import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../shared/dialogs.dart';
import 'ai_settings.dart';
import 'gemini_client.dart';

/// Màn hình cài đặt Trợ lý AI (Gemini API Key, model, kiểm tra kết nối).
class AiSettingsPage extends StatefulWidget {
  const AiSettingsPage({
    super.key,
    this.settings,
    this.client,
  });

  final AiSettings? settings;
  final GeminiClient? client;

  @override
  State<AiSettingsPage> createState() => _AiSettingsPageState();
}

class _AiSettingsPageState extends State<AiSettingsPage> {
  late final AiSettings _settings = widget.settings ?? appAiSettings;
  late final GeminiClient _client = widget.client ?? GeminiClient();
  late final bool _ownsClient = widget.client == null;

  final _keyController = TextEditingController();
  final _modelController = TextEditingController();
  bool _obscureKey = true;
  bool _testing = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _initFields();
  }

  Future<void> _initFields() async {
    if (!_settings.isLoaded) await _settings.load();
    if (!mounted) return;
    _keyController.text = _settings.apiKey;
    _modelController.text = _settings.model;
    setState(() {});
  }

  @override
  void dispose() {
    _keyController.dispose();
    _modelController.dispose();
    if (_ownsClient) _client.close();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await _settings.setApiKey(_keyController.text);
      await _settings.setModel(_modelController.text);
      if (!mounted) return;
      _modelController.text = _settings.model;
      showSnack(context, 'Đã lưu cấu hình Trợ lý AI.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _clearKey() async {
    _keyController.clear();
    await _settings.clearApiKey();
    if (mounted) {
      setState(() {});
      showSnack(context, 'Đã xóa Gemini API Key.');
    }
  }

  Future<void> _testConnection() async {
    setState(() => _testing = true);
    try {
      final model = _modelController.text.trim().isEmpty
          ? kDefaultGeminiModel
          : _modelController.text.trim();
      await _client.testConnection(
        apiKey: _keyController.text.trim(),
        model: model,
      );
      if (mounted) {
        showSnack(context, 'Kết nối thành công tới $model!');
      }
    } on GeminiException catch (e) {
      if (mounted) {
        await showErrorDialog(context, 'Kiểm tra kết nối thất bại', e.message);
      }
    } catch (e) {
      if (mounted) {
        await showErrorDialog(context, 'Kiểm tra kết nối thất bại', '$e');
      }
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _openAiStudio() async {
    final uri = Uri.parse('https://aistudio.google.com/apikey');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) {
        showSnack(context, 'Mở trình duyệt tới: https://aistudio.google.com/apikey');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Cài đặt Trợ lý AI')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: scheme.secondaryContainer.withValues(alpha: 0.4),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.lock_outline, color: scheme.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'ByBrowser vẫn đọc và sửa file 100% offline. API Key được '
                      'lưu trong bộ nhớ bảo mật của Android và chỉ gửi nội dung '
                      'tài liệu lên Google Gemini khi bạn chủ động mở Trợ lý AI.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _keyController,
            obscureText: _obscureKey,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: 'Gemini API Key',
              hintText: 'AIza...',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: _obscureKey ? 'Hiện key' : 'Ẩn key',
                icon: Icon(
                  _obscureKey ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                ),
                onPressed: () => setState(() => _obscureKey = !_obscureKey),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _openAiStudio,
              icon: const Icon(Icons.open_in_new, size: 16),
              label: const Text('Lấy API Key miễn phí tại Google AI Studio'),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _modelController,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'Model Gemini',
              hintText: kDefaultGeminiModel,
              helperText: 'Mặc định: $kDefaultGeminiModel',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: const Icon(Icons.save_outlined),
                  label: const Text('Lưu cấu hình'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _testing ? null : _testConnection,
                  icon: _testing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.network_check),
                  label: const Text('Kiểm tra'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_settings.hasApiKey)
            TextButton.icon(
              onPressed: _clearKey,
              icon: Icon(Icons.delete_outline, color: scheme.error),
              label: Text(
                'Xóa API Key đã lưu',
                style: TextStyle(color: scheme.error),
              ),
            ),
        ],
      ),
    );
  }
}
