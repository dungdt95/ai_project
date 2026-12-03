import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/gemini_story_service.dart';
import 'ai_settings_provider.dart';

/// Mở bảng cài đặt Gemini API (API key, chọn model, độ dài chương mặc định).
/// Trả `true` nếu người dùng đã lưu cài đặt.
Future<bool?> showAiSettingsSheet(BuildContext context) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: const _AiSettingsSheet(),
    ),
  );
}

class _AiSettingsSheet extends ConsumerStatefulWidget {
  const _AiSettingsSheet();

  @override
  ConsumerState<_AiSettingsSheet> createState() => _AiSettingsSheetState();
}

class _AiSettingsSheetState extends ConsumerState<_AiSettingsSheet> {
  late final TextEditingController _keyController;
  late final TextEditingController _modelController;
  late int _targetWords;
  late bool _autoSummarize;
  bool _obscure = true;
  bool _testing = false;
  String? _testStatus;
  bool _testOk = false;

  static const _wordPresets = [800, 1500, 2500, 3500];

  @override
  void initState() {
    super.initState();
    final s = ref.read(aiSettingsProvider);
    _keyController = TextEditingController(text: s.apiKey);
    _modelController = TextEditingController(text: s.model);
    _targetWords = s.targetWords;
    _autoSummarize = s.autoSummarize;
  }

  @override
  void dispose() {
    _keyController.dispose();
    _modelController.dispose();
    super.dispose();
  }

  Future<void> _test() async {
    setState(() {
      _testing = true;
      _testStatus = null;
    });
    try {
      await ref
          .read(geminiStoryServiceProvider)
          .testConnection(
            apiKey: _keyController.text,
            model: _modelController.text,
          );
      if (mounted) {
        setState(() {
          _testing = false;
          _testOk = true;
          _testStatus = 'Kết nối Gemini thành công!';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _testing = false;
          _testOk = false;
          _testStatus = e.toString();
        });
      }
    }
  }

  Future<void> _save() async {
    await ref
        .read(aiSettingsProvider.notifier)
        .save(
          AiSettings(
            apiKey: _keyController.text.trim(),
            model: _modelController.text.trim().isEmpty
                ? GeminiStoryService.defaultModel
                : _modelController.text.trim(),
            targetWords: _targetWords,
            autoSummarize: _autoSummarize,
          ),
        );
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Cài đặt AI (Google Gemini)',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(
              'Lấy API Key miễn phí tại aistudio.google.com/apikey. Khóa chỉ lưu cục bộ trên máy của bạn.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _keyController,
              obscureText: _obscure,
              decoration: InputDecoration(
                labelText: 'Gemini API Key',
                hintText: 'AIza...',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  tooltip: _obscure ? 'Hiện khóa' : 'Ẩn khóa',
                  icon: Icon(
                    _obscure ? Icons.visibility : Icons.visibility_off,
                  ),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text('Chọn nhanh model', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in GeminiStoryService.presetModels)
                  ChoiceChip(
                    label: Text(p.label),
                    selected: _modelController.text.trim() == p.id,
                    onSelected: (_) =>
                        setState(() => _modelController.text = p.id),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _modelController,
              decoration: const InputDecoration(
                labelText: 'Tên model Gemini',
                hintText: GeminiStoryService.defaultModel,
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 14),
            Text(
              'Độ dài mặc định mỗi chương',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final w in _wordPresets)
                  ChoiceChip(
                    label: Text('~$w từ'),
                    selected: _targetWords == w,
                    onSelected: (_) => setState(() => _targetWords = w),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Tự cập nhật tóm tắt sau khi lưu chương'),
              subtitle: const Text(
                'Giúp AI nhớ tình tiết và nhân vật xuyên suốt nhiều chương',
              ),
              value: _autoSummarize,
              onChanged: (v) => setState(() => _autoSummarize = v),
            ),
            if (_testStatus != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _testOk
                      ? scheme.primaryContainer
                      : scheme.errorContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _testStatus!,
                  style: TextStyle(
                    color: _testOk
                        ? scheme.onPrimaryContainer
                        : scheme.onErrorContainer,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: _testing ? null : _test,
                  icon: _testing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.wifi_tethering),
                  label: const Text('Kiểm tra'),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Hủy'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _save,
                  child: const Text('Lưu'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
