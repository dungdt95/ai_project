import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../services/ai/ai_assistant.dart';
import '../../../services/ai/ai_client.dart';
import '../../../services/ai/ai_providers.dart';
import '../../../services/ai/ai_tools.dart';

class _ChatLine {
  final String text;
  final bool fromUser;
  final bool isError;
  const _ChatLine(this.text, {this.fromUser = false, this.isError = false});
}

/// Trợ lý hỏi đáp. Lịch sử chỉ nằm trong bộ nhớ của màn hình này.
class AiAssistantScreen extends ConsumerStatefulWidget {
  const AiAssistantScreen({super.key});

  @override
  ConsumerState<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends ConsumerState<AiAssistantScreen> {
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();
  final _lines = <_ChatLine>[];
  AiAssistant? _assistant;
  bool _busy = false;

  static const _suggestions = [
    'Tháng này tôi chi bao nhiêu?',
    'Danh mục nào tôi chi nhiều nhất tháng trước?',
    'Ngân sách của tôi đang thế nào?',
  ];

  @override
  void dispose() {
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send([String? preset]) async {
    final q = (preset ?? _ctrl.text).trim();
    if (q.isEmpty || _busy) return;
    _ctrl.clear();
    setState(() {
      _lines.add(_ChatLine(q, fromUser: true));
      _busy = true;
    });
    _scrollDown();
    try {
      _assistant ??= AiAssistant(await ref.read(aiConfigServiceProvider).createClient(), AiTools());
      final answer = await _assistant!.ask(q);
      _add(_ChatLine(answer));
    } on AiException catch (e) {
      _add(_ChatLine(e.message, isError: true));
    } catch (e) {
      debugPrint('Trợ lý AI lỗi: ${e.runtimeType}');
      _add(const _ChatLine('Có lỗi xảy ra. Vui lòng thử lại.', isError: true));
    }
  }

  void _add(_ChatLine line) {
    if (!mounted) return;
    setState(() {
      _lines.add(line);
      _busy = false;
    });
    _scrollDown();
  }

  void _scrollDown() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.animateTo(_scroll.position.maxScrollExtent,
              duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
        }
      });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ready = ref.watch(aiReadyProvider).valueOrNull ?? false;
    return Scaffold(
      appBar: AppBar(title: const Text('Hỏi trợ lý AI')),
      body: Column(
        children: [
          Expanded(
            child: _lines.isEmpty
                ? ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Text(
                        ready
                            ? 'Hỏi về thu chi, ngân sách, sổ tiết kiệm hoặc nợ của bạn. Trợ lý chỉ đọc số liệu tổng hợp, không sửa dữ liệu.'
                            : 'Hãy bật AI và nhập khóa API trong Cài đặt > Trợ lý AI.',
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: 12),
                      if (ready)
                        for (final s in _suggestions)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: ActionChip(label: Text(s), onPressed: () => _send(s)),
                          ),
                    ],
                  )
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.all(12),
                    itemCount: _lines.length + (_busy ? 1 : 0),
                    itemBuilder: (_, i) {
                      if (i == _lines.length) {
                        return const Padding(
                          padding: EdgeInsets.all(8),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: SizedBox(
                                width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                          ),
                        );
                      }
                      final l = _lines[i];
                      return Align(
                        alignment: l.fromUser ? Alignment.centerRight : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          constraints:
                              BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.82),
                          decoration: BoxDecoration(
                            color: l.fromUser
                                ? scheme.primaryContainer
                                : (l.isError ? scheme.errorContainer : scheme.surfaceContainerHighest),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: SelectableText(
                            l.text,
                            style: TextStyle(
                              color: l.fromUser
                                  ? scheme.onPrimaryContainer
                                  : (l.isError ? scheme.onErrorContainer : scheme.onSurface),
                            ),
                          ),
                        ),
                      );
                    },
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
                      controller: _ctrl,
                      enabled: ready,
                      minLines: 1,
                      maxLines: 3,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(
                        hintText: 'Nhập câu hỏi...',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: 'Gửi',
                    onPressed: (ready && !_busy) ? _send : null,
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
