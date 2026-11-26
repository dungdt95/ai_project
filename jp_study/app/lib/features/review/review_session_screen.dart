import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/study_providers.dart';
import '../../core/interval_format.dart';
import '../../data/srs/review_service.dart';
import '../../data/srs/srs_scheduler.dart';
import 'review_card_face.dart';
import 'review_session.dart';

/// Phiên ôn tập: hằng ngày (hạn + thẻ mới) hoặc Cram Mode theo bài/gói.
class ReviewSessionScreen extends ConsumerStatefulWidget {
  const ReviewSessionScreen({
    super.key,
    this.filter = ReviewTypeFilter.all,
    this.cram = false,
    this.packId,
    this.lessonUid,
  });

  final ReviewTypeFilter filter;
  final bool cram;
  final String? packId, lessonUid;

  @override
  ConsumerState<ReviewSessionScreen> createState() => _ReviewSessionScreenState();
}

class _ReviewSessionScreenState extends ConsumerState<ReviewSessionScreen> {
  ReviewSession? _session;
  Object? _error;
  bool _revealed = false;
  bool _busy = false;
  final _watch = Stopwatch();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final svc = ref.read(reviewServiceProvider);
      final entries = widget.cram
          ? await svc.cramQueue(packId: widget.packId, lessonUid: widget.lessonUid, filter: widget.filter)
          : (await svc.buildQueue(filter: widget.filter)).all;
      if (!mounted) return;
      setState(() {
        _session = ReviewSession(
          service: svc,
          entries: entries,
          clock: ref.read(appEnvProvider).clock,
          cram: widget.cram,
        );
        _watch.start();
      });
    } on Object catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _rate(int rating) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _session!.rate(rating, durationMs: _watch.elapsedMilliseconds);
    } finally {
      _watch
        ..reset()
        ..start();
      if (mounted) {
        setState(() {
          _busy = false;
          _revealed = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _session;
    return Scaffold(
      appBar: AppBar(title: Text(widget.cram ? 'Ôn tự do (Cram)' : 'Ôn tập')),
      body: _error != null
          ? Center(child: Text('Không mở được phiên ôn: $_error'))
          : s == null
          ? const Center(child: CircularProgressIndicator())
          : s.total == 0
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  widget.cram
                      ? 'Chưa có thẻ nào trong phạm vi này. Hãy thêm thẻ từ flashcard trước.'
                      : 'Hôm nay không còn thẻ nào cần ôn.',
                  key: const ValueKey('review_empty'),
                ),
              ),
            )
          : s.finished
          ? _Summary(reviewed: s.reviewed, cram: widget.cram)
          : _body(s),
    );
  }

  Widget _body(ReviewSession s) {
    final e = s.current!;
    final intervals = widget.cram || !_revealed ? null : s.intervals(e);
    return Column(
      children: [
        LinearProgressIndicator(value: s.total == 0 ? 0 : (s.total - s.remaining).clamp(0, s.total) / s.total),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text('Còn ${s.remaining} thẻ', key: const ValueKey('review_remaining')),
        ),
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ReviewCardFace(key: ValueKey(e.uid), entry: e, revealed: _revealed),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: !_revealed
              ? SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    key: const ValueKey('show_answer'),
                    onPressed: () => setState(() => _revealed = true),
                    child: const Text('Hiện đáp án'),
                  ),
                )
              : widget.cram
              ? Row(
                  spacing: 12,
                  children: [
                    _rateButton('Chưa nhớ', SrsRating.again, null),
                    _rateButton('Đã nhớ', SrsRating.good, null),
                  ],
                )
              : Row(
                  spacing: 8,
                  children: [
                    _rateButton('Quên', SrsRating.again, intervals![SrsRating.again]),
                    _rateButton('Khó', SrsRating.hard, intervals[SrsRating.hard]),
                    _rateButton('Tốt', SrsRating.good, intervals[SrsRating.good]),
                    _rateButton('Dễ', SrsRating.easy, intervals[SrsRating.easy]),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _rateButton(String label, int rating, Duration? interval) => Expanded(
    child: FilledButton.tonal(
      key: ValueKey('rate_$rating'),
      onPressed: _busy ? null : () => _rate(rating),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label),
          if (interval != null) Text(formatInterval(interval), style: Theme.of(context).textTheme.labelSmall),
        ],
      ),
    ),
  );
}

class _Summary extends StatelessWidget {
  const _Summary({required this.reviewed, required this.cram});

  final int reviewed;
  final bool cram;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.emoji_events_outlined, size: 56),
        const SizedBox(height: 12),
        Text(
          cram ? 'Xong! Đã xem lại $reviewed lượt.' : 'Xong! Đã ôn $reviewed lượt thẻ.',
          key: const ValueKey('review_summary'),
          style: Theme.of(context).textTheme.titleLarge,
        ),
      ],
    ),
  );
}
