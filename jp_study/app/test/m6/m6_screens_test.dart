import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jpstudy/app/app.dart';
import 'package:jpstudy/core/clock.dart';
import 'package:jpstudy/app/m6_providers.dart';
import 'package:jpstudy/app/providers.dart';
import 'package:jpstudy/app/study_providers.dart';
import 'package:jpstudy/data/content/content_repository.dart';
import 'package:jpstudy/data/progress_db/progress_database.dart';
import 'package:jpstudy/data/settings/settings_repository.dart';
import 'package:jpstudy/data/srs/review_service.dart';
import 'package:jpstudy/data/srs/srs_repository.dart';
import 'package:jpstudy/data/srs/srs_scheduler.dart';
import 'package:jpstudy/features/home/widgets/home_primary_cta.dart';

import '../learn/learn_test_support.dart';
import '../support/fake_feedback.dart';
import '../support/pack_fixtures.dart';

void main() {
  late TestEnv env;
  late FakeAudioService audio;
  late FakeFeedbackService feedback;

  setUp(() {
    env = TestEnv.create();
    audio = FakeAudioService();
    feedback = FakeFeedbackService();
  });
  tearDown(() async => env.dispose());

  Future<void> pumpApp(WidgetTester tester, {AppSettingsData settings = const AppSettingsData()}) async {
    await tester.pumpWidget(
      providerScope(appEnvFor(env, settings: settings), audio, const JpStudyApp(), feedback: feedback),
    );
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 700));
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    await pumpUntil(tester, find.byKey(ValueKey(key)));
    await tester.ensureVisible(find.byKey(ValueKey(key)));
    await tester.tap(find.byKey(ValueKey(key)));
    await settle(tester);
  }

  Future<T> db<T>(WidgetTester tester, Future<T> Function() f) async => (await tester.runAsync(f)) as T;

  Future<void> addCards(WidgetTester tester, int n) => db(tester, () async {
    final srs = SrsRepository(progress: env.progress, clock: env.clock);
    for (var i = 1; i <= n; i++) {
      await srs.addCard('n5s_v_${i.toString().padLeft(4, '0')}', 'vocab');
    }
  });

  Future<void> rateCard(WidgetTester tester, int rating) async {
    await tapKey(tester, 'show_answer');
    await tapKey(tester, 'rate_$rating');
  }

  group('Home mới (M6.7)', () {
    testWidgets(
      'có thẻ: 1 CTA chính + ước tính phút, Học nhanh, 3 ô Sắp có (vô hiệu), tiến độ gói, tiện ích cũ còn nguyên',
      (tester) async {
        await installSample(tester, env);
        await addCards(tester, 3);
        await pumpApp(tester);
        await pumpUntil(tester, find.byKey(const ValueKey('home_cta_review')));
        expect(find.text('Tiếp tục ôn (3 thẻ) · ~1 phút'), findsOneWidget);
        expect(find.byKey(const ValueKey('home_cta_learn')), findsNothing);
        expect(find.byKey(const ValueKey('home_session_hint')), findsNothing, reason: 'chỉ hiện khi > 60 thẻ');

        // Header.
        expect(tester.widget<Text>(find.byKey(const ValueKey('home_greeting'))).data, startsWith('Chào buổi'));
        expect(find.text('0 ngày'), findsOneWidget);
        expect(find.byKey(const ValueKey('home_freezes')), findsOneWidget);
        expect(find.byKey(const ValueKey('home_goal_ring')), findsOneWidget);
        expect(find.text('0/30'), findsOneWidget);

        // Học nhanh + Sắp có. M9.7: Kanji 60s / Chia thể 60s đã dùng được (đổi từ 'soon_*'); chỉ còn Nghe rảnh tay.
        for (final k in ['home_quick3', 'home_kanji60', 'home_conj60', 'home_kanji_wall']) {
          expect(tester.widget<ActionChip>(find.byKey(ValueKey(k))).onPressed, isNotNull, reason: k);
        }
        expect(find.byKey(const ValueKey('soon_kanji60')), findsNothing);
        expect(find.byKey(const ValueKey('soon_conj60')), findsNothing);
        // M11: Nghe rảnh tay đã dùng được (đổi key 'soon_hands_free' -> 'home_hands_free'), không còn ô "Sắp có".
        expect(find.byKey(const ValueKey('soon_hands_free')), findsNothing);
        expect(tester.widget<ActionChip>(find.byKey(const ValueKey('home_hands_free'))).onPressed, isNotNull);
        expect(tester.widget<ActionChip>(find.byKey(const ValueKey('home_achievements'))).onPressed, isNotNull);
        expect(find.textContaining('Sắp có'), findsNothing);

        // Tiến độ gói: 3 / tổng mục của gói.
        final total = (await db(
          tester,
          () => ContentRepository(env.content).enabledPackItemUids(),
        ))['n5_sample']!.length;
        final progress = find.byKey(const ValueKey('pack_progress_n5_sample'));
        expect(progress, findsOneWidget);
        expect(
          find.descendant(of: progress, matching: find.text('${(3 * 100 / total).round()}% · 3/$total mục')),
          findsOneWidget,
        );

        // Mọi key cũ vẫn còn (test cũ không phải sửa).
        for (final k in [
          'home_learn',
          'home_review',
          'home_review_counts',
          'home_quiz',
          'home_mistakes',
          'home_mistake_count',
          'home_exam',
          'home_notes',
          'home_stats',
          'home_backup',
          'home_quick_add',
        ]) {
          expect(find.byKey(ValueKey(k)), findsOneWidget, reason: k);
        }
        await finish(tester);
      },
    );

    testWidgets('hết thẻ: CTA đổi thành "Học bài mới", Học nhanh bị vô hiệu', (tester) async {
      await installSample(tester, env);
      await pumpApp(tester);
      await pumpUntil(tester, find.byKey(const ValueKey('home_cta_learn')));
      expect(find.text('Học bài mới'), findsOneWidget);
      expect(find.byKey(const ValueKey('home_cta_review')), findsNothing);
      expect(tester.widget<ActionChip>(find.byKey(const ValueKey('home_quick3'))).onPressed, isNull);
      await finish(tester);
    });

    testWidgets('chưa cài gói nào: không lỗi, hiện hướng dẫn nạp gói', (tester) async {
      await pumpApp(tester);
      await pumpUntil(tester, find.byKey(const ValueKey('home_pack_progress')));
      expect(find.textContaining('Chưa có gói nội dung nào'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('đạt mục tiêu hôm nay: vòng tròn ✓, chuỗi 1 ngày (tính từ review_logs, gồm cram)', (tester) async {
      await installSample(tester, env);
      await db(tester, () async {
        await env.progress.setSetting(SettingKeys.dailyCardGoal, '15');
        for (var i = 0; i < 15; i++) {
          await env.progress
              .into(env.progress.reviewLogs)
              .insert(
                ReviewLogsCompanion.insert(
                  itemUid: 'n5s_v_0001',
                  rating: 3,
                  reviewedAt: env.clock.now().millisecondsSinceEpoch + i,
                  isCram: Value(i.isOdd),
                ),
              );
        }
      });
      await pumpApp(tester, settings: const AppSettingsData(dailyCardGoal: 15));
      await pumpUntil(tester, find.text('1 ngày'));
      expect(tester.widget<Text>(find.byKey(const ValueKey('goal_ring_text'))).data, '✓');
      await finish(tester);
    });

    testWidgets('> 60 thẻ: hiện "Phiên 1/N", CTA chỉ nói số thẻ của 1 phiên', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appEnvProvider.overrideWithValue(appEnvFor(env)),
            reviewQueueProvider(ReviewTypeFilter.all).overrideWith(
              (ref) => ReviewQueue(
                due: [
                  for (var i = 0; i < 70; i++)
                    ReviewEntry(
                      uid: 'd$i',
                      type: 'vocab',
                      state: const SrsCardState(state: SrsStates.review, dueAt: 0),
                    ),
                ],
                fresh: const [],
              ),
            ),
            cardDurationProvider.overrideWith((ref) => 12000),
          ],
          child: const MaterialApp(home: Scaffold(body: HomePrimaryCta())),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('Tiếp tục ôn (20 thẻ) · ~4 phút'), findsOneWidget);
      expect(find.text('Phiên 1/4 · mỗi phiên tối đa 20 thẻ'), findsOneWidget);
    });
  });

  group('Phiên ôn (M6.3, M6.4, M6.6)', () {
    testWidgets('chia phiên + tổng kết + Ôn tiếp phiên sau; combo/âm: ting, ting, fanfare', (tester) async {
      await installSample(tester, env);
      await addCards(tester, 3);
      await pumpApp(tester, settings: const AppSettingsData(sessionChunkSize: 2));
      await tapKey(tester, 'home_review');
      await tapKey(tester, 'hub_start');
      await pumpUntil(tester, find.byKey(const ValueKey('review_remaining')));
      expect(find.text('Còn 2 thẻ'), findsOneWidget, reason: 'phiên 1 chỉ có 2 trong 3 thẻ');

      await rateCard(tester, SrsRating.easy);
      await rateCard(tester, SrsRating.easy);

      expect(find.byKey(const ValueKey('review_summary')), findsOneWidget);
      expect(find.text('Xong! Đã ôn 2 lượt thẻ.'), findsOneWidget);
      expect(tester.widget<Text>(find.byKey(const ValueKey('summary_percent'))).data, '100%');
      expect(tester.widget<Text>(find.byKey(const ValueKey('summary_combo'))).data, 'x2');
      expect(tester.widget<Text>(find.byKey(const ValueKey('summary_time'))).data, endsWith('giây'));
      expect(tester.widget<Text>(find.byKey(const ValueKey('summary_goal'))).data, 'Mục tiêu hôm nay: 0 → 2/30');
      expect(feedback.calls, ['correct', 'correct', 'sessionDone']);

      // Còn 1 thẻ mới → mở phiên kế.
      await tapKey(tester, 'summary_continue');
      await pumpUntil(tester, find.byKey(const ValueKey('review_remaining')));
      expect(find.text('Còn 1 thẻ'), findsOneWidget);
      await rateCard(tester, SrsRating.hard); // Khó: thẻ mới học dở → quay lại hàng đợi
      expect(find.text('Còn 1 thẻ'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('huy hiệu combo hiện từ x2, Quên reset combo và phát âm "sai"', (tester) async {
      await installSample(tester, env);
      await addCards(tester, 3);
      await pumpApp(tester);
      await tapKey(tester, 'home_review');
      await tapKey(tester, 'hub_start');
      await pumpUntil(tester, find.byKey(const ValueKey('review_remaining')));
      expect(find.byKey(const ValueKey('combo_badge')), findsNothing);
      await rateCard(tester, SrsRating.easy);
      expect(find.byKey(const ValueKey('combo_badge')), findsNothing, reason: 'x1 chưa hiện');
      await rateCard(tester, SrsRating.good);
      expect(tester.widget<Text>(find.byKey(const ValueKey('combo_badge'))).data, 'x2');
      await rateCard(tester, SrsRating.again);
      expect(find.byKey(const ValueKey('combo_badge')), findsNothing);
      expect(feedback.calls, ['correct', 'correct', 'wrong']);
      await finish(tester);
    });

    testWidgets('chấm thẻ không bị ảnh hưởng bởi combo: lịch FSRS như nhau với mọi mức combo', (tester) async {
      await installSample(tester, env);
      await addCards(tester, 1);
      final before = await db(tester, () => env.progress.getSrsCard('n5s_v_0001'));
      await pumpApp(tester);
      await tapKey(tester, 'home_review');
      await tapKey(tester, 'hub_start');
      await rateCard(tester, SrsRating.easy);
      final after = await db(tester, () => env.progress.getSrsCard('n5s_v_0001'));
      expect(after!.reps, before!.reps + 1);
      expect(after.state, SrsStates.review, reason: 'thẻ mới + Dễ → ôn dài hạn, lịch do FSRS quyết định');
      await finish(tester);
    });

    testWidgets('Học nhanh 3 phút: ghi activity_records(quick_session) khi xong', (tester) async {
      await installSample(tester, env);
      await addCards(tester, 3);
      await pumpApp(tester);
      await pumpUntil(tester, find.byKey(const ValueKey('home_cta_review')));
      await tapKey(tester, 'home_quick3');
      await pumpUntil(tester, find.text('Học nhanh 3 phút'));
      await pumpUntil(tester, find.byKey(const ValueKey('review_remaining')));
      expect(find.text('Còn 3 thẻ'), findsOneWidget);
      await rateCard(tester, SrsRating.easy);
      await rateCard(tester, SrsRating.easy);
      await rateCard(tester, SrsRating.easy);
      expect(find.byKey(const ValueKey('review_summary')), findsOneWidget);
      final rec = (await db(tester, () => env.progress.select(env.progress.activityRecords).get())).single;
      expect((rec.kind, rec.scopeKey, rec.score, rec.maxScore), ('quick_session', 'all', 3, 3));
      expect(rec.at, env.clock.nowMs());
      await finish(tester);
    });

    testWidgets('Cram Mode không ghi quick_session và có tổng kết', (tester) async {
      await installSample(tester, env);
      await addCards(tester, 1);
      await pumpApp(tester);
      await tapKey(tester, 'home_review');
      await tapKey(tester, 'hub_cram');
      await tapKey(tester, 'cram_pack_n5_sample');
      await rateCard(tester, SrsRating.good);
      expect(find.text('Xong! Đã xem lại 1 lượt.'), findsOneWidget);
      expect(await db(tester, () => env.progress.select(env.progress.activityRecords).get()), isEmpty);
      await finish(tester);
    });
  });

  group('Quick Quiz & Cài đặt & Thống kê', () {
    testWidgets('Quick Quiz: mỗi câu có phản hồi âm; xong có fanfare', (tester) async {
      await installSample(tester, env);
      await pumpApp(tester);
      await tapKey(tester, 'home_quiz');
      await tester.tap(find.text('5'));
      await tester.pump();
      await tapKey(tester, 'quiz_start');
      for (var i = 0; i < 5; i++) {
        await pumpUntil(tester, find.byKey(const ValueKey('option_0')));
        await tester.tap(find.byKey(const ValueKey('option_0')));
        await settle(tester);
        await tapKey(tester, 'next_button');
      }
      expect(find.byKey(const ValueKey('summary')), findsOneWidget);
      final perAnswer = feedback.calls.where((c) => c != 'sessionDone');
      expect(perAnswer, hasLength(5));
      expect(perAnswer.every((c) => c == 'correct' || c == 'wrong' || c.startsWith('combo:')), isTrue);
      expect(feedback.count('sessionDone'), 1);
      await finish(tester);
    });

    testWidgets('Cài đặt: mục tiêu ngày, cỡ phiên, âm thanh, rung lưu vào app_settings', (tester) async {
      await pumpApp(tester);
      await pumpUntil(tester, find.byKey(const ValueKey('home_learn')));
      await tester.scrollUntilVisible(find.text('Cài đặt'), 200, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text('Cài đặt'));
      await settle(tester);

      final goal = find.byKey(const ValueKey('daily_goal_segment'));
      await tester.scrollUntilVisible(goal, 200, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.descendant(of: goal, matching: find.text('60')));
      await settle(tester);
      expect(await db(tester, () => env.progress.getSetting('daily_card_goal')), '60');

      final chunk = find.byKey(const ValueKey('session_chunk_segment'));
      await tester.tap(find.descendant(of: chunk, matching: find.text('30')));
      await settle(tester);
      expect(await db(tester, () => env.progress.getSetting('session_chunk_size')), '30');

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('haptic_switch')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const ValueKey('sound_switch')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('haptic_switch')));
      await settle(tester);
      expect(await db(tester, () => env.progress.getSetting('sound_enabled')), '0');
      expect(await db(tester, () => env.progress.getSetting('haptic_enabled')), '0');

      // Nạp lại từ DB: giữ đúng.
      final loaded = await db(tester, () => SettingsRepository(env.progress).load());
      expect(
        (loaded.dailyCardGoal, loaded.sessionChunkSize, loaded.soundEnabled, loaded.hapticEnabled),
        (60, 30, false, false),
      );
      await finish(tester);
    });

    testWidgets('Thống kê: thêm "Chuỗi mục tiêu" và "Băng bảo vệ", giữ chuỗi ngày học cũ', (tester) async {
      await installSample(tester, env);
      await pumpApp(tester);
      await tapKey(tester, 'home_stats');
      await pumpUntil(tester, find.byKey(const ValueKey('stat_goal_streak')));
      expect(find.byKey(const ValueKey('stat_streak')), findsOneWidget);
      expect(find.text('Chuỗi mục tiêu'), findsOneWidget);
      expect(find.text('Băng bảo vệ'), findsOneWidget);
      expect(find.byKey(const ValueKey('stat_freezes')), findsOneWidget);
      await finish(tester);
    });
  });
}
