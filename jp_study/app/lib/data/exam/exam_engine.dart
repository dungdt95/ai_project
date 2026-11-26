import 'package:jpack_core/jpack_core.dart';

import '../../core/clock.dart';
import 'exam_answers.dart';
import 'exam_data.dart';
import 'exam_draft.dart';
import 'exam_grader.dart';

/// Kết quả nộp bài: đủ để ghi `exam_attempts`.
class ExamSubmission {
  const ExamSubmission({required this.mode, required this.answers, required this.result, required this.durationSec});

  final ExamMode mode;
  final Map<String, Object?> answers;
  final ExamResult result;
  final int durationSec;
}

enum SectionStatus { done, current, pending }

/// Engine phòng thi — Dart thuần, chỉ nhận [Clock] (không đếm tick, DEV_RULES §3.5).
///
/// Thi thật: các phần chạy tuần tự; thời gian còn lại = `duration − (now − section_started_at)`.
/// Hết giờ -> phần bị khoá và phần sau bắt đầu TỪ MỐC HẾT GIỜ (không phải lúc app mở lại), nên
/// khôi phục sau khi tắt app cho kết quả y hệt chạy liên tục. Hết phần cuối -> [isFinished].
/// Luyện tập: không giới hạn giờ, chuyển phần tự do, nộp bằng [finishExam].
/// Mọi thao tác thay đổi trạng thái trả `true` để bên gọi lưu nháp ([draft]).
class ExamEngine {
  ExamEngine({required this.data, required this.mode, required this.clock, ExamDraft? draft}) {
    if (data.sections.isEmpty) throw ArgumentError('Đề không có phần thi nào.');
    final known = {for (final q in data.questions) q.uid};
    final now = clock.nowMs();
    if (draft == null) {
      _section = data.sections.first.id;
      _started[_section] = now;
    } else {
      _section = data.section(draft.currentSectionId ?? '')?.id ?? data.sections.first.id;
      _started.addAll({
        for (final e in draft.sectionStartedAt.entries)
          if (data.section(e.key) != null) e.key: e.value,
      });
      _started.putIfAbsent(_section, () => now);
      for (final e in draft.answers.entries) {
        final q = data.question(e.key);
        final v = q == null ? null : ExamAnswers.normalize(q, e.value);
        if (v != null) _answers[e.key] = v;
      }
      _flags.addAll(draft.flags.where(known.contains));
      _played.addAll(draft.played.where(known.contains));
      _endedAt = draft.endedAt;
      _cursor = draft.cursor != null && known.contains(draft.cursor) ? draft.cursor : null;
    }
    if (_cursor == null || data.question(_cursor!)?.sectionId != _section) _cursor = _firstOf(_section);
    sync();
  }

  final ExamData data;
  final ExamMode mode;
  final Clock clock;

  late String _section;
  final _started = <String, int>{};
  final _answers = <String, Object?>{};
  final _flags = <String>{};
  final _played = <String>{};
  String? _cursor;
  int? _endedAt;

  bool get isStrict => mode == ExamMode.strict;
  bool get isFinished => _endedAt != null;
  ExamSection get currentSection => data.section(_section)!;
  List<Question> get currentQuestions => data.questionsOf(_section);
  Question? get currentQuestion => _cursor == null ? null : data.question(_cursor!);
  int get cursorIndex => currentQuestions.indexWhere((q) => q.uid == _cursor);
  Map<String, Object?> get answers => Map.unmodifiable(_answers);
  Set<String> get flags => Set.unmodifiable(_flags);

  ExamDraft get draft => ExamDraft(
    currentSectionId: _section,
    sectionStartedAt: Map.of(_started),
    answers: Map.of(_answers),
    flags: Set.of(_flags),
    played: Set.of(_played),
    cursor: _cursor,
    endedAt: _endedAt,
  );

  // ------------------------------------------------------------------ thời gian
  int _deadlineMs(ExamSection s) => _started[s.id]! + data.durationOf(s).inMilliseconds;

  /// Thời gian còn lại của phần đang làm (Thi thật); `null` ở Luyện tập hoặc khi đã kết thúc.
  Duration? get remaining {
    if (!isStrict || isFinished) return null;
    final ms = _deadlineMs(currentSection) - clock.nowMs();
    return Duration(milliseconds: ms < 0 ? 0 : ms);
  }

  /// Thời gian đã làm tính từ lúc bắt đầu bài (đồng hồ đếm lên của Luyện tập).
  Duration get elapsed {
    final end = _endedAt ?? clock.nowMs();
    final start = _started.values.isEmpty ? end : _started.values.reduce((a, b) => a < b ? a : b);
    final ms = end - start;
    return Duration(milliseconds: ms < 0 ? 0 : ms);
  }

  /// Áp dụng hết giờ theo đồng hồ thực: khoá phần hết hạn, chuyển phần sau (tính từ mốc hết giờ),
  /// hết phần cuối thì kết thúc bài. Trả `true` nếu trạng thái đổi.
  bool sync() {
    if (!isStrict) return false;
    var changed = false;
    final now = clock.nowMs();
    while (!isFinished) {
      final deadline = _deadlineMs(currentSection);
      if (now < deadline) break;
      _advance(deadline);
      changed = true;
    }
    return changed;
  }

  void _advance(int at) {
    final i = data.sections.indexWhere((s) => s.id == _section);
    if (i + 1 >= data.sections.length) {
      _endedAt = at;
      return;
    }
    _section = data.sections[i + 1].id;
    _started[_section] = at;
    _cursor = _firstOf(_section);
  }

