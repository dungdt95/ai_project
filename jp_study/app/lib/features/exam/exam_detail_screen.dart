import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/exam_providers.dart';
import '../../app/router.dart';
import '../../data/exam/exam_data.dart';
import '../../data/progress_db/progress_database.dart' show ExamAttemptRow;
import 'exam_format.dart';

/// Chi tiết một đề: tiếp tục/bỏ bài đang làm, chọn Thi thật / Luyện tập, lịch sử các lần thi.
class ExamDetailScreen extends ConsumerWidget {
  const ExamDetailScreen({super.key, required this.examUid});

  final String examUid;

  Future<bool> _confirm(BuildContext context, String title, String msg, String ok) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(msg),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Huỷ')),
            FilledButton(key: const ValueKey('confirm_ok'), onPressed: () => Navigator.pop(c, true), child: Text(ok)),
          ],
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(examDataProvider(examUid));
    final session = ref.watch(examInProgressProvider).asData?.value[examUid];
    final attempts = ref.watch(examAttemptsProvider(examUid)).asData?.value ?? const [];
    final repo = ref.read(examSessionRepositoryProvider);

    Future<void> start(ExamMode mode) async {
      if (session != null) {
        final ok = await _confirm(
          context,
          'Bỏ bài đang làm?',
          'Đề này đang có một bài làm dở. Bắt đầu bài mới sẽ bỏ bài cũ.',
          'Bắt đầu mới',
        );
        if (!ok || !context.mounted) return;
      }
      context.push(Routes.examRoom(examUid, mode));
    }

    return Scaffold(
      appBar: AppBar(title: Text(data.asData?.value?.exam.title ?? 'Đề thi')),
      body: data.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Không tải được đề: $e')),
        data: (d) {
          if (d == null) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('Không tìm thấy đề thi (gói chứa đề có thể đã bị tắt hoặc xoá).'),
              ),
            );
          }
          final maxScore = d.exam.scoreGroups.fold(0, (a, g) => a + g.max);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                '${d.exam.jlptLevel ?? '—'} · ${d.questions.length} câu · đỗ từ ${d.exam.passTotal}/$maxScore điểm',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              for (final s in d.sections)
                Text(
                  '• ${s.title}: ${s.durationMinutes} phút${s.strictSinglePlay ? ' (nghe 1 lần khi Thi thật)' : ''}',
                ),
              const SizedBox(height: 16),
              if (session != null)
                Card(
                  margin: EdgeInsets.zero,
                  color: Theme.of(context).colorScheme.tertiaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Bài đang làm dở (${ExamMode.parse(session.mode).label}, lưu lúc ${formatDateTime(session.updatedAt)})',
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            FilledButton(
                              key: const ValueKey('resume_button'),
                              onPressed: () =>
                                  context.push(Routes.examRoom(examUid, ExamMode.parse(session.mode), resume: true)),
                              child: const Text('Tiếp tục bài đang làm'),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton(
                              key: const ValueKey('abandon_button'),
                              onPressed: () async {
                                final ok = await _confirm(
                                  context,
                                  'Bỏ bài cũ?',
                                  'Bài đang làm sẽ bị bỏ và không được chấm.',
                                  'Bỏ bài',
                                );
                                if (ok) await repo.abandon(session.id);
                              },
                              child: const Text('Bỏ bài cũ'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const ValueKey('start_strict'),
                onPressed: () => start(ExamMode.strict),
                icon: const Icon(Icons.timer_outlined),
                label: const Text('Thi thật (có giờ, nghe 1 lần)'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const ValueKey('start_practice'),
                onPressed: () => start(ExamMode.practice),
                icon: const Icon(Icons.school_outlined),
                label: const Text('Luyện tập (không giới hạn giờ)'),
              ),
              const SizedBox(height: 24),
              Text('Lịch sử các lần thi', style: Theme.of(context).textTheme.titleMedium),
              if (attempts.isEmpty) const Padding(padding: EdgeInsets.only(top: 8), child: Text('Chưa thi lần nào.')),
              for (final a in attempts) _AttemptTile(attempt: a, maxScore: maxScore),
            ],
          );
        },
      ),
    );
  }
}

class _AttemptTile extends StatelessWidget {
  const _AttemptTile({required this.attempt, required this.maxScore});

  final ExamAttemptRow attempt;
  final int maxScore;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      key: ValueKey('attempt_${attempt.id}'),
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        attempt.isPassed ? Icons.check_circle : Icons.cancel,
        color: attempt.isPassed ? Colors.green : scheme.error,
      ),
      title: Text('${attempt.totalScore}/$maxScore · ${attempt.isPassed ? 'ĐỖ' : 'TRƯỢT'}'),
      subtitle: Text(
        '${formatDateTime(attempt.takenAt)} · ${ExamMode.parse(attempt.mode).label} · ${formatDurationVi(attempt.durationSec)}',
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.push(Routes.examResult(attempt.id)),
    );
  }
}
