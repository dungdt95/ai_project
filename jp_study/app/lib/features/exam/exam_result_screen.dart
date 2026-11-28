import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/exam_providers.dart';
import '../../app/router.dart';
import '../../data/exam/exam_data.dart';
import '../../data/exam/exam_grader.dart';
import '../../data/exam/exam_session_repository.dart';
import '../../data/progress_db/progress_database.dart' show ExamAttemptRow;
import '../achievements/achievement_notifier.dart';
import 'exam_format.dart';
import 'exam_review_tile.dart';
import 'personal_best_card.dart';

/// Kết quả một lần thi: điểm từng nhóm, ĐỖ/TRƯỢT, lý do trượt, xem lại từng câu, đẩy kiến thức sai sang ôn tập.
class ExamResultScreen extends ConsumerStatefulWidget {
  const ExamResultScreen({super.key, required this.attemptId});

  final int attemptId;

  @override
  ConsumerState<ExamResultScreen> createState() => _ExamResultScreenState();
}

class _ExamResultScreenState extends ConsumerState<ExamResultScreen> {
  bool _onlyWrong = false;
  bool _pushing = false;

  @override
  void initState() {
    super.initState();
    // Lượt thi vừa nộp có thể mở huy hiệu (đỗ Thi thật, Nghe ≥ 80%); idempotent nên xem lại kết quả cũng an toàn.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(checkAchievements(ref, context));
    });
  }

  Future<void> _push(ExamData data, Map<String, Object?> answers) async {
    setState(() => _pushing = true);
    try {
      final added = await ref.read(examReviewServiceProvider).pushWrongToReview(data, answers);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            added == 0
                ? 'Không có thẻ mới: kiến thức liên quan đã có trong ôn tập (hoặc câu sai không gắn mục học).'
                : 'Đã thêm $added thẻ vào ôn tập.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _pushing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final attempt = ref.watch(examAttemptProvider(widget.attemptId));
    return Scaffold(
      appBar: AppBar(title: const Text('Kết quả thi')),
      body: attempt.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Không tải được kết quả: $e')),
        data: (a) {
          if (a == null) return const Center(child: Text('Không tìm thấy lần thi này.'));
          final data = ref.watch(examDataProvider(a.examUid));
          return data.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Không tải được đề: $e')),
            data: (d) => d == null ? _withoutExam(context, a) : _full(context, a, d),
          );
        },
      ),
    );
  }

  /// Gói chứa đề đã tắt/xoá: chỉ còn tổng điểm đã lưu.
  Widget _withoutExam(BuildContext context, ExamAttemptRow a) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      Text(
        a.isPassed ? 'ĐỖ' : 'TRƯỢT',
        key: const ValueKey('result_status'),
        style: Theme.of(context).textTheme.headlineMedium,
      ),
      Text('Tổng điểm: ${a.totalScore}', key: const ValueKey('result_total')),
      const SizedBox(height: 12),
      const Text('Không xem lại được từng câu vì đề không còn trong thư viện (gói đã bị tắt hoặc xoá).'),
    ],
  );

  Widget _full(BuildContext context, ExamAttemptRow a, ExamData d) {
    final answers = ExamSessionRepository.answersOf(a);
    final result = ExamGrader.grade(d, answers);
    final scheme = Theme.of(context).colorScheme;
    final maxTotal = d.exam.scoreGroups.fold(0, (s, g) => s + g.max);
    final wrong = ExamGrader.wrongQuestions(d, answers).map((q) => q.uid).toSet();
    final shown = [
      for (final q in d.questions)
        if (!_onlyWrong || wrong.contains(q.uid)) q,
    ];
    final color = result.passed ? Colors.green : scheme.error;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          margin: EdgeInsets.zero,
          color: color.withValues(alpha: 0.12),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Text(
                  result.passed ? 'ĐỖ' : 'TRƯỢT',
                  key: const ValueKey('result_status'),
                  style: Theme.of(context).textTheme.headlineLarge?.copyWith(color: color, fontWeight: FontWeight.bold),
                ),
                Text(
                  '${result.total}/$maxTotal điểm',
                  key: const ValueKey('result_total'),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Text('Mức đỗ: ${d.exam.passTotal}', style: Theme.of(context).textTheme.bodySmall),
                Text(
                  '${ExamMode.parse(a.mode).label} · ${formatDurationVi(a.durationSec)} · ${formatDateTime(a.takenAt)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
        PersonalBestCard(attemptId: a.id),
        const SizedBox(height: 12),
        for (final g in result.groups)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${g.spec.title}: ${g.score}/${g.spec.max} (điểm liệt ${g.spec.cutoff})',
                  key: ValueKey('group_${g.spec.id}'),
                  style: TextStyle(fontWeight: FontWeight.w600, color: g.belowCutoff ? scheme.error : null),
                ),
                const SizedBox(height: 4),
                LinearProgressIndicator(
                  value: g.spec.max == 0 ? 0 : (g.score / g.spec.max).clamp(0.0, 1.0),
                  color: g.belowCutoff ? scheme.error : null,
                  minHeight: 8,
                ),
                Text('${g.earnedPoints}/${g.totalPoints} câu đúng', style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        if (result.failureReasons.isNotEmpty) ...[
          const SizedBox(height: 8),
          for (var i = 0; i < result.failureReasons.length; i++)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.warning_amber_rounded, color: scheme.error, size: 20),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    result.failureReasons[i],
                    key: ValueKey('failure_reason_$i'),
                    style: TextStyle(color: scheme.error),
                  ),
                ),
              ],
            ),
        ],
        const SizedBox(height: 8),
        Text(
          'Điểm mang tính xấp xỉ, JLPT thật dùng thang điểm quy đổi.',
          key: const ValueKey('approx_note'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          key: const ValueKey('push_review_button'),
          onPressed: _pushing || wrong.isEmpty ? null : () => _push(d, answers),
          icon: const Icon(Icons.replay_circle_filled_outlined),
          label: const Text('Đẩy kiến thức sai sang ôn tập'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const ValueKey('history_button'),
          onPressed: () => context.push(Routes.examDetail(d.exam.uid)),
          icon: const Icon(Icons.history),
          label: const Text('Lịch sử các lần thi'),
        ),
        const Divider(height: 32),
        Row(
          children: [
            Expanded(child: Text('Xem lại từng câu', style: Theme.of(context).textTheme.titleMedium)),
            const Text('Chỉ câu sai'),
            Switch(
              key: const ValueKey('only_wrong'),
              value: _onlyWrong,
              onChanged: (v) => setState(() => _onlyWrong = v),
            ),
          ],
        ),
        for (final q in shown)
          ExamReviewTile(data: d, question: q, raw: answers[q.uid], number: d.questions.indexOf(q) + 1),
      ],
    );
  }
}