  String? _firstOf(String sectionId) {
    final qs = data.questionsOf(sectionId);
    return qs.isEmpty ? null : qs.first.uid;
  }

  SectionStatus statusOf(ExamSection s) {
    if (s.id == _section && !isFinished) return SectionStatus.current;
    if (!isStrict) return SectionStatus.pending;
    final cur = data.sections.indexWhere((x) => x.id == _section);
    final idx = data.sections.indexWhere((x) => x.id == s.id);
    return isFinished || idx < cur ? SectionStatus.done : SectionStatus.pending;
  }

  // ------------------------------------------------------------------ thao tác
  /// Thi thật: chỉ trả lời/Flag câu của phần đang làm và khi chưa kết thúc. Luyện tập: mọi câu.
  bool canInteract(String uid) {
    sync();
    final q = data.question(uid);
    if (q == null || isFinished) return false;
    return !isStrict || q.sectionId == _section;
  }

  bool answerChoice(String uid, int index) {
    final q = data.question(uid);
    if (q == null || q is StarOrderQuestion || !canInteract(uid)) return false;
    if (index < 0 || index >= ExamAnswers.optionCount(q)) return false;
    _answers[uid] = index;
    return true;
  }

  /// Ghi cách xếp các ô của star_order; xếp rỗng hoàn toàn = xoá đáp án.
  bool setStarSlots(String uid, List<int?> slots) {
    final q = data.question(uid);
    if (q is! StarOrderQuestion || !canInteract(uid)) return false;
    if (ExamAnswers.slots(q, slots) == null) return false;
    if (slots.every((e) => e == null)) {
      _answers.remove(uid);
    } else {
      _answers[uid] = List<int?>.of(slots);
    }
    return true;
  }

  bool toggleFlag(String uid) {
    if (!canInteract(uid)) return false;
    if (!_flags.remove(uid)) _flags.add(uid);
    return true;
  }

  bool isFlagged(String uid) => _flags.contains(uid);
  Object? answerOf(String uid) => _answers[uid];

  bool isAnswered(String uid) {
    final q = data.question(uid);
    return q != null && ExamAnswers.isAnswered(q, _answers[uid]);
  }

  int unansweredCount([String? sectionId]) {
    final qs = sectionId == null ? data.questions : data.questionsOf(sectionId);
    return qs.where((q) => !ExamAnswers.isAnswered(q, _answers[q.uid])).length;
  }

  // ------------------------------------------------------------------ nghe 1 lần
  /// Thi thật + phần `strict_single_play`: mỗi câu audio chỉ được phát 1 lần.
  bool isSinglePlay(String uid) {
    final sid = data.question(uid)?.sectionId;
    final s = sid == null ? null : data.section(sid);
    return isStrict && (s?.strictSinglePlay ?? false);
  }

  bool hasPlayed(String uid) => _played.contains(uid);

  /// Xin phép phát audio câu [uid]. Với phát-1-lần: chỉ cho khi chưa phát và ghi nhận "đã phát"
  /// NGAY (bên gọi lưu nháp trước khi phát, để mở lại app không phát lại được).
  bool requestPlay(String uid) {
    if (!canInteract(uid)) return false;
    if (!isSinglePlay(uid)) return true;
    return _played.add(uid);
  }

  // ------------------------------------------------------------------ điều hướng
  bool goToQuestion(String uid) {
    sync();
    final q = data.question(uid);
    if (q == null || isFinished || q.sectionId == null) return false;
    if (q.sectionId != _section && (isStrict || !selectSection(q.sectionId!))) return false;
    _cursor = uid;
    return true;
  }

  bool next() => _step(1);
  bool previous() => _step(-1);

  bool _step(int d) {
    sync();
    final i = cursorIndex, qs = currentQuestions;
    final j = i + d;
    if (isFinished || i < 0 || j < 0 || j >= qs.length) return false;
    _cursor = qs[j].uid;
    return true;
  }

  /// Luyện tập: chuyển sang phần khác (phần chưa mở được tính mốc bắt đầu từ lúc này).
  bool selectSection(String id) {
    if (isStrict || isFinished || data.section(id) == null) return false;
    _section = id;
    _started.putIfAbsent(id, clock.nowMs);
    _cursor = _firstOf(id);
    return true;
  }

  /// Thi thật: nộp phần hiện tại sớm; phần sau bắt đầu ngay bây giờ, hết phần cuối thì kết thúc bài.
  bool finishSection() {
    sync();
    if (!isStrict || isFinished) return false;
    _advance(clock.nowMs());
    return true;
  }

  /// Luyện tập: kết thúc bài để nộp.
  bool finishExam() {
    if (isFinished) return false;
    _endedAt = clock.nowMs();
    return true;
  }

  // ------------------------------------------------------------------ nộp
  /// Chấm bằng `jpack_core`; chỉ gọi được khi [isFinished].
  ExamSubmission buildSubmission() {
    if (!isFinished) throw StateError('Bài thi chưa kết thúc.');
    return ExamSubmission(
      mode: mode,
      answers: {
        for (final q in data.questions)
          if (ExamAnswers.chosen(q, _answers[q.uid]) != null) q.uid: _answers[q.uid],
      },
      result: ExamGrader.grade(data, _answers),
      durationSec: elapsed.inSeconds,
    );
  }
}
