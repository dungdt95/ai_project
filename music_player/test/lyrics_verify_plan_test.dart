import 'package:flutter_test/flutter_test.dart';
import 'package:music_player/features/lyrics/domain/lrc_parser.dart';
import 'package:music_player/features/lyrics/domain/lyrics_reference_check.dart';
import 'package:music_player/features/lyrics/domain/lyrics_verify_plan.dart';

List<LyricLine> _at(List<(int sec, String text)> items) => [
      for (final (s, t) in items) LyricLine(time: Duration(seconds: s), text: t),
    ];

MissingRefLine _missing(int after, int refIndex, String text) =>
    MissingRefLine(afterLineIndex: after, refIndex: refIndex, text: text);

ReferenceAddition _addition(int line, String before, String after, int n) =>
    ReferenceAddition(
      lineIndex: line,
      before: before,
      after: after,
      added: List.filled(n, 'x'),
      addedIndexes: const [0],
    );

ReferenceCheckResult _ref(
  List<LyricLine> lines, {
  List<MissingRefLine> missing = const [],
  List<ReferenceAddition> additions = const [],
}) =>
    ReferenceCheckResult(lines: lines, missing: missing, additions: additions);

void main() {
  group('buildVerifyPlan', () {
    final lines = _at([(10, 'Trời hôm nay mưa'), (20, 'Anh nhớ em nhiều'), (30, 'Em đi rồi')]);

    test('loại A: cửa sổ [mốc i - 1s, mốc i+1 + 1s]', () {
      final plan = buildVerifyPlan(
          lines, _ref(lines, missing: [_missing(0, 5, 'Gió thổi qua đây')]));
      expect(plan.windows, hasLength(1));
      expect(plan.windows.first.startMs, 9000);
      expect(plan.windows.first.endMs, 21000);
      expect(plan.windows.first.questions.single.kind, VerifyKind.missingLine);
      expect(plan.skipped, isEmpty);
    });

    test('loại A ở câu cuối: + 8s, giới hạn độ dài bài', () {
      final plan = buildVerifyPlan(
        lines,
        _ref(lines, missing: [_missing(2, 5, 'Gió')]),
        durationMs: 35000,
      );
      expect(plan.windows.single.startMs, 29000);
      expect(plan.windows.single.endMs, 35000);
      final open = buildVerifyPlan(lines, _ref(lines, missing: [_missing(2, 5, 'Gió')]));
      expect(open.windows.single.endMs, 38000);
    });

    test('loại B: cửa sổ [mốc - 1s, mốc kế + 0.5s]', () {
      final plan = buildVerifyPlan(
        lines,
        _ref(lines, additions: [_addition(1, 'Anh nhớ em', 'Anh nhớ em nhiều', 1)]),
      );
      expect(plan.windows.single.startMs, 19000);
      expect(plan.windows.single.endMs, 30500);
      final q = plan.windows.single.questions.single;
      expect(q.kind, VerifyKind.addedWords);
      expect(q.text, 'Anh nhớ em nhiều');
      expect(q.altText, 'Anh nhớ em');
    });

    test('cửa sổ dài hơn 30s bị cắt quanh phần giữa và ghi chú', () {
      final far = _at([(0, 'Câu một'), (100, 'Câu hai')]);
      final plan = buildVerifyPlan(far, _ref(far, missing: [_missing(0, 3, 'Câu giữa')]));
      final w = plan.windows.single;
      expect(w.endMs - w.startMs, 30000);
      expect(w.startMs, 35500);
      expect(w.endMs, 65500);
      expect(w.trimmed, isTrue);
    });

    test('gộp các cửa sổ chồng nhau thành một lượt', () {
      final plan = buildVerifyPlan(
        lines,
        _ref(lines, missing: [_missing(0, 3, 'Một'), _missing(0, 4, 'Hai')]),
      );
      expect(plan.windows, hasLength(1));
      expect(plan.windows.single.questions.map((q) => q.refIndex), [3, 4]);
    });

    test('A và B chồng nhau cũng gộp', () {
      final plan = buildVerifyPlan(
        lines,
        _ref(lines,
            missing: [_missing(0, 3, 'Một')],
            additions: [_addition(1, 'Anh nhớ em', 'Anh nhớ em nhiều', 1)]),
      );
      expect(plan.windows, hasLength(1));
      expect(plan.windows.single.questions, hasLength(2));
      expect(plan.windows.single.startMs, 9000);
      expect(plan.windows.single.endMs, 30500);
    });

    test('không gộp nếu cửa sổ gộp vượt 30s', () {
      // Hai cửa sổ 16s chồng nhau 1s -> gộp = 31s.
      final l = _at([(10, 'a'), (25, 'b'), (40, 'c')]);
      final plan = buildVerifyPlan(
        l,
        _ref(l, missing: [_missing(0, 3, 'Một'), _missing(1, 4, 'Hai')]),
      );
      expect(plan.windows, hasLength(2));
    });

    test('tối đa 6 lượt, ưu tiên loại A rồi B nhiều từ bổ sung', () {
      final l = _at([for (var i = 0; i < 10; i++) (i * 100, 'Câu số $i')]);
      final plan = buildVerifyPlan(
        l,
        _ref(
          l,
          missing: [for (var i = 0; i < 4; i++) _missing(i, 20 + i, 'Thiếu $i')],
          additions: [
            _addition(4, 'a', 'a b', 1),
            _addition(5, 'a', 'a b c', 3),
            _addition(6, 'a', 'a b c d', 2),
            _addition(7, 'a', 'a b', 1),
          ],
        ),
      );
      expect(plan.windows, hasLength(6));
      final all = plan.windows.expand((w) => w.questions).toList();
      expect(all.where((q) => q.kind == VerifyKind.missingLine), hasLength(4));
      final bLines = all
          .where((q) => q.kind == VerifyKind.addedWords)
          .map((q) => q.lineIndex)
          .toList()
        ..sort();
      expect(bLines, [5, 6]); // 3 từ và 2 từ bổ sung
      expect(plan.skipped.map((q) => q.lineIndex).toList()..sort(), [4, 7]);
      expect(plan.allQuestions, hasLength(8));
    });

    test('lời không có mốc thời gian -> không có kế hoạch', () {
      final noTime = [const LyricLine(text: 'Một'), const LyricLine(text: 'Hai')];
      final plan = buildVerifyPlan(
        noTime,
        _ref(noTime,
            missing: [_missing(0, 3, 'Giữa')],
            additions: [_addition(1, 'a', 'a b', 1)]),
      );
      expect(plan.isEmpty, isTrue);
    });

    test('không có chỗ nghi vấn -> kế hoạch rỗng', () {
      expect(buildVerifyPlan(lines, _ref(lines)).isEmpty, isTrue);
    });
  });

  group('parseVerifyStartMs', () {
    test('các dạng mốc', () {
      expect(parseVerifyStartMs('05.2'), 5200);
      expect(parseVerifyStartMs('5.2'), 5200);
      expect(parseVerifyStartMs('00:05.2'), 5200);
      expect(parseVerifyStartMs('1:05.5'), 65500);
      expect(parseVerifyStartMs('05,2'), 5200);
      expect(parseVerifyStartMs(7), 7000);
      expect(parseVerifyStartMs(7.25), 7250);
      expect(parseVerifyStartMs('12s'), 12000);
    });

    test('rác -> null', () {
      for (final v in [null, '', 'abc', '-3', -1, '1:2:3:4', true, '1:xx']) {
        expect(parseVerifyStartMs(v), isNull, reason: '$v');
      }
    });
  });

  group('parseVerifyAnswers', () {
    final lines = _at([(10, 'a b c'), (20, 'd e f')]);
    final plan = buildVerifyPlan(
      lines,
      _ref(lines,
          missing: [_missing(0, 3, 'Giữa')],
          additions: [_addition(1, 'd e', 'd e f', 1)]),
    );
    final qs = plan.windows.single.questions;

    test('đọc đủ trường, cộng mốc đầu clip', () {
      final a = parseVerifyAnswers(
        {
          'answers': [
            {'q': 0, 'sung': true, 'start': '05.2', 'text': 'Giữa'},
            {'q': '1', 'version': '2', 'text': 'd e'},
          ]
        },
        qs,
        clipStartMs: 9000,
      );
      expect(a, hasLength(2));
      expect(a[0].question, same(qs[0]));
      expect(a[0].sung, isTrue);
      expect(a[0].absStartMs, 14200);
      expect(a[1].version, 2);
    });

    test('bỏ mục rác, q ngoài phạm vi, trùng q', () {
      final a = parseVerifyAnswers(
        {
          'answers': [
            'rác',
            {'q': 9, 'sung': true},
            {'q': -1},
            {'q': 'x'},
            {'q': 0, 'sung': 'không'},
            {'q': 0, 'sung': true},
          ]
        },
        qs,
      );
      expect(a, hasLength(1));
      expect(a.single.sung, isFalse);
    });

    test('đầu vào không phải danh sách -> rỗng; nhận cả mảng trần', () {
      expect(parseVerifyAnswers('xyz', qs), isEmpty);
      expect(parseVerifyAnswers(null, qs), isEmpty);
      expect(parseVerifyAnswers({'answers': 5}, qs), isEmpty);
      expect(
        parseVerifyAnswers([
          {'q': 0, 'sung': false}
        ], qs),
        hasLength(1),
      );
    });
  });

  group('applyVerification loại A', () {
    final lines = _at([(10, 'Trời hôm nay mưa'), (20, 'Anh nhớ em nhiều'), (30, 'Em đi rồi')]);
    List<VerifyQuestion> qsFor(List<MissingRefLine> m) =>
        buildVerifyPlan(lines, _ref(lines, missing: m)).allQuestions;

    VerifyAnswer yes(VerifyQuestion q, int startMs, String text) =>
        VerifyAnswer(question: q, sung: true, absStartMs: startMs, text: text);

    test('sung=true: chèn đúng chỗ với mốc AI trả', () {
      final qs = qsFor([_missing(0, 5, 'Gió thổi qua đây')]);
      final o = applyVerification(lines, qs, [yes(qs.single, 14200, 'Gió thổi qua đây')]);
      expect(o.lines.map((l) => l.text), [
        'Trời hôm nay mưa',
        'Gió thổi qua đây',
        'Anh nhớ em nhiều',
        'Em đi rồi',
      ]);
      expect(o.lines[1].time, const Duration(milliseconds: 14200));
      expect(o.insertedIndexes, {1});
      expect(o.insertedCount, 1);
      expect(o.unresolved, isEmpty);
      expect(o.coveredRefIndexes, {5});
      expect(o.changedAnything, isTrue);
    });

    test('kẹp mốc: sớm hơn câu trước / muộn hơn câu sau (cách ≥ 0.3s)', () {
      final qs = qsFor([_missing(0, 5, 'Gió thổi qua đây')]);
      final early = applyVerification(lines, qs, [yes(qs.single, 9200, 'Gió thổi qua đây')]);
      expect(early.lines[1].time, const Duration(milliseconds: 10300));
      final late = applyVerification(lines, qs, [yes(qs.single, 21200, 'Gió thổi qua đây')]);
      expect(late.lines[1].time, const Duration(milliseconds: 19700));
    });

    test('hai câu chèn cùng khoảng: giữ thứ tự và cách nhau ≥ 0.3s', () {
      final qs = qsFor([_missing(0, 5, 'Gió thổi qua đây'), _missing(0, 6, 'Mây trôi về xa')]);
      final o = applyVerification(lines, qs, [
        yes(qs[0], 12000, 'Gió thổi qua đây'),
        yes(qs[1], 12100, 'Mây trôi về xa'),
      ]);
      expect(o.lines.map((l) => l.text).toList().sublist(1, 3),
          ['Gió thổi qua đây', 'Mây trôi về xa']);
      final t1 = o.lines[1].time!.inMilliseconds;
      final t2 = o.lines[2].time!.inMilliseconds;
      expect(t2 - t1, greaterThanOrEqualTo(300));
      expect(o.lines[3].time!.inMilliseconds - t2, greaterThanOrEqualTo(300));
      expect(o.insertedIndexes, {1, 2});
    });

    test('hai câu kề quá sát: không chèn, ghi chưa xác nhận', () {
      final tight = [
        const LyricLine(time: Duration(milliseconds: 10000), text: 'Trời hôm nay mưa'),
        const LyricLine(time: Duration(milliseconds: 10400), text: 'Em đi rồi'),
      ];
      final qs = buildVerifyPlan(tight, _ref(tight, missing: [_missing(0, 5, 'Gió thổi')]))
          .allQuestions;
      final o = applyVerification(tight, qs, [yes(qs.single, 10200, 'Gió thổi')]);
      expect(o.lines, hasLength(2));
      expect(o.insertedCount, 0);
      expect(o.unresolved, hasLength(1));
    });

    test('sung=false: không chèn, ghi đã xác nhận không hát', () {
      final qs = qsFor([_missing(0, 5, 'Gió thổi qua đây')]);
      final o = applyVerification(
          lines, qs, [VerifyAnswer(question: qs.single, sung: false)]);
      expect(o.lines, hasLength(3));
      expect(o.notSung, ['Gió thổi qua đây']);
      expect(o.unresolved, isEmpty);
      expect(o.coveredRefIndexes, {5});
      expect(o.changedAnything, isFalse);
    });

    test('câu trả lời thiếu/rác -> giữ nguyên, ghi chưa xác nhận', () {
      final qs = qsFor([_missing(0, 5, 'Gió thổi qua đây')]);
      final q = qs.single;
      final bad = <List<VerifyAnswer>>[
        [], // không trả lời
        [VerifyAnswer(question: q)], // sung null
        [VerifyAnswer(question: q, sung: true, absStartMs: 14000)], // thiếu text
        [VerifyAnswer(question: q, sung: true, text: 'Gió thổi qua đây')], // thiếu mốc
        [yes(q, 14000, '   ')],
        [yes(q, 90000, 'Gió thổi qua đây')], // mốc ngoài cửa sổ
        [yes(q, 14000, 'Zxcv qwer tyui plmn')], // chép lệch hẳn bản LRC (AI bịa)
        [yes(q, 14000, 'Anh nhớ em nhiều')], // trùng câu kề bên (và lệch LRC)
      ];
      for (final answers in bad) {
        final o = applyVerification(lines, qs, answers);
        expect(o.lines, hasLength(3));
        expect(o.insertedCount, 0);
        expect(o.unresolved, hasLength(1));
      }
    });

    test('đại từ AI nghe được giữ, chữ theo chính tả LRC', () {
      final qs = qsFor([_missing(0, 5, 'Em yêu anh mãi')]);
      final o = applyVerification(lines, qs, [yes(qs.single, 14000, 'Anh yêu em mãi')]);
      expect(o.lines[1].text, 'Anh yêu em mãi');
    });

    test('bỏ dấu ngoặc kép bao quanh câu AI chép', () {
      final qs = qsFor([_missing(0, 5, 'Gió thổi qua đây')]);
      final o = applyVerification(lines, qs, [yes(qs.single, 14000, '«Gió thổi qua đây»')]);
      expect(o.lines[1].text, 'Gió thổi qua đây');
    });

    test('chèn sau câu cuối: không có mốc trên', () {
      final qs = buildVerifyPlan(
              lines, _ref(lines, missing: [_missing(2, 5, 'Gió thổi qua đây')]))
          .allQuestions;
      final o = applyVerification(lines, qs, [yes(qs.single, 33000, 'Gió thổi qua đây')]);
      expect(o.lines.last.text, 'Gió thổi qua đây');
      expect(o.lines.last.time, const Duration(seconds: 33));
      expect(o.insertedIndexes, {3});
    });

    test('mốc nằm ngoài danh sách đầu vào không bị sửa (số dòng cũ giữ nguyên)', () {
      final qs = qsFor([_missing(0, 5, 'Gió thổi qua đây')]);
      final o = applyVerification(lines, qs, [yes(qs.single, 14000, 'Gió thổi qua đây')]);
      expect(lines, hasLength(3));
      expect(o.lines.where((l) => l.text == 'Em đi rồi').single.time,
          const Duration(seconds: 30));
    });
  });

  group('applyVerification loại B', () {
    final lines = _at([(10, 'Trời hôm nay mưa'), (20, 'Anh nhớ em nhiều lắm'), (30, 'Em đi rồi')]);
    final plan = buildVerifyPlan(
      lines,
      _ref(lines, additions: [_addition(1, 'Anh nhớ em nhiều', 'Anh nhớ em nhiều lắm', 1)]),
    );
    final qs = plan.allQuestions;
    final q = qs.single;

    test('phiên bản 1: giữ từ bổ sung', () {
      final o = applyVerification(lines, qs, [VerifyAnswer(question: q, version: 1)]);
      expect(o.lines[1].text, 'Anh nhớ em nhiều lắm');
      expect(o.keptWords, 1);
      expect(o.removedWords, 0);
      expect(o.changedAnything, isFalse);
    });

    test('phiên bản 2: bỏ từ bổ sung, mốc giữ nguyên', () {
      final o = applyVerification(lines, qs, [VerifyAnswer(question: q, version: 2)]);
      expect(o.lines[1].text, 'Anh nhớ em nhiều');
      expect(o.lines[1].time, const Duration(seconds: 20));
      expect(o.removedWords, 1);
      expect(o.keptWords, 0);
      expect(o.changedAnything, isTrue);
    });

    test('khác: dùng chữ AI nghe qua guard với câu hiện tại', () {
      final o = applyVerification(lines, qs, [
        VerifyAnswer(question: q, version: 0, text: 'Anh nhớ em nhiều quá'),
      ]);
      expect(o.lines[1].text, 'Anh nhớ em nhiều quá');
      expect(o.replacedLines, 1);
      expect(o.unresolved, isEmpty);
    });

    test('khác: giữ đại từ của bản hiện tại', () {
      final o = applyVerification(lines, qs, [
        VerifyAnswer(question: q, version: 0, text: 'Em nhớ anh nhiều quá'),
      ]);
      expect(o.lines[1].text.startsWith('Anh'), isTrue);
    });

    test('không có version: suy ra từ chữ AI chép', () {
      expect(
        applyVerification(lines, qs, [VerifyAnswer(question: q, text: 'anh nhớ em nhiều lắm')])
            .keptWords,
        1,
      );
      expect(
        applyVerification(lines, qs, [VerifyAnswer(question: q, text: 'Anh nhớ em nhiều.')])
            .removedWords,
        1,
      );
    });

    test('trả lời rác / lệch hẳn / thiếu -> giữ nguyên, chưa xác nhận', () {
      final bad = <List<VerifyAnswer>>[
        [],
        [VerifyAnswer(question: q)],
        [VerifyAnswer(question: q, version: 7, text: '')],
        [VerifyAnswer(question: q, version: 0, text: 'Zxcv qwer tyui plmn')],
      ];
      for (final answers in bad) {
        final o = applyVerification(lines, qs, answers);
        expect(o.lines.map((l) => l.text), lines.map((l) => l.text));
        expect(o.unresolved, hasLength(1), reason: '$answers');
        expect(o.changedAnything, isFalse);
      }
    });
  });

  test('kết hợp A + B: chỉ câu hỏi có trả lời mới đổi, câu kia chưa xác nhận', () {
    final lines = _at([(10, 'Trời hôm nay mưa'), (20, 'Anh nhớ em nhiều lắm'), (300, 'Em đi rồi')]);
    final plan = buildVerifyPlan(
      lines,
      _ref(lines,
          missing: [_missing(0, 5, 'Gió thổi qua đây')],
          additions: [_addition(1, 'Anh nhớ em nhiều', 'Anh nhớ em nhiều lắm', 1)]),
    );
    final qs = plan.allQuestions;
    final a = qs.firstWhere((q) => q.kind == VerifyKind.missingLine);
    final o = applyVerification(lines, qs, [
      VerifyAnswer(question: a, sung: true, absStartMs: 14000, text: 'Gió thổi qua đây'),
    ]);
    expect(o.insertedCount, 1);
    expect(o.unresolved.single.kind, VerifyKind.addedWords);
    expect(o.lines[2].text, 'Anh nhớ em nhiều lắm');
  });
}
