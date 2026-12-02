import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:jpack_core/jpack_core.dart';

import '../../core/clock.dart';
import '../../core/wakelock_service.dart';
import '../../data/audio/exam_audio_player.dart';
import '../../data/exam/exam_data.dart';
import '../../data/exam/exam_engine.dart';
import '../../data/exam/exam_review_service.dart';
import '../../data/exam/exam_session_repository.dart';
import 'exam_audio_controller.dart';

/// Chuyển `audio_ref` của gói thành đường dẫn tuyệt đối tồn tại; `null` nếu không có/không an toàn.
typedef AudioResolver = String? Function(String mediaDir, String ref);

/// Cầu nối giữa [ExamEngine] (thuần) và UI/DB: mỗi thao tác đổi trạng thái đều lưu nháp
/// `exam_sessions` ngay; hết giờ/nộp bài tự động; giữ màn hình sáng suốt phòng thi.
class ExamRoomController extends ChangeNotifier {
  ExamRoomController._({
    required this.engine,
    required this.sessions,
    required this.sessionId,
    required this.review,
    required this.wakelock,
    required this.resolveAudio,
    required ExamAudioPlayer player,
    required this.clock,
  }) : audio = ExamAudioController(player);

  /// Mở phòng thi: tiếp tục phiên `in_progress` của đề ([resume]) hoặc tạo phiên mới
  /// (phiên cũ nếu có bị đặt `abandoned`). Khôi phục hết giờ theo đồng hồ thực ngay khi mở.
  static Future<ExamRoomController> open({
    required ExamData data,
    required ExamMode mode,
    required bool resume,
    required Clock clock,
    required ExamSessionRepository sessions,
    required ExamReviewService review,
    required WakelockService wakelock,
    required AudioResolver resolveAudio,
    required ExamAudioPlayer player,
  }) async {
    final saved = resume ? await sessions.inProgress(data.exam.uid) : null;
    final ExamEngine engine;
    final int id;
    if (saved != null) {
      engine = ExamEngine(
        data: data,
        mode: ExamMode.parse(saved.mode),
        clock: clock,
        draft: ExamSessionRepository.draftOf(saved),
      );
      id = saved.id;
    } else {
      engine = ExamEngine(data: data, mode: mode, clock: clock);
      id = await sessions.create(data.exam.uid, mode, engine.draft);
    }
    final c = ExamRoomController._(
      engine: engine,
      sessions: sessions,
      sessionId: id,
      review: review,
      wakelock: wakelock,
      resolveAudio: resolveAudio,
      player: player,
      clock: clock,
    );
    await c._start();
    return c;
  }

  final ExamEngine engine;
  final ExamSessionRepository sessions;
  final int sessionId;
  final ExamReviewService review;
  final WakelockService wakelock;
  final AudioResolver resolveAudio;
  final ExamAudioController audio;
  final Clock clock;

  Timer? _ticker;
  Future<void> _saves = Future.value();
  bool _submitting = false, _disposed = false;

  /// Id lần thi sau khi nộp xong; UI chuyển sang màn kết quả khi khác `null`.
  int? attemptId;
  String? error;

  ExamData get data => engine.data;
  bool get submitting => _submitting;

  Future<void> _start() async {
    unawaited(wakelock.enable());
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => unawaited(tick()));
    await _commit(notify: false); // lưu trạng thái sau khi khôi phục (có thể đã hết giờ khi app tắt)
  }

  /// Kiểm tra hết giờ theo đồng hồ thực (gọi mỗi giây và khi app quay lại từ nền).
  Future<void> tick() async {
    if (engine.isFinished || _submitting) return;
    if (engine.sync()) {
      await audio.reset();
      await _commit();
    }
  }

  Future<void> _commit({bool notify = true}) async {
    if (notify && !_disposed) notifyListeners();
    final saved = _persist();
    if (engine.isFinished) {
      await _submit();
    } else {
      await saved;
    }
  }

  Future<void> _persist() {
    final draft = engine.draft;
    // Chuỗi hoá để bản nháp mới nhất luôn là bản ghi cuối cùng.
    return _saves = _saves.then((_) => sessions.saveDraft(sessionId, draft)).catchError((Object e) {
      error = 'Không lưu được bản nháp: $e';
    });
  }

  Future<void> _submit() async {
    if (_submitting || attemptId != null) return;
    _submitting = true;
    if (!_disposed) notifyListeners();
    try {
      await _saves;
      final sub = engine.buildSubmission();
      final id = await sessions.submit(sessionId, data.exam.uid, sub);
      try {
        await review.recordMistakes(data, sub.answers);
      } on Object {
        // Sổ lỗi sai là phụ; không được làm mất kết quả đã lưu.
      }
      attemptId = id;
    } on Object catch (e) {
      error = 'Không nộp được bài: $e';
      _submitting = false;
    } finally {
      unawaited(wakelock.disable());
      await audio.reset();
      if (!_disposed) notifyListeners();
    }
  }

  // ------------------------------------------------------------------ thao tác
  Future<void> answerChoice(String uid, int index) async {
    if (engine.answerChoice(uid, index)) await _commit();
  }

  Future<void> setStarSlots(String uid, List<int?> slots) async {
    if (engine.setStarSlots(uid, slots)) await _commit();
  }

  Future<void> toggleFlag(String uid) async {
    if (engine.toggleFlag(uid)) await _commit();
  }

  Future<void> goTo(String uid) => _move(() => engine.goToQuestion(uid));
  Future<void> next() => _move(engine.next);
  Future<void> previous() => _move(engine.previous);
  Future<void> selectSection(String id) => _move(() => engine.selectSection(id));

  Future<void> _move(bool Function() op) async {
    if (op()) {
      await audio.reset(); // đổi câu = dừng audio (Thi thật: câu đã tính là đã phát)
      await _commit();
    }
  }

  /// Thi thật: nộp phần hiện tại sớm (nộp cả bài nếu là phần cuối).
  Future<void> finishSection() async {
    if (engine.finishSection()) {
      await audio.reset();
      await _commit();
    }
  }

  /// Luyện tập: nộp bài.
  Future<void> finishExam() async {
    if (engine.finishExam()) await _commit();
  }

  /// Bỏ bài đang làm (không chấm).
  Future<void> abandon() async {
    await _saves;
    await sessions.abandon(sessionId);
    unawaited(wakelock.disable());
  }

  // ------------------------------------------------------------------ nghe
  /// Phát audio câu nghe. Thi thật + phần nghe 1 lần: ghi "đã phát" vào nháp TRƯỚC khi phát.
  /// Trả `null` nếu OK, ngược lại là thông báo lỗi tiếng Việt.
  Future<String?> playListening(ListeningMcqQuestion q) async {
    final path = resolveAudio(data.mediaDir, q.audioRef);
    if (path == null) return 'Không tìm thấy file âm thanh. Hãy cài lại gói nội dung.';
    if (engine.isSinglePlay(q.uid) && engine.hasPlayed(q.uid)) return 'Câu này chỉ được nghe 1 lần.';
    if (!engine.requestPlay(q.uid)) return 'Không thể phát lúc này.';
    if (engine.isSinglePlay(q.uid)) await _persist();
    return audio.play(path);
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    unawaited(wakelock.disable());
    audio.dispose();
    super.dispose();
  }
}
