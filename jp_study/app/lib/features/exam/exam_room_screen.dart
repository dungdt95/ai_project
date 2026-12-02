import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/exam_providers.dart';
import '../../app/m11_providers.dart';
import '../../app/providers.dart';
import '../../app/router.dart';
import '../../data/commute/commute_player.dart';
import '../../data/exam/exam_data.dart';
import 'exam_format.dart';
import 'exam_question_pane.dart';
import 'exam_room_controller.dart';
import 'widgets/question_grid.dart';

/// Phòng thi: đồng hồ theo đồng hồ thực, điều hướng câu, Flag, lưu nháp mỗi thao tác, tự nộp khi hết giờ.
class ExamRoomScreen extends ConsumerStatefulWidget {
  const ExamRoomScreen({super.key, required this.examUid, required this.mode, this.resume = false});

  final String examUid;
  final ExamMode mode;

  /// `true` = tiếp tục phiên `in_progress` (dùng chế độ đã lưu); `false` = làm bài mới.
  final bool resume;

  @override
  ConsumerState<ExamRoomScreen> createState() => _ExamRoomScreenState();
}

class _ExamRoomScreenState extends ConsumerState<ExamRoomScreen> with WidgetsBindingObserver {
  ExamRoomController? _room;
  String? _error;
  bool _navigated = false;
  final _revealed = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Phòng thi cần loa riêng cho phần nghe: dừng Nghe rảnh tay nếu đang chạy.
    unawaited(ref.read(commutePlayerProvider).stopIfActive());
    unawaited(_open());
  }

  Future<void> _open() async {
    try {
      final data = await ref.read(examDataProvider(widget.examUid).future);
      if (!mounted) return;
      if (data == null) {
        setState(() => _error = 'Không tìm thấy đề thi (gói chứa đề có thể đã bị tắt hoặc xoá).');
        return;
      }
      final packAudio = ref.read(packAudioPlayerProvider);
      final room = await ExamRoomController.open(
        data: data,
        mode: widget.mode,
        resume: widget.resume,
        clock: ref.read(appEnvProvider).clock,
        sessions: ref.read(examSessionRepositoryProvider),
        review: ref.read(examReviewServiceProvider),
        wakelock: ref.read(wakelockServiceProvider),
        player: ref.read(examAudioPlayerFactoryProvider)(),
        resolveAudio: (dir, ref) {
          final p = packAudio.resolve(dir, ref);
          return p != null && File(p).existsSync() ? p : null;
        },
      );
      if (!mounted) {
        room.dispose();
        return;
      }
      room.addListener(_onRoomChanged);
      setState(() => _room = room);
      _onRoomChanged();
    } on Object catch (e) {
      if (mounted) setState(() => _error = 'Không mở được phòng thi: $e');
    }
  }

  void _onRoomChanged() {
    final id = _room?.attemptId;
    if (id != null && !_navigated && mounted) {
      _navigated = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.pushReplacement(Routes.examResult(id));
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_room?.tick());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _room?.removeListener(_onRoomChanged);
    _room?.dispose();
    super.dispose();
  }

  Future<bool> _confirm(String title, String message, {String ok = 'Đồng ý'}) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Huỷ')),
            FilledButton(key: const ValueKey('confirm_ok'), onPressed: () => Navigator.pop(c, true), child: Text(ok)),
          ],
        ),
      ) ??
      false;

  Future<void> _exit() async {
    final strict = _room?.engine.isStrict ?? false;
    final ok = await _confirm(
      'Thoát phòng thi?',
      strict
          ? 'Bài được lưu nháp và có thể tiếp tục, nhưng đồng hồ vẫn chạy theo giờ thực.'
          : 'Bài được lưu nháp, bạn có thể tiếp tục sau.',
      ok: 'Thoát',
    );
    if (ok && mounted) context.pop();
  }

  Future<void> _submitSection(ExamRoomController room) async {
    final e = room.engine;
    final last = e.currentSection.id == e.data.sections.last.id;
    final left = e.unansweredCount(e.currentSection.id);
    final ok = await _confirm(
      last ? 'Nộp bài?' : 'Nộp phần này sớm?',
      '${left > 0 ? 'Còn $left câu chưa trả lời. ' : ''}'
      '${last ? 'Bài sẽ được chấm ngay.' : 'Bạn sẽ không quay lại phần này được.'}',
      ok: last ? 'Nộp bài' : 'Nộp phần',
    );
    if (ok) await room.finishSection();
  }

  Future<void> _submitExam(ExamRoomController room) async {
    final left = room.engine.unansweredCount();
    final ok = await _confirm(
      'Nộp bài?',
      left > 0 ? 'Còn $left câu chưa trả lời (tính là sai). Bài sẽ được chấm ngay.' : 'Bài sẽ được chấm ngay.',
      ok: 'Nộp bài',
    );
    if (ok) await room.finishExam();
  }

  void _openGrid(ExamRoomController room) {
    showModalBottomSheet<void>(
      context: context,
      builder: (c) => ListenableBuilder(
        listenable: room,
        builder: (_, _) => Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(room.engine.currentSection.title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              Text('Tô đặc = đã trả lời · cờ cam = đánh dấu xem lại', style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 12),
              QuestionGrid(
                engine: room.engine,
                onTap: (uid) {
                  Navigator.pop(c);
                  room.goTo(uid);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final room = _room;
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Phòng thi')),
        body: Center(
          child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!)),
        ),
      );
    }
    if (room == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Phòng thi')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    return ListenableBuilder(
      listenable: room,
      builder: (context, _) {
        if (room.engine.isFinished || room.submitting) {
          return Scaffold(
            appBar: AppBar(title: const Text('Phòng thi')),
            body: Center(
              child: room.error != null
                  ? Padding(padding: const EdgeInsets.all(24), child: Text(room.error!))
                  : const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [CircularProgressIndicator(), SizedBox(height: 12), Text('Đang chấm bài…')],
                    ),
            ),
          );
        }
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) unawaited(_exit());
          },
          child: _roomBody(context, room),
        );
      },
    );
  }

  Widget _roomBody(BuildContext context, ExamRoomController room) {
    final e = room.engine;
    final q = e.currentQuestion;
    final qs = e.currentQuestions;
    final strict = e.isStrict;
    final lastSection = e.currentSection.id == e.data.sections.last.id;
    final sectionNo = e.data.sections.indexWhere((s) => s.id == e.currentSection.id) + 1;
    final revealed = q != null && _revealed.contains(q.uid);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          strict ? 'Phần $sectionNo/${e.data.sections.length} · ${e.currentSection.title}' : e.currentSection.title,
          style: const TextStyle(fontSize: 16),
        ),
        actions: [
          _ExamClock(room: room),
          PopupMenuButton<String>(
            key: const ValueKey('room_menu'),
            onSelected: (v) {
              if (v == 'section') unawaited(_submitSection(room));
              if (v == 'exam') unawaited(_submitExam(room));
              if (v == 'exit') unawaited(_exit());
            },
            itemBuilder: (_) => [
              if (strict)
                PopupMenuItem(
                  value: 'section',
                  child: Text(lastSection ? 'Nộp bài' : 'Nộp phần này sớm', key: const ValueKey('menu_submit_section')),
                )
              else
                const PopupMenuItem(
                  value: 'exam',
                  child: Text('Nộp bài', key: ValueKey('menu_submit_exam')),
                ),
              const PopupMenuItem(
                value: 'exit',
                child: Text('Thoát (lưu nháp)', key: ValueKey('menu_exit')),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          if (!strict)
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final s in e.data.sections)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        key: ValueKey('section_${s.id}'),
                        label: Text(s.title),
                        selected: s.id == e.currentSection.id,
                        onSelected: (_) => room.selectSection(s.id),
                      ),
                    ),
                ],
              ),
            ),
          if (q != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Row(
                children: [
                  Text('Câu ${e.cursorIndex + 1}/${qs.length}', style: Theme.of(context).textTheme.labelLarge),
                  if (e.isFlagged(q.uid)) ...[
                    const SizedBox(width: 8),
                    const Icon(Icons.flag, size: 18, color: Colors.orange, key: ValueKey('flag_on')),
                  ],
                ],
              ),
            ),
          Expanded(
            child: q == null
                ? const Center(child: Text('Phần này chưa có câu hỏi.'))
                : ExamQuestionPane(key: ValueKey('pane_${q.uid}'), room: room, question: q, revealed: revealed),
          ),
          const Divider(height: 1),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                children: [
                  IconButton.filledTonal(
                    key: const ValueKey('prev_button'),
                    onPressed: e.cursorIndex > 0 ? room.previous : null,
                    icon: const Icon(Icons.chevron_left),
                    tooltip: 'Câu trước',
                  ),
                  const Spacer(),
                  if (q != null)
                    IconButton(
                      key: const ValueKey('flag_button'),
                      onPressed: () => room.toggleFlag(q.uid),
                      icon: Icon(e.isFlagged(q.uid) ? Icons.flag : Icons.outlined_flag),
                      color: e.isFlagged(q.uid) ? Colors.orange : null,
                      tooltip: 'Đánh dấu câu phân vân',
                    ),
                  TextButton.icon(
                    key: const ValueKey('grid_button'),
                    onPressed: () => _openGrid(room),
                    icon: const Icon(Icons.grid_view),
                    label: Text('${qs.length - e.unansweredCount(e.currentSection.id)}/${qs.length}'),
                  ),
                  if (!strict && q != null)
                    TextButton(
                      key: const ValueKey('reveal_button'),
                      onPressed: () => setState(() {
                        if (!_revealed.remove(q.uid)) _revealed.add(q.uid);
                      }),
                      child: Text(revealed ? 'Ẩn' : 'Đáp án'),
                    ),
                  const Spacer(),
                  IconButton.filledTonal(
                    key: const ValueKey('next_button'),
                    onPressed: e.cursorIndex >= 0 && e.cursorIndex < qs.length - 1 ? room.next : null,
                    icon: const Icon(Icons.chevron_right),
                    tooltip: 'Câu sau',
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

/// Đồng hồ trên thanh tiêu đề: Thi thật đếm xuống (còn lại của phần), Luyện tập đếm lên.
class _ExamClock extends StatefulWidget {
  const _ExamClock({required this.room});

  final ExamRoomController room;

  @override
  State<_ExamClock> createState() => _ExamClockState();
}

class _ExamClockState extends State<_ExamClock> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.room.engine;
    final rem = e.remaining;
    final scheme = Theme.of(context).colorScheme;
    final low = rem != null && rem < const Duration(minutes: 5);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Chip(
        key: const ValueKey('exam_clock'),
        avatar: Icon(rem != null ? Icons.timer_outlined : Icons.arrow_upward, size: 18),
        label: Text(
          formatClock(rem ?? e.elapsed),
          key: const ValueKey('exam_clock_text'),
          style: TextStyle(fontFeatures: const [FontFeature.tabularFigures()], color: low ? scheme.error : null),
        ),
        visualDensity: VisualDensity.compact,
      ),
    );
  }
}
