import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jpack_core/jpack_core.dart';

import '../../app/m12_providers.dart';
import '../../app/m6_providers.dart';
import '../../app/study_providers.dart';
import '../../data/chat/chat_context_ref.dart';
import '../../data/chat/chat_models.dart';
import '../../data/chat/offline_drill_bot.dart';
import '../../data/gamification/combo_tracker.dart';
import '../../data/mistakes/mistake_repository.dart';
import '../../data/progress_db/progress_database.dart';
import '../exercises/exercise_widgets.dart';
import '../exercises/grammar_drill_widgets.dart';
import '../widgets/combo_badge.dart';
import 'chat_bubble.dart';
import 'chat_launcher.dart';

String _sourceLabel(BotSource s) => switch (s) {
  BotSource.mistake => 'Từ Sổ lỗi sai',
  BotSource.grammarDrill => 'Luyện nhanh ngữ pháp liên quan',
  BotSource.weakCard => 'Từ hay quên',
};

/// Khung chat của Bot đố offline (không mạng): bot hỏi lần lượt, bạn trả lời bằng chính widget bài tập có sẵn.
/// Đúng → khen + `markResolved` (với câu của Sổ lỗi sai); sai → giải thích + `recordWrong`, đúng như luồng
/// "Làm lại câu sai". Mọi lượt hỏi/đáp được ghi vào lịch sử phiên. Phiên cũ mở lại chỉ để xem.
class DrillChatView extends ConsumerStatefulWidget {
  const DrillChatView({super.key, required this.session});

  final ChatSessionRow session;

  @override
  ConsumerState<DrillChatView> createState() => _DrillChatViewState();
}

class _DrillChatViewState extends ConsumerState<DrillChatView> {
  OfflineDrillBot? _bot;
  final _combo = ComboTracker();
  bool _starting = false;
  bool _answered = false;
  String? _error;
  final _scroll = ScrollController();

  int get _id => widget.session.id;

