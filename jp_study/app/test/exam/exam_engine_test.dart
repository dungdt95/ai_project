import 'package:flutter_test/flutter_test.dart';
import 'package:jpstudy/data/exam/exam_data.dart';
import 'package:jpstudy/data/exam/exam_draft.dart';
import 'package:jpstudy/data/exam/exam_engine.dart';

import '../support/pack_fixtures.dart';
import 'exam_test_support.dart';

void main() {
  final t0 = DateTime.utc(2026, 11, 26, 9);
  late FixedClock clock;
  late ExamData data;

  ExamEngine strict([ExamDraft? draft]) => ExamEngine(data: data, mode: ExamMode.strict, clock: clock, draft: draft);
  ExamEngine practice([ExamDraft? draft]) =>
      ExamEngine(data: data, mode: ExamMode.practice, clock: clock, draft: draft);

  setUp(() {
    clock = FixedClock(t0);
    data = sampleExamData();
  });

  group('Timer theo mốc thời gian lưu', () {
    test('còn lại = duration - (now - started), không phụ thuộc tick', () {
      final e = strict();
      expect(e.remaining, const Duration(minutes: 20));
      clock.value = t0.add(const Duration(minutes: 5));
      expect(e.remaining, const Duration(minutes: 15)); // không gọi sync/tick vẫn đúng
      expect(e.currentSection.id, 's1');
    });

    test('ra nền 5 phút rồi mở lại: khôi phục đúng câu, Flag, đáp án, thời gian còn lại trừ 5 phút', () {
      final e = strict();
      e.answerChoice('q1', 2);
      e.next();
      e.toggleFlag('q2');
      final saved = e.draft;
      clock.value = t0.add(const Duration(minutes: 7));
      final r = strict(saved);
      expect(r.currentSection.id, 's1');
      expect(r.currentQuestion!.uid, 'q2');
      expect(r.isFlagged('q2'), isTrue);
      expect(r.answerOf('q1'), 2);
      expect(r.remaining, const Duration(minutes: 13));
    });

    test('hết giờ phần 1 -> tự khoá, sang phần 2 tính từ mốc hết giờ', () {
      final e = strict();
      clock.value = t0.add(const Duration(minutes: 20, seconds: 30));
      expect(e.sync(), isTrue);
      expect(e.currentSection.id, 's2');
      expect(e.remaining, const Duration(minutes: 39, seconds: 30));
      expect(e.currentQuestion!.uid, 'q4');
      expect(e.statusOf(data.sections[0]), SectionStatus.done);
      expect(e.statusOf(data.sections[2]), SectionStatus.pending);
    });

    test('tắt app vượt hạn phần 1: mở lại bị khoá y như chạy liên tục, câu phần 1 không trả lời được nữa', () {
      final e = strict();
      e.answerChoice('q1', 0);
      final saved = e.draft;
      clock.value = t0.add(const Duration(minutes: 25));
      final r = strict(saved);
      expect(r.currentSection.id, 's2');
      expect(r.remaining, const Duration(minutes: 35));
      expect(r.answerChoice('q2', 1), isFalse);
      expect(r.answerOf('q1'), 0); // đáp án đã lưu vẫn được giữ để chấm
      expect(r.goToQuestion('q1'), isFalse); // không quay lại phần đã kết thúc
    });

    test('tắt app qua nhiều phần: cascade 2 phần liền', () {
      final saved = strict().draft;
      clock.value = t0.add(const Duration(minutes: 70)); // 20 + 40 = 60 -> đang ở phần 3, đã 10 phút
      final r = strict(saved);
      expect(r.currentSection.id, 's3');
      expect(r.remaining, const Duration(minutes: 20));
      expect(r.isFinished, isFalse);
    });

    test('hết giờ phần cuối -> tự kết thúc bài, mốc kết thúc = hạn phần cuối', () {
      final saved = strict().draft;
      clock.value = t0.add(const Duration(hours: 5));
      final r = strict(saved);
      expect(r.isFinished, isTrue);
      expect(r.elapsed, const Duration(minutes: 90));
      expect(r.remaining, isNull);
      expect(r.answerChoice('q8', 0), isFalse);
      expect(r.buildSubmission().durationSec, 90 * 60);
    });

    test('nộp phần sớm: phần sau bắt đầu ngay lúc nộp; không quay lại', () {
      final e = strict();
      clock.value = t0.add(const Duration(minutes: 8));
      expect(e.finishSection(), isTrue);
      expect(e.currentSection.id, 's2');
      expect(e.remaining, const Duration(minutes: 40));
      expect(e.goToQuestion('q1'), isFalse);
      expect(e.selectSection('s1'), isFalse);
      e.finishSection();
      e.finishSection(); // phần cuối -> kết thúc
      expect(e.isFinished, isTrue);
      expect(e.finishSection(), isFalse);
    });

    test('Thi thật: câu phần khác bị từ chối nhưng đáp án khác trong phần hiện tại vẫn đổi được', () {
      final e = strict();
      expect(e.answerChoice('q4', 1), isFalse);
      expect(e.toggleFlag('q4'), isFalse);
      expect(e.answerChoice('q1', 1), isTrue);
      expect(e.answerChoice('q1', 3), isTrue); // đổi đáp án tự do
      expect(e.answerOf('q1'), 3);
      expect(e.answerChoice('q1', 9), isFalse); // ngoài phạm vi
    });
  });

  group('Luyện tập', () {
    test('không giới hạn giờ, đồng hồ đếm lên, chuyển phần tự do', () {
      final e = practice();
      expect(e.remaining, isNull);
      clock.value = t0.add(const Duration(hours: 3));
      expect(e.sync(), isFalse);
      expect(e.isFinished, isFalse);
      expect(e.elapsed, const Duration(hours: 3));
      expect(e.selectSection('s3'), isTrue);
      expect(e.currentQuestion!.uid, 'q8');
      expect(e.selectSection('s1'), isTrue);
      expect(e.answerChoice('q8', 1), isTrue); // trả lời câu phần khác
      expect(e.goToQuestion('q5'), isTrue); // nhảy sang phần khác qua câu hỏi
      expect(e.currentSection.id, 's2');
    });

    test('finishExam kết thúc bài; buildSubmission chỉ gọi được sau đó', () {
      final e = practice();
      expect(e.buildSubmission, throwsStateError);
      clock.value = t0.add(const Duration(minutes: 12));
      expect(e.finishExam(), isTrue);
      expect(e.buildSubmission().durationSec, 12 * 60);
      expect(e.finishExam(), isFalse);
    });
  });

  group('Câu hỏi & chấm', () {
    test('star_order: đáp án lưu theo ô, đúng khi mảnh ở ô ★ đúng; xếp rỗng = xoá', () {
      final e = practice();
      e.selectSection('s2');
      expect(e.setStarSlots('q5', [0, 1, null, null]), isTrue);
      expect(e.isAnswered('q5'), isFalse); // chưa đủ 4 ô
      expect(e.setStarSlots('q5', [1, 0, 3, 2]), isTrue);
      expect(e.isAnswered('q5'), isTrue);
      expect(e.setStarSlots('q5', [1, 1, 3, 2]), isTrue); // đổi vẫn nhận (mảnh trùng bị UI chặn)
      expect(e.setStarSlots('q5', [1, 0, 3]), isFalse); // sai độ dài
      expect(e.setStarSlots('q5', [null, null, null, null]), isTrue);
      expect(e.answerOf('q5'), isNull);
    });

    test('câu bỏ trống = sai; star đúng khi ★ đúng dù thứ tự ô khác sai', () {
      final e = practice();
      e.selectSection('s2');
      e.answerChoice('q1', 0); // đúng
      e.answerChoice('q2', 3); // sai
      // q3 bỏ trống
      e.setStarSlots('q5', [0, 1, 3, 2]); // ô ★ = 3 -> đúng dù các ô khác chưa đúng
      e.finishExam();
      final r = e.buildSubmission().result;
      final lang = r.groups.firstWhere((g) => g.spec.id == 'lang_reading');
      expect(lang.earnedPoints, 2); // q1 + q5
      expect(lang.totalPoints, 7);
      expect(r.groups.firstWhere((g) => g.spec.id == 'listening').score, 0);
    });

    test('đáp án lạ trong nháp bị bỏ khi khôi phục', () {
      final d = ExamDraft.fromColumns(
        currentSectionId: 'nope',
        sectionStartedAtJson: '{"s1": ${t0.millisecondsSinceEpoch}}',
        answersJson: '{"q1": 99, "qx": 1, "q2": 1, "q5": [1,2]}',
        flagsJson: '["q3", "ghost"]',
      );
      final e = strict(d);
      expect(e.currentSection.id, 's1'); // section lạ -> về phần đầu
      expect(e.answerOf('q1'), isNull);
      expect(e.answerOf('q2'), 1);
      expect(e.answerOf('q5'), isNull);
      expect(e.flags, {'q3'});
    });
  });

  group('Nghe 1 lần (Thi thật)', () {
    test('phát được đúng 1 lần, trạng thái "đã phát" vào nháp và giữ sau khi mở lại', () {
      final e = strict();
      e.finishSection();
      e.finishSection(); // sang phần nghe
      expect(e.currentSection.id, 's3');
      expect(e.isSinglePlay('q8'), isTrue);
      expect(e.requestPlay('q8'), isTrue);
      expect(e.requestPlay('q8'), isFalse);
      final r = strict(e.draft);
      expect(r.hasPlayed('q8'), isTrue);
      expect(r.requestPlay('q8'), isFalse); // mở lại app vẫn không phát lại được
      expect(r.requestPlay('q9'), isTrue); // câu khác thì được
    });

    test('Luyện tập: phát lại thoải mái, không ghi "đã phát"', () {
      final e = practice();
      e.selectSection('s3');
      expect(e.isSinglePlay('q8'), isFalse);
      expect(e.requestPlay('q8'), isTrue);
      expect(e.requestPlay('q8'), isTrue);
      expect(e.hasPlayed('q8'), isFalse);
    });

    test('câu nghe phần đã khoá không phát được', () {
      final e = strict(); // đang ở s1
      expect(e.requestPlay('q8'), isFalse);
    });
  });

  group('Điều hướng', () {
    test('next/previous trong phần, không vượt biên', () {
      final e = strict();
      expect(e.previous(), isFalse);
      expect(e.next(), isTrue);
      expect(e.next(), isTrue);
      expect(e.next(), isFalse);
      expect(e.cursorIndex, 2);
      expect(e.goToQuestion('q1'), isTrue);
      expect(e.currentQuestion!.uid, 'q1');
    });

    test('đếm câu chưa trả lời theo phần/toàn bài', () {
      final e = practice();
      e.answerChoice('q1', 0);
      expect(e.unansweredCount('s1'), 2);
      expect(e.unansweredCount(), 9);
    });
  });

  group('ExamDraft', () {
    test('round-trip cột <-> draft', () {
      final e = strict();
      e.answerChoice('q1', 1);
      e.toggleFlag('q3');
      e.requestPlay('q8'); // bị từ chối (phần khác) nên không ghi
      final d = e.draft;
      final back = ExamDraft.fromColumns(
        currentSectionId: d.currentSectionId,
        sectionStartedAtJson: d.sectionStartedAtJson,
        answersJson: d.answersJson,
        flagsJson: d.flagsJson,
      );
      expect(back.answers, {'q1': 1});
      expect(back.flags, {'q3'});
      expect(back.sectionStartedAt, {'s1': t0.millisecondsSinceEpoch});
      expect(back.endedAt, isNull);
    });

    test('đọc được flags_json dạng mảng cũ và JSON hỏng', () {
      final legacy = ExamDraft.fromColumns(
        currentSectionId: 's1',
        sectionStartedAtJson: '{}',
        answersJson: '{}',
        flagsJson: '["q1","q2"]',
      );
      expect(legacy.flags, {'q1', 'q2'});
      final broken = ExamDraft.fromColumns(
        currentSectionId: null,
        sectionStartedAtJson: '{not json',
        answersJson: '[[',
        flagsJson: '',
      );
      expect(broken.answers, isEmpty);
      expect(broken.flags, isEmpty);
      expect(strict(broken).currentSection.id, 's1'); // vẫn dựng được engine
    });
  });
}
