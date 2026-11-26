import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import '../../app/study_providers.dart';
import '../../data/mistakes/mistake_repository.dart';
import '../../data/quiz/quiz_generator.dart';
import '../exercises/exercise_screen.dart';

/// Chọn gói nguồn, số câu, kiểu câu rồi sinh Quick Quiz.
class QuizSetupScreen extends ConsumerStatefulWidget {
  const QuizSetupScreen({super.key, this.generator});

  /// Test truyền generator có seed; mặc định ngẫu nhiên.
  final QuizGenerator? generator;

  @override
  ConsumerState<QuizSetupScreen> createState() => _QuizSetupScreenState();
}

class _QuizSetupScreenState extends ConsumerState<QuizSetupScreen> {
  String? _packId;
  int _count = 10;
  QuizKind _kind = QuizKind.meaningToWord;
  String? _error;
  bool _busy = false;

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final items = await ref.read(contentRepositoryProvider).quizItems(packId: _packId);
      final build = (widget.generator ?? QuizGenerator()).build(items, _kind, _count);
      if (mounted) unawaited(context.push(Routes.quizPlay, extra: build));
    } on QuizNotEnoughItems catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final packs = [
      for (final p in ref.watch(installedPacksProvider).asData?.value ?? const [])
        if (p.isEnabled) p,
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Quick Quiz')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Gói nguồn', style: Theme.of(context).textTheme.titleSmall),
          DropdownButton<String?>(
            key: const ValueKey('quiz_pack'),
            isExpanded: true,
            value: packs.any((p) => p.packId == _packId) ? _packId : null,
            items: [
              const DropdownMenuItem(value: null, child: Text('Tất cả gói đang bật')),
              for (final p in packs) DropdownMenuItem(value: p.packId, child: Text(p.name)),
            ],
            onChanged: (v) => setState(() => _packId = v),
          ),
          const SizedBox(height: 16),
          Text('Số câu', style: Theme.of(context).textTheme.titleSmall),
          SegmentedButton<int>(
            key: const ValueKey('quiz_count'),
            segments: [
              for (final n in const [5, 10, 20]) ButtonSegment(value: n, label: Text('$n')),
            ],
            selected: {_count},
            onSelectionChanged: (v) => setState(() => _count = v.single),
          ),
          const SizedBox(height: 16),
          Text('Kiểu câu hỏi', style: Theme.of(context).textTheme.titleSmall),
          Wrap(
            spacing: 8,
            children: [
              for (final k in QuizKind.values)
                ChoiceChip(
                  key: ValueKey('quiz_kind_${k.id}'),
                  label: Text(k.label),
                  selected: _kind == k,
                  onSelected: (_) => setState(() => _kind = k),
                ),
            ],
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                _error!,
                key: const ValueKey('quiz_error'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const SizedBox(height: 24),
          FilledButton(
            key: const ValueKey('quiz_start'),
            onPressed: _busy ? null : _start,
            child: const Text('Bắt đầu'),
          ),
        ],
      ),
    );
  }
}

/// Làm các câu quiz đã sinh; câu sai tự vào Sổ lỗi sai (source = quiz).
class QuizPlayScreen extends ConsumerWidget {
  const QuizPlayScreen({super.key, required this.quiz});

  final QuizBuild? quiz;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = quiz;
    return Scaffold(
      appBar: AppBar(title: const Text('Quick Quiz')),
      body: b == null || b.questions.isEmpty
          ? const Center(child: Text('Không có câu hỏi. Hãy quay lại và bắt đầu quiz mới.'))
          : Column(
              children: [
                if (b.questions.length < b.requested)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      'Chỉ tạo được ${b.questions.length}/${b.requested} câu vì nguồn không đủ mục.',
                      key: const ValueKey('quiz_short_note'),
                    ),
                  ),
                Expanded(
                  child: ExerciseRunner(
                    questions: b.questions,
                    onResult: (q, correct) => unawaited(
                      ref
                          .read(mistakeRepositoryProvider)
                          .recordAnswer(
                            questionUid: q.uid,
                            source: MistakeSource.quiz,
                            correct: correct,
                            itemUids: q.linkedUids,
                          ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
