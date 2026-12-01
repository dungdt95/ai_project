import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/constants.dart';
import '../../providers/app_state.dart';
import '../../services/ai/ai_assistant_service.dart';
import '../../services/ai/ai_config_service.dart';
import '../../services/ai/assistant_tools.dart';
import '../../services/ai/gemini_client.dart';
import '../../widgets/ai_feature_widgets.dart';

const List<String> kQuickQuestions = [
  'Phòng nào chưa đóng tiền tháng này?',
  'Tóm tắt tình hình tháng này',
  'Phòng nào dùng điện nước bất thường?',
  'Hợp đồng nào sắp hết hạn?',
];

class _ChatMessage {
  final bool fromUser;
  final String text;
  final List<GeminiToolCall> calls;
  final bool isError;
  _ChatMessage(this.fromUser, this.text,
      {this.calls = const [], this.isError = false});
}

/// Chat hỏi đáp dữ liệu bằng AI (Function Calling, chỉ đọc). Lịch sử chỉ nằm
/// trong bộ nhớ, đóng màn hình là mất.
class AiAssistantScreen extends StatefulWidget {
  const AiAssistantScreen({super.key});

  @override
  State<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends State<AiAssistantScreen> {
  late final GeminiClient _client;
  late final AiAssistantService _service;
  final _inputCtrl = TextEditingController();
  final _scroll = ScrollController();
  final List<_ChatMessage> _messages = [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final app = context.read<AppState>();
    _client = GeminiClient();
    _service = AiAssistantService(
      client: _client,
      tools: AssistantTools(app),
      config: AiConfigService(app.settingsRepo),
    );
  }

  @override
  void dispose() {
    _client.close();
    _inputCtrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send(String question) async {
    final q = question.trim();
    if (q.isEmpty || _busy) return;
    if (!await ensureDataConsent(context)) return;
    if (!mounted) return;
    _inputCtrl.clear();
    setState(() {
      _messages.add(_ChatMessage(true, q));
      _busy = true;
    });
    _scrollToEnd();
    try {
      final a = await _service.ask(q);
      if (!mounted) return;
      setState(() => _messages.add(_ChatMessage(
          false, a.text.isEmpty ? 'AI không trả lời được.' : a.text,
          calls: a.calls)));
    } on GeminiException catch (e) {
      if (mounted) {
        setState(() =>
            _messages.add(_ChatMessage(false, e.message, isError: true)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
      _scrollToEnd();
    }
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
      }
    });
  }

  String _callLabel(GeminiToolCall c) {
    final args = c.args.entries.map((e) => '${e.key}=${e.value}').join(', ');
    return '${c.name}($args)';
  }

  Widget _bubble(_ChatMessage m) {
    final color = m.fromUser
        ? AppColors.primary
        : (m.isError ? Colors.red.shade50 : Colors.grey.shade100);
    final textColor = m.fromUser ? Colors.white : AppColors.textPrimary;
    return Align(
      alignment: m.fromUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.all(12),
        constraints:
            BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.85),
        decoration: BoxDecoration(
            color: color, borderRadius: BorderRadius.circular(12)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText(m.text, style: TextStyle(color: textColor)),
            if (m.calls.isNotEmpty) ...[
              const SizedBox(height: 8),
              const Text('Đã tra cứu:',
                  style: TextStyle(
                      fontSize: 11, color: AppColors.textSecondary)),
              for (final c in m.calls)
                Text('• ${_callLabel(c)}',
                    style: const TextStyle(
                        fontSize: 11, color: AppColors.textSecondary)),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Hỏi đáp dữ liệu AI'),
        actions: [
          if (_messages.isNotEmpty)
            IconButton(
              tooltip: 'Xóa cuộc trò chuyện',
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: _busy
                  ? null
                  : () => setState(() {
                        _messages.clear();
                        _service.clear();
                      }),
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _messages.isEmpty
                ? ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      const Text(
                          'Hỏi về dữ liệu nhà trọ của bạn. AI chỉ đọc dữ liệu '
                          '(không sửa), con số lấy từ kết quả tra cứu.',
                          style: TextStyle(color: AppColors.textSecondary)),
                      const SizedBox(height: 12),
                      for (final q in kQuickQuestions)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: OutlinedButton(
                            onPressed: () => _send(q),
                            child: Align(
                                alignment: Alignment.centerLeft,
                                child: Text(q)),
                          ),
                        ),
                    ],
                  )
                : ListView(
                    controller: _scroll,
                    padding: const EdgeInsets.all(12),
                    children: [
                      for (final m in _messages) _bubble(m),
                      if (_busy)
                        const Padding(
                          padding: EdgeInsets.all(8),
                          child: Row(children: [
                            SizedBox(
                                width: 16,
                                height: 16,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2)),
                            SizedBox(width: 8),
                            Text('Đang tra cứu...'),
                          ]),
                        ),
                    ],
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _inputCtrl,
                      textInputAction: TextInputAction.send,
                      onSubmitted: _send,
                      decoration: const InputDecoration(
                          hintText: 'Nhập câu hỏi...',
                          border: OutlineInputBorder(),
                          isDense: true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _busy ? null : () => _send(_inputCtrl.text),
                    icon: const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
