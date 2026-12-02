import 'package:flutter_test/flutter_test.dart';
import 'package:jpstudy/data/exam/ab_loop.dart';
import 'package:jpstudy/features/exam/exam_audio_controller.dart';

import 'exam_test_support.dart';

void main() {
  group('AbLoop', () {
    test('đặt A, B, rồi xoá; tua về A khi qua B', () {
      final ab = AbLoop();
      expect(ab.isActive, isFalse);
      ab.tapMark(const Duration(seconds: 3));
      expect(ab.a, const Duration(seconds: 3));
      expect(ab.seekTarget(const Duration(seconds: 10)), isNull); // chưa có B
      ab.tapMark(const Duration(seconds: 8));
      expect(ab.isActive, isTrue);
      expect(ab.seekTarget(const Duration(seconds: 7)), isNull);
      expect(ab.seekTarget(const Duration(seconds: 8)), const Duration(seconds: 3));
      ab.tapMark(const Duration(seconds: 9)); // lần 3 xoá
      expect(ab.a, isNull);
      expect(ab.b, isNull);
    });

    test('B không sau A thì đặt lại A', () {
      final ab = AbLoop()
        ..tapMark(const Duration(seconds: 5))
        ..tapMark(const Duration(seconds: 2));
      expect(ab.a, const Duration(seconds: 2));
      expect(ab.b, isNull);
    });
  });

  group('ExamAudioController', () {
    late FakeExamAudioPlayer fake;
    late ExamAudioController c;

    setUp(() {
      fake = FakeExamAudioPlayer();
      c = ExamAudioController(fake);
    });
    tearDown(() => c.dispose());

    Future<void> pumpStreams() => Future<void>.delayed(Duration.zero);

    test('play nạp file một lần, phát; lần sau cùng file không nạp lại', () async {
      expect(await c.play('/a.mp3'), isNull);
      expect(await c.play('/a.mp3'), isNull);
      expect(fake.loaded, ['/a.mp3']);
      expect(fake.playCalls, 2);
      expect(await c.play('/b.mp3'), isNull);
      expect(fake.loaded, ['/a.mp3', '/b.mp3']);
    });

    test('tốc độ 0.75/1.0/1.25 được đặt vào trình phát và giữ cho file kế tiếp', () async {
      await c.setSpeed(0.75);
      await c.setSpeed(1.25);
      expect(fake.speeds, [0.75, 1.25]);
      await c.play('/a.mp3');
      expect(fake.speeds.last, 1.25);
      expect(ExamAudioController.speeds, [0.75, 1.0, 1.25]);
    });

    test('lặp A–B: vượt B thì tua về A', () async {
      await c.play('/a.mp3');
      fake.emitDuration(const Duration(seconds: 30));
      fake.emitPosition(const Duration(seconds: 4));
      await pumpStreams();
      c.markAb(); // A = 4s
      fake.emitPosition(const Duration(seconds: 9));
      await pumpStreams();
      c.markAb(); // B = 9s
      fake.emitPosition(const Duration(seconds: 9, milliseconds: 100));
      await pumpStreams();
      expect(fake.seeks.last, const Duration(seconds: 4));
    });

    test('seek bị kẹp trong [0, duration]', () async {
      fake.emitDuration(const Duration(seconds: 10));
      await pumpStreams();
      await c.seek(const Duration(seconds: 99));
      await c.seek(const Duration(seconds: -5));
      expect(fake.seeks, [const Duration(seconds: 10), Duration.zero]);
    });

    test('theo dõi playing/completed; reset dừng và xoá A–B', () async {
      await c.play('/a.mp3');
      await pumpStreams();
      expect(c.playing, isTrue);
      fake.emitCompleted();
      await pumpStreams();
      expect(c.playing, isFalse);
      expect(c.completed, isTrue);
      c.ab.tapMark(const Duration(seconds: 1));
      await c.reset();
      expect(c.ab.a, isNull);
      expect(fake.stopCalls, 1);
    });
  });
}
