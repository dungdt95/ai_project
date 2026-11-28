import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/m12_providers.dart';
import '../../app/providers.dart';
import '../../data/chat/chat_errors.dart';
import '../../data/chat/chat_llm_client.dart';
import '../../data/settings/settings_repository.dart';

/// Cài đặt "AI Sensei" (M12.1): API key (ẩn, chỉ lộ 4 ký tự cuối), kiểm tra kết nối, model, gửi ngữ cảnh học,
/// xoá lịch sử chat. API key nằm trong kho an toàn của thiết bị, KHÔNG ở progress.db (nên không vào sao lưu).
class AiSenseiSettingsScreen extends ConsumerStatefulWidget {
  const AiSenseiSettingsScreen({super.key});

  @override
  ConsumerState<AiSenseiSettingsScreen> createState() => _AiSenseiSettingsScreenState();
}

class _AiSenseiSettingsScreenState extends ConsumerState<AiSenseiSettingsScreen> {
  final _key = TextEditingController();
  final _model = TextEditingController();
  bool _customModel = false;
  bool _testing = false;
  String? _testResult;
  bool _testOk = false;
  String? _modelError;

  @override
  void initState() {
    super.initState();
    final m = ref.read(settingsProvider).chatModel;
    _customModel = m != defaultChatModel && m != liteChatModel;
    _model.text = _customModel ? m : '';
  }

  @override
  void dispose() {
    _key.dispose();
    _model.dispose();
    super.dispose();
  }

  Future<void> _saveKey() async {
    final k = _key.text.trim();
    if (k.isEmpty) return;
    await ref.read(apiKeyProvider.notifier).save(k);
    _key.clear();
    if (mounted) setState(() => _testResult = null);
  }

  Future<void> _test() async {
    setState(() {
      _testing = true;
      _testResult = null;
    });
    final model = ref.read(settingsProvider).chatModel;
    final err = await checkChatConnection(ref.read(chatLlmClientProvider), model);
    if (!mounted) return;
    setState(() {
      _testing = false;
      _testOk = err == null;
      _testResult = err == null ? 'Kết nối thành công. Sensei sẵn sàng.' : chatErrorMessage(err.code, model: model);
    });
  }

  Future<void> _saveCustomModel() async {
    final v = _model.text.trim();
    if (!isValidChatModel(v)) {
      setState(() => _modelError = 'ID model chỉ gồm chữ, số, dấu chấm, gạch ngang và gạch dưới.');
      return;
    }
    await ref.read(settingsProvider.notifier).setChatModel(v);
    if (mounted) setState(() => _modelError = null);
  }

  Future<void> _clearHistory() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xoá toàn bộ lịch sử chat?'),
        content: const Text('Mọi cuộc trò chuyện với Sensei và Bot đố offline sẽ bị xoá. Không thể hoàn tác.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
          FilledButton(
            key: const ValueKey('ai_clear_confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xoá'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(chatRepositoryProvider).deleteAll();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã xoá toàn bộ lịch sử chat.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final masked = ref.watch(apiKeyProvider).asData?.value;
    final s = ref.watch(settingsProvider);
    final ctl = ref.read(settingsProvider.notifier);
    final theme = Theme.of(context);
    final isDefault = s.chatModel == defaultChatModel && !_customModel;
    final isLite = s.chatModel == liteChatModel && !_customModel;
    return Scaffold(
      appBar: AppBar(title: const Text('AI Sensei')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('API key Gemini', style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          const SelectableText(
            'Lấy key miễn phí tại https://aistudio.google.com/apikey (đăng nhập Google, bấm "Create API key"), '
            'rồi dán vào ô dưới. Key chỉ lưu trong kho an toàn của máy, không vào sao lưu.',
            key: ValueKey('ai_help'),
          ),
          const SizedBox(height: 8),
          Text(
            masked == null ? 'Chưa có key' : 'Đã lưu key: $masked',
            key: const ValueKey('ai_key_status'),
            style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const ValueKey('ai_key_field'),
            controller: _key,
            obscureText: true,
            enableSuggestions: false,
            autocorrect: false,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Dán API key', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                key: const ValueKey('ai_key_save'),
                onPressed: _key.text.trim().isEmpty ? null : _saveKey,
                child: const Text('Lưu key'),
              ),
              OutlinedButton(
                key: const ValueKey('ai_key_test'),
                onPressed: masked == null || _testing ? null : _test,
                child: Text(_testing ? 'Đang kiểm tra...' : 'Kiểm tra kết nối'),
              ),
              TextButton(
                key: const ValueKey('ai_key_clear'),
                onPressed: masked == null ? null : () => ref.read(apiKeyProvider.notifier).clear(),
                child: const Text('Xoá key'),
              ),
            ],
          ),
          if (_testResult != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _testResult!,
                key: const ValueKey('ai_test_result'),
                style: TextStyle(color: _testOk ? theme.colorScheme.primary : theme.colorScheme.error),
              ),
            ),
          const Divider(height: 32),
          Text('Model', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                key: const ValueKey('ai_model_default'),
                label: const Text(defaultChatModel),
                selected: isDefault,
                onSelected: (_) {
                  setState(() => _customModel = false);
                  ctl.setChatModel(defaultChatModel);
                },
              ),
              ChoiceChip(
                key: const ValueKey('ai_model_lite'),
                label: const Text(liteChatModel),
                selected: isLite,
                onSelected: (_) {
                  setState(() => _customModel = false);
                  ctl.setChatModel(liteChatModel);
                },
              ),
              ChoiceChip(
                key: const ValueKey('ai_model_custom'),
                label: const Text('Tuỳ chỉnh'),
                selected: _customModel,
                onSelected: (_) => setState(() => _customModel = true),
              ),
            ],
          ),
          if (_customModel) ...[
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('ai_model_field'),
              controller: _model,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: 'ID model',
                helperText: 'Đang dùng: ${s.chatModel}',
                errorText: _modelError,
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  key: const ValueKey('ai_model_save'),
                  icon: const Icon(Icons.check),
                  tooltip: 'Dùng model này',
                  onPressed: _saveCustomModel,
                ),
              ),
            ),
          ],
          const Divider(height: 32),
          SwitchListTile(
            key: const ValueKey('ai_send_context_switch'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Gửi ngữ cảnh học'),
            subtitle: const Text(
              'Kèm tối đa 10 từ/mẫu hay quên và 5 lỗi sai gần đây (chỉ dạng chữ) để Sensei trả lời sát hơn. '
              'Tắt = chỉ gửi mục bạn đang hỏi. Không bao giờ gửi ghi chú cá nhân, email hay đường dẫn file.',
            ),
            value: s.chatSendContext,
            onChanged: ctl.setChatSendContext,
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const ValueKey('ai_clear_history'),
            onPressed: _clearHistory,
            icon: const Icon(Icons.delete_sweep_outlined),
            label: const Text('Xoá toàn bộ lịch sử chat'),
          ),
        ],
      ),
    );
  }
}
