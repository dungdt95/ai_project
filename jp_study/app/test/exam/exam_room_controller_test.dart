import 'package:flutter_test/flutter_test.dart';
import 'package:jpack_core/jpack_core.dart';
import 'package:jpstudy/core/clock.dart';
import 'package:jpstudy/data/content/content_repository.dart';
import 'package:jpstudy/data/exam/exam_data.dart';
import 'package:jpstudy/data/exam/exam_review_service.dart';
import 'package:jpstudy/data/exam/exam_session_repository.dart';
import 'package:jpstudy/data/mistakes/mistake_repository.dart';
import 'package:jpstudy/data/srs/srs_repository.dart';
import 'package:jpstudy/features/exam/exam_room_controller.dart';

import '../support/pack_fixtures.dart';
import 'exam_test_support.dart';

void main() {
  late TestEnv env;
  late ExamSessionRepository sessions;
  late ExamReviewService review;
  late MistakeRepository mistakes;
  late FakeWakelock wakelock;
  late FakeExamAudioPlayer player;
  late ExamData data;
  final controllers = <ExamRoomController>[];

  Future<ExamRoomController> open(ExamMode mode, {bool resume = false}) async {
    player = FakeExamAudioPlayer();
    final c = await ExamRoomController.open(
      data: data,
      mode: mode,
      resume: resume,
      clock: env.clock,
      sessions: sessions,
      review: review,
      wakelock: wakelock,
      resolveAudio: (dir, ref) => '/fake/$dir/$ref',
      player: player,
    );
    controllers.add(c);
    return c;
  }

  setUp(() {
    env = TestEnv.create();
    sessions = ExamSessionRepository(progress: env.progress, clock: env.clock);
    final content = ContentRepository(env.content);
    final srs = SrsRepository(progress: env.progress, clock: env.clock);
    mistakes = MistakeRepository(progress: env.progress, clock: env.clock, content: content, srs: srs);
    review = ExamReviewService(mistakes: mistakes, content: content, srs: srs);
    wakelock = FakeWakelock();
    data = sampleExamData();
  });

  tearDown(() async {
    for (final c in controllers) {
      c.dispose();
    }
    controllers.clear();
    await env.dispose();
  });

  test('wakelock bật khi vào phòng thi, tắt khi nộp bài', () async {
    final c = await open(ExamMode.practice);
    expect(wakelock.enabled, isTrue);
    await c.finishExam();
    expect(c.attemptId, isNotNull);
    expect(wakelock.enabled, isFalse);
  });

  test('wakelock tắt khi thoát (dispose) mà chưa nộp', () async {
    final c = await open(ExamMode.practice);
    expect(wakelock.enabled, isTrue);
    c.dispose();
    controllers.remove(c);
    expect(wakelock.enabled, isFalse);
  });

  test('mỗi lần trả lời/Flag/chuyển phần đều lưu nháp ngay vào exam_sessions', () async {
    final c = await open(ExamMode.practice);
    await c.answerChoice('q1', 2);
    var row = (await sessions.session(c.sessionId))!;
    expect(row.answersJson, '{"q1":2}');
    await c.toggleFlag('q2');
    row = (await sessions.session(c.sessionId))!;
    expect(row.flagsJson, contains('"q2"'));
    await c.selectSection('s2');
    row = (await sessions.session(c.sessionId))!;
    expect(row.currentSectionId, 's2');
    expect(row.status, ExamSessionStatus.inProgress);
  });

  test('mở lại sau khi ra nền 5 phút: đúng câu, Flag, đáp án, thời gian còn lại trừ 5 phút', () async {
    var c = await open(ExamMode.strict);
    await c.answerChoice('q1', 1);
    await c.next();
    await c.toggleFlag('q2');
    c.dispose();
    controllers.remove(c);
    env.clock.value = env.clock.value.add(const Duration(minutes: 5));
    c = await open(ExamMode.practice /* bị bỏ qua: lấy chế độ đã lưu */, resume: true);
    expect(c.engine.isStrict, isTrue);
    expect(c.engine.currentQuestion!.uid, 'q2');
    expect(c.engine.isFlagged('q2'), isTrue);
    expect(c.engine.answerOf('q1'), 1);
    expect(c.engine.remaining, const Duration(minutes: 15));
    expect((await sessions.inProgress('ex1'))!.id, c.sessionId); // vẫn là cùng một phiên
  });

  test('mở lại sau khi quá hạn mọi phần: tự nộp, chấm, ghi exam_attempts và sổ lỗi sai', () async {
    var c = await open(ExamMode.strict);
    await c.answerChoice('q1', 0); // đúng
    c.dispose();
    controllers.remove(c);
    env.clock.value = env.clock.value.add(const Duration(hours: 3));
    c = await open(ExamMode.strict, resume: true);
    expect(c.engine.isFinished, isTrue);
    final id = c.attemptId!;
    final attempt = (await sessions.attempt(id))!;
    expect(attempt.mode, 'strict');
    expect(attempt.durationSec, 90 * 60);
    expect(ExamSessionRepository.answersOf(attempt), {'q1': 0});
    expect(await sessions.inProgress('ex1'), isNull);
    expect(await mistakes.get('q2'), isNotNull); // câu bỏ trống tính là sai
    expect(await mistakes.get('q1'), isNull);
    expect(wakelock.enabled, isFalse);
  });

  test('tick: hết giờ phần thì tự chuyển phần, lưu nháp và dừng audio', () async {
    final c = await open(ExamMode.strict);
    env.clock.value = env.clock.value.add(const Duration(minutes: 21));
    await c.tick();
    expect(c.engine.currentSection.id, 's2');
    expect((await sessions.session(c.sessionId))!.currentSectionId, 's2');
    expect(player.stopCalls, greaterThan(0));
  });

  test('Thi thật nghe 1 lần: "đã phát" được lưu TRƯỚC khi phát; bấm lần 2 và mở lại app đều bị từ chối', () async {
    var c = await open(ExamMode.strict);
    await c.finishSection();
    await c.finishSection(); // sang phần nghe
    final q = data.question('q8')! as ListeningMcqQuestion;
    expect(await c.playListening(q), isNull);
    expect(player.loaded, ['/fake/p1/media/audio/q8.mp3']);
    expect(player.playCalls, 1);
    expect((await sessions.session(c.sessionId))!.flagsJson, contains('"played":["q8"]'));

    expect(await c.playListening(q), contains('1 lần'));
    expect(player.playCalls, 1);

    c.dispose();
    controllers.remove(c);
    c = await open(ExamMode.strict, resume: true);
    final q2 = data.question('q8')! as ListeningMcqQuestion;
    expect(await c.playListening(q2), contains('1 lần'));
    expect(player.playCalls, 0); // bản phát mới không phát gì
    expect(await c.playListening(data.question('q9')! as ListeningMcqQuestion), isNull); // câu khác thì được
  });

  test('file audio thiếu: báo lỗi và KHÔNG tiêu mất lượt nghe duy nhất', () async {
    final c = await ExamRoomController.open(
      data: data,
      mode: ExamMode.strict,
      resume: false,
      clock: env.clock,
      sessions: sessions,
      review: review,
      wakelock: wakelock,
      resolveAudio: (_, _) => null,
      player: FakeExamAudioPlayer(),
    );
    controllers.add(c);
    await c.finishSection();
    await c.finishSection();
    final q = data.question('q8')! as ListeningMcqQuestion;
    expect(await c.playListening(q), contains('Không tìm thấy'));
    expect(c.engine.hasPlayed('q8'), isFalse);
  });

  test('Luyện tập: phát lại không giới hạn', () async {
    final c = await open(ExamMode.practice);
    await c.selectSection('s3');
    final q = data.question('q8')! as ListeningMcqQuestion;
    expect(await c.playListening(q), isNull);
    expect(await c.playListening(q), isNull);
    expect(player.playCalls, 2);
  });

  test('đổi câu thì dừng audio', () async {
    final c = await open(ExamMode.practice);
    await c.selectSection('s3');
    await c.playListening(data.question('q8')! as ListeningMcqQuestion);
    final before = player.stopCalls;
    await c.next();
    expect(player.stopCalls, greaterThan(before));
  });

  test('Thi thật: nộp phần cuối sớm = nộp bài, ghi attempt + phiên submitted trong cùng lần nộp', () async {
    final c = await open(ExamMode.strict);
    await c.finishSection();
    await c.finishSection();
    await c.finishSection();
    final a = (await sessions.attempt(c.attemptId!))!;
    expect(a.takenAt, env.clock.nowMs());
    expect((await sessions.session(c.sessionId))!.status, ExamSessionStatus.submitted);
  });
}
