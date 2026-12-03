import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/ai/gemini_client.dart';
import '../../data/providers.dart';
import '../shared_states.dart';

/// "Hỏi AI Chef": câu hỏi tự do ngoài ngữ cảnh món (khác SOS trong Cooking Mode).
Future<void> showAskChefSheet(
  BuildContext context, {
  String initialQuestion = '',
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => AskChefSheet(initialQuestion: initialQuestion),
  );
}

class AskChefSheet extends ConsumerStatefulWidget {
  const AskChefSheet({super.key, this.initialQuestion = ''});

  final String initialQuestion;

  @override
  ConsumerState<AskChefSheet> createState() => _AskChefSheetState();
}

class _AskChefSheetState extends ConsumerState<AskChefSheet> {
  late final TextEditingController _text;
  String? _answer;
  String? _error;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _text = TextEditingController(text: widget.initialQuestion);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final question = _text.text.trim();
    if (question.isEmpty || _loading) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
      _answer = null;
    });
    try {
      final answer = await ref
          .read(recipeAiServiceProvider)
          .askQuick(
            question: question,
            profile: ref.read(familyProfileProvider),
          );
      if (mounted) setState(() => _answer = answer);
    } on AiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasKey = ref.watch(apiKeyStatusProvider);
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: hasKey.when(
          loading: () => const SizedBox(height: 200, child: LoadingView()),
          error: (e, _) => SizedBox(
            height: 240,
            child: ErrorView(
              message: 'Không đọc được trạng thái API Key.',
              onRetry: () => ref.invalidate(apiKeyStatusProvider),
            ),
          ),
          data: (has) {
            if (!has) {
              return SizedBox(
                height: 360,
                child: NeedKeyView(
                  message: 'Cần API Key để hỏi AI Chef',
                  onOpenSettings: () {
                    Navigator.of(context).pop();
                    context.push('/settings');
                  },
                ),
              );
            }
            return ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              children: [
                Text('Hỏi AI Chef', style: theme.textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(
                  'Hỏi bất kỳ điều gì về nấu ăn, bảo quản, thay nguyên liệu.',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _text,
                  minLines: 2,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  decoration: const InputDecoration(
                    hintText: 'Ví dụ: thay sả bằng gì khi nấu cá kho?',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(120, 52),
                    ),
                    onPressed: _loading ? null : _send,
                    icon: const Icon(Icons.send),
                    label: const Text('Hỏi'),
                  ),
                ),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _error!,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                if (_answer != null)
                  Card(
                    margin: const EdgeInsets.only(top: 12),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: SelectableText(
                        _answer!,
                        style: const TextStyle(fontSize: 18, height: 1.4),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