  @override
  void initState() {
    super.initState();
    unawaited(_startIfNew());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
  });

  Future<void> _say(String role, String text) =>
      ref.read(chatRepositoryProvider).addMessage(_id, role: role, content: text);

  /// Phiên chưa có tin nhắn nào = phiên mới: dựng bộ câu và bắt đầu hỏi. Phiên đã có lịch sử chỉ để xem.
  Future<void> _startIfNew() async {
    final repo = ref.read(chatRepositoryProvider);
    if ((await repo.messages(_id)).isNotEmpty) return;
    setState(() => _starting = true);
    try {
      final questions = await ref.read(offlineDrillLoaderProvider).load();
      final bot = OfflineDrillBot(questions);
      await _say(
        ChatRole.assistant,
        questions.isEmpty
            ? bot.summary()
            : 'Chào bạn! Mình sẽ đố bạn ${questions.length} câu từ Sổ lỗi sai, luyện nhanh ngữ pháp và các từ hay quên. '
                  'Trả lời bằng cách chọn đáp án nhé.',
      );
      if (!mounted) return;
      setState(() => _bot = bot);
      if (questions.isNotEmpty) await _ask(bot);
    } on Object catch (e) {
      if (mounted) setState(() => _error = 'Không dựng được bộ câu hỏi: $e');
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _ask(OfflineDrillBot bot) async {
    final q = bot.current;
    if (q == null) return;
    await _say(ChatRole.assistant, 'Câu ${bot.index + 1}/${bot.total} · ${_sourceLabel(q.source)}\n${q.promptText}');
  }

  Future<void> _onAnswered(bool correct) async {
    final bot = _bot;
    final q = bot?.current;
    if (bot == null || q == null) return;
    final reply = bot.answer(correct: correct);
    setState(() => _answered = true);
    // Sổ lỗi sai: chỉ qua đúng hàm của luồng "làm lại" (đúng → resolved, sai → tăng wrong_count).
    final row = q.mistakeRow;
    if (row != null) {
      final repo = ref.read(mistakeRepositoryProvider);
      unawaited(
        correct
            ? repo.markResolved(q.uid)
            : repo.recordWrong(questionUid: q.uid, source: row.source, itemUids: MistakeRepository.itemUidsOf(row)),
      );
    }
    final fb = ref.read(feedbackServiceProvider);
    if (_combo.record(positive: correct) case final n?) {
      fb.comboMilestone(n);
    } else if (correct) {
      fb.correct();
    } else {
      fb.wrong();
    }
    await _say(ChatRole.user, correct ? 'Mình trả lời đúng ✓' : 'Mình trả lời sai ✗');
    await _say(ChatRole.assistant, correct ? reply.text : '${reply.text}\n${q.explanation}');
  }

  Future<void> _next() async {
    final bot = _bot;
    if (bot == null) return;
    final more = bot.next();
    setState(() => _answered = false);
    if (more) {
      await _ask(bot);
    } else {
      ref.read(feedbackServiceProvider).sessionDone();
      await _say(ChatRole.assistant, bot.summary());
      if (mounted) setState(() {});
    }
  }

  Widget _questionWidget(BotQuestion q) {
    final d = q.drill;
    if (d != null) return DrillExercise(key: ValueKey('bot_${q.uid}'), drillRef: d, onAnswered: _onAnswered);
    return switch (q.question) {
      final McqQuestion m => McqExercise(key: ValueKey('bot_${q.uid}'), question: m, onAnswered: _onAnswered),
      final StarOrderQuestion s => StarOrderExercise(
        key: ValueKey('bot_${q.uid}'),
        question: s,
        onAnswered: _onAnswered,
      ),
      _ => const Text('Kiểu câu hỏi này chưa được hỗ trợ.'),
    };
  }

  @override
  Widget build(BuildContext context) {
    final msgs = ref.watch(chatMessagesProvider(_id)).asData?.value ?? const <ChatMessageRow>[];
    final hasKey = ref.watch(hasApiKeyProvider);
    final networkFailed = ref.watch(chatNetworkFailedProvider);
    final bot = _bot;
    final live = bot != null;
    final q = bot?.current ?? bot?.answered;
    final finished = bot != null && bot.finished;
    final readOnly = !live && !_starting && msgs.isNotEmpty;
    _toBottom();

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.session.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (live && !finished)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: ComboBadge(combo: _combo.current),
            ),
        ],
      ),
      body: SingleChildScrollView(
        key: const ValueKey('drill_messages'),
        controller: _scroll,
        padding: const EdgeInsets.symmetric(vertical: 8),
        // Column (không phải ListView): widget câu hỏi có khoá nên giữ được trạng thái khi bong bóng mới chen vào phía trên.
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final m in msgs) ChatBubble(id: m.id, role: m.role, text: m.content, status: m.status),
            if (_starting)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  _error!,
                  key: const ValueKey('drill_error'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (live && q != null && !finished)
              Card(
                key: ValueKey('bot_card_${q.uid}'),
                margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                child: Padding(padding: const EdgeInsets.all(12), child: _questionWidget(q)),
              ),
            if (live && _answered && !finished)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Wrap(
                  spacing: 8,
                  children: [
                    FilledButton(
                      key: const ValueKey('drill_next'),
                      onPressed: _next,
                      child: Text(bot.index + 1 >= bot.total ? 'Xem tổng kết' : 'Câu tiếp'),
                    ),
                    // Sai + có key + không mất mạng gần đây: gợi ý hỏi Sensei đúng câu này.
                    if (q != null && !bot.answeredCorrectly && hasKey && !networkFailed)
                      OutlinedButton.icon(
                        key: const ValueKey('drill_ask_sensei'),
                        onPressed: () =>
                            openSenseiChat(context, ref, ChatContextRef.question(q.uid), what: 'câu vừa sai'),
                        icon: const Icon(Icons.support_agent),
                        label: const Text('Hỏi Sensei câu này'),
                      ),
                  ],
                ),
              ),
            if (finished || readOnly)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Wrap(
                  spacing: 8,
                  children: [
                    FilledButton.icon(
                      key: const ValueKey('drill_again'),
                      onPressed: () => openDrillChat(context, ref, replace: true),
                      icon: const Icon(Icons.replay),
                      label: const Text('Đố bộ mới'),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
