import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jpack_core/jpack_core.dart';
import 'package:jpstudy/app/app.dart';
import 'package:jpstudy/core/clock.dart';
import 'package:jpstudy/data/exam/personal_best.dart';
import 'package:jpstudy/data/progress_db/progress_database.dart';
import 'package:jpstudy/features/exam/personal_best_card.dart';

import '../learn/learn_test_support.dart';
import '../support/pack_fixtures.dart';

AttemptSnapshot snap(
  int id,
  int takenAt,
  int total, {
  String exam = 'e1',
  int duration = 600,
  Map<String, int> groups = const {},
}) => AttemptSnapshot(
  id: id,
  examUid: exam,
  takenAt: takenAt,
  totalScore: total,
  durationSec: duration,
  groupScores: groups,
);

void main() {
  const groups = [
    ScoreGroup(id: 'lang', title: 'Ngôn ngữ', max: 120, cutoff: 38),
    ScoreGroup(id: 'listen', title: 'Nghe', max: 60, cutoff: 19),
  ];

  group('previousAttempt: lượt gần nhất TRƯỚC lượt hiện tại, cùng đề', () {
    test('chọn lượt ngay trước theo takenAt; bỏ qua đề khác, lượt sau, chính nó', () {
      final cur = snap(5, 500, 90);
      final all = [snap(1, 100, 50), snap(3, 300, 70), snap(4, 400, 99, exam: 'khac'), cur, snap(6, 600, 120)];
      expect(previousAttempt(cur, all)!.id, 3);
    });

    test('lượt đầu tiên → null; đồng giờ thì xét id', () {
      expect(previousAttempt(snap(1, 100, 10), [snap(1, 100, 10)]), isNull);
      expect(previousAttempt(snap(2, 100, 10), [snap(1, 100, 5), snap(2, 100, 10), snap(3, 100, 20)])!.id, 1);
      expect(
        previousAttempt(snap(1, 100, 10), [snap(2, 100, 20)]),
        isNull,
        reason: 'lượt cùng giờ nhưng id lớn hơn là SAU',
      );
    });
  });

  group('comparePersonalBest', () {
    test('82 → 108 (+26), % từng nhóm, chênh thời gian', () {
      final prev = snap(1, 100, 82, duration: 1500, groups: {'lang': 60, 'listen': 30});
      final cur = snap(2, 200, 108, duration: 1300, groups: {'lang': 96, 'listen': 42});
      final pb = comparePersonalBest(cur, [prev, cur], groups)!;
      expect((pb.previousTotal, pb.currentTotal, pb.totalDelta), (82, 108, 26));
      expect(pb.durationDeltaSec, -200);
      expect(
        [for (final g in pb.groups) (g.groupId, g.previousPercent, g.currentPercent, g.delta)],
        [('lang', 50, 80, 30), ('listen', 50, 70, 20)],
      );
    });

    test('điểm giảm → delta âm; lượt trước thiếu nhóm → previousPercent null', () {
      final prev = snap(1, 100, 100, groups: {'lang': 100});
      final cur = snap(2, 200, 90, groups: {'lang': 60, 'listen': 30});
      final pb = comparePersonalBest(cur, [prev, cur], groups)!;
      expect(pb.totalDelta, -10);
      expect(pb.groups[0].delta, -33);
      expect(pb.groups[1].previousPercent, isNull);
      expect(pb.groups[1].delta, isNull);
    });

    test('không có lượt trước → null; so với lượt gần nhất chứ không phải điểm cao nhất', () {
      final cur = snap(3, 300, 60);
      expect(comparePersonalBest(cur, [cur], groups), isNull);
      final pb = comparePersonalBest(cur, [snap(1, 100, 150), snap(2, 200, 40), cur], groups)!;
      expect(pb.previousTotal, 40);
    });

    test('nhóm có max = 0 không chia cho 0', () {
      const zero = [ScoreGroup(id: 'z', title: 'Z', max: 0, cutoff: 0)];
      final pb = comparePersonalBest(snap(2, 2, 1, groups: {'z': 5}), [
        snap(1, 1, 1, groups: {'z': 3}),
      ], zero)!;
      expect(pb.groups.single.currentPercent, 0);
    });
  });

  test('định dạng chênh lệch', () {
    expect(signedDelta(26), '+26');
    expect(signedDelta(-5), '−5');
    expect(signedDelta(0), '±0');
    expect(durationDeltaText(-200), 'nhanh hơn 3 phút 20 giây');
    expect(durationDeltaText(75), 'chậm hơn 1 phút 15 giây');
    expect(durationDeltaText(0), 'bằng lượt trước');
  });

  group('màn kết quả thi', () {
    late TestEnv env;
    setUp(() => env = TestEnv.create());
    tearDown(() async => env.dispose());

    Future<int> addAttempt(WidgetTester tester, int total, int takenAt, int duration, String groupsJson) async {
      return (await tester.runAsync(
        () => env.progress
            .into(env.progress.examAttempts)
            .insert(
              ExamAttemptsCompanion.insert(
                examUid: 'n5s_exam_01',
                mode: 'practice',
                answersJson: '{}',
                groupScoresJson: groupsJson,
                totalScore: total,
                isPassed: total >= 80,
                durationSec: duration,
                takenAt: takenAt,
              ),
            ),
      ))!;
    }

    Future<void> settle(WidgetTester tester) async {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 400));
    }

    Future<void> tapKey(WidgetTester tester, String key) async {
      await pumpUntil(tester, find.byKey(ValueKey(key)));
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.tap(find.byKey(ValueKey(key)));
      await settle(tester);
    }

    Future<void> openResult(WidgetTester tester, int attemptId) async {
      await tester.pumpWidget(providerScope(appEnvFor(env), FakeAudioService(), const JpStudyApp()));
      await tapKey(tester, 'home_exam');
      await tapKey(tester, 'exam_n5s_exam_01');
      await tapKey(tester, 'attempt_$attemptId');
      await pumpUntil(tester, find.byKey(const ValueKey('result_status')));
    }

    testWidgets('lượt thứ 2 hiện "82 → 108 (+26)", nhóm và thời gian; lượt đầu hiện thông báo lần đầu', (tester) async {
      await installSample(tester, env);
      final a1 = await addAttempt(tester, 82, env.clock.nowMs() - 100000, 1500, '{"lang_reading":60,"listening":30}');
      final a2 = await addAttempt(tester, 108, env.clock.nowMs(), 1300, '{"lang_reading":96,"listening":42}');

      await openResult(tester, a2);
      await pumpUntil(tester, find.byKey(const ValueKey('pb_total')));
      expect(tester.widget<Text>(find.byKey(const ValueKey('pb_total'))).data, '82 → 108 (+26)');
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('pb_group_lang_reading'))).data,
        'Kiến thức ngôn ngữ · Đọc hiểu: 50% → 80% (+30%)',
      );
      expect(tester.widget<Text>(find.byKey(const ValueKey('pb_group_listening'))).data, 'Nghe hiểu: 50% → 70% (+20%)');
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('pb_duration'))).data,
        'Thời gian: 25 phút 00 giây → 21 phút 40 giây (nhanh hơn 3 phút 20 giây)',
      );
      expect(find.byKey(const ValueKey('pb_first')), findsNothing);

      // Lượt đầu tiên của đề: không có so sánh.
      await tester.pageBack();
      await settle(tester);
      await tapKey(tester, 'attempt_$a1');
      await pumpUntil(tester, find.byKey(const ValueKey('result_status')));
      await pumpUntil(tester, find.byKey(const ValueKey('pb_first')));
      expect(find.byKey(const ValueKey('pb_first')), findsOneWidget);
      expect(find.byKey(const ValueKey('personal_best')), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
    });
  });
}
