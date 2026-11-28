import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jpstudy/app/app.dart';
import 'package:jpstudy/app/m11_providers.dart';
import 'package:jpstudy/app/m6_providers.dart';
import 'package:jpstudy/app/providers.dart';
import 'package:jpstudy/data/achievements/achievement_defs.dart';
import 'package:jpstudy/data/achievements/achievement_service.dart';
import 'package:jpstudy/data/commute/commute_models.dart';
import 'package:jpstudy/data/exam/exam_data.dart';
import 'package:jpstudy/features/exam/exam_room_screen.dart';
import 'package:jpstudy/features/achievements/achievements_screen.dart';
import 'package:jpstudy/features/commute/commute_screen.dart';

import '../learn/learn_test_support.dart';
import '../support/fake_feedback.dart';
import '../support/pack_fixtures.dart';
import 'commute_fakes.dart';

class _Stats implements AchievementStatsSource {
  _Stats(this.value);

  AchievementStats value;

  @override
  Future<AchievementStats> load() async => value;
}

void main() {
  late TestEnv env;
  late FakeFeedbackService feedback;
  late FakeCommutePlayer player;

  setUp(() {
    env = TestEnv.create();
    feedback = FakeFeedbackService();
    player = FakeCommutePlayer();
  });
  tearDown(() async {
    await player.dispose();
    await env.dispose();
  });

  CommutePlaylist twoEntries() => const CommutePlaylist([
    CommuteEntry(uid: 'a', title: '犬', meaning: 'con chó', steps: [AudioStep('/a')]),
    CommuteEntry(uid: 'b', title: '猫', meaning: 'con mèo', steps: [AudioStep('/b')]),
  ]);

  Future<void> pumpScreen(
    WidgetTester tester,
    Widget home, {
    CommutePlaylist? playlist,
    AchievementStatsSource? stats,
  }) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appEnvProvider.overrideWithValue(appEnvFor(env)),
          audioPlayerServiceProvider.overrideWithValue(FakeAudioService()),
          feedbackServiceProvider.overrideWithValue(feedback),
          commutePlayerProvider.overrideWithValue(player),
          if (playlist != null)
            commutePlaylistLoaderProvider.overrideWithValue((source, {lessonUid}) async => playlist),
          if (stats != null)
            achievementServiceProvider.overrideWith(
              (ref) => AchievementService(progress: env.progress, clock: env.clock, stats: stats),
            ),
        ],
        child: MaterialApp(home: home),
      ),
    );
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    await pumpUntil(tester, find.byKey(ValueKey(key)));
    await tester.ensureVisible(find.byKey(ValueKey(key)));
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump(const Duration(milliseconds: 100));
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
  }

  group('Màn Nghe rảnh tay (M11.2)', () {
    testWidgets('bắt đầu → hiện mục đang phát; tạm dừng/tiếp tục/mục kế/dừng gọi đúng player', (tester) async {
      await pumpScreen(tester, const CommuteScreen(), playlist: twoEntries());
      expect(find.byKey(const ValueKey('commute_source_lesson')), findsOneWidget);
      expect(find.byKey(const ValueKey('commute_source_forgetful')), findsOneWidget);
      expect(find.byKey(const ValueKey('commute_source_due')), findsOneWidget);
      expect(find.byKey(const ValueKey('commute_now_playing')), findsNothing);

      await tapKey(tester, 'commute_start');
      expect(player.calls, ['start:2']);
      expect(find.byKey(const ValueKey('commute_now_playing')), findsOneWidget);
      expect(find.text('犬'), findsOneWidget);
      expect(find.text('con chó'), findsOneWidget);
      expect(find.text('Mục 1/2'), findsOneWidget);

      await tapKey(tester, 'commute_toggle');
      expect(player.calls.last, 'pause');
      await tapKey(tester, 'commute_toggle');
      expect(player.calls.last, 'resume');
      await tapKey(tester, 'commute_next');
      expect(player.calls.last, 'next');
      await tapKey(tester, 'commute_stop');
      expect(player.calls.last, 'stop');
      expect(find.byKey(const ValueKey('commute_now_playing')), findsNothing);
      await finish(tester);
    });

    testWidgets('chọn hẹn giờ, tốc độ, khoảng nghỉ: áp dụng cho player; hẹn giờ gắn sau khi bắt đầu', (tester) async {
      await pumpScreen(tester, const CommuteScreen(), playlist: twoEntries());
      await tapKey(tester, 'commute_sleep_30');
      await tester.drag(find.byKey(const ValueKey('commute_speed')), const Offset(-2000, 0));
      await tester.pump();
      expect(player.speed, commuteSpeedMin);
      await tester.drag(find.byKey(const ValueKey('commute_gap')), const Offset(2000, 0));
      await tester.pump();
      expect(player.gap, commuteGapMax);
      await tapKey(tester, 'commute_start');
      expect(player.sleepMinutes, 30);
      expect(find.text('Hẹn giờ tắt (còn 30 phút)'), findsOneWidget);
      await tapKey(tester, 'commute_sleep_off');
      expect(player.sleepMinutes, isNull);
      await finish(tester);
    });

    testWidgets('không có mục nào để nghe: báo bằng chữ, không bắt đầu, không crash', (tester) async {
      await pumpScreen(tester, const CommuteScreen(), playlist: CommutePlaylist.empty);
      await tapKey(tester, 'commute_start');
      expect(player.calls, isEmpty);
      expect(find.byKey(const ValueKey('commute_message')), findsOneWidget);
      expect(tester.widget<Text>(find.byKey(const ValueKey('commute_message'))).data, contains('Chưa có thẻ hay quên'));
      await finish(tester);
    });

    testWidgets('nguồn Một bài học: chưa chọn bài thì nhắc chọn', (tester) async {
      await pumpScreen(tester, const CommuteScreen(), playlist: twoEntries());
      await tapKey(tester, 'commute_source_lesson');
      await tapKey(tester, 'commute_start');
      expect(find.text('Hãy chọn một bài học.'), findsOneWidget);
      expect(player.calls, isEmpty);
      await finish(tester);
    });

    testWidgets('thiếu giọng vi-VN: báo đúng 1 lần (SnackBar) + ghi chú, nghĩa hiện bằng chữ', (tester) async {
      player.ttsUnavailable = true;
      await pumpScreen(tester, const CommuteScreen(), playlist: twoEntries());
      await tapKey(tester, 'commute_start');
      expect(find.byKey(const ValueKey('commute_tts_snack')), findsOneWidget);
      expect(find.byKey(const ValueKey('commute_tts_note')), findsOneWidget);
      expect(find.text('con chó'), findsOneWidget);
      // Đổi trạng thái (tạm dừng/tiếp tục) không báo lại: xoá SnackBar cũ rồi kiểm không có cái mới.
      ScaffoldMessenger.of(tester.element(find.byType(CommuteScreen))).clearSnackBars();
      await tester.pump(const Duration(milliseconds: 500));
      await tapKey(tester, 'commute_toggle');
      await tapKey(tester, 'commute_toggle');
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const ValueKey('commute_tts_snack')), findsNothing);
      await finish(tester);
    });

    testWidgets('Home: ô Nghe rảnh tay dùng được (không còn "Sắp có") và mở màn điều khiển', (tester) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appEnvProvider.overrideWithValue(appEnvFor(env)),
            audioPlayerServiceProvider.overrideWithValue(FakeAudioService()),
            feedbackServiceProvider.overrideWithValue(feedback),
            commutePlayerProvider.overrideWithValue(player),
          ],
          child: const JpStudyApp(),
        ),
      );
      await pumpUntil(tester, find.byKey(const ValueKey('home_hands_free')));
      expect(find.textContaining('Sắp có'), findsNothing);
      await tapKey(tester, 'home_hands_free');
      expect(find.byType(CommuteScreen), findsOneWidget);
      await finish(tester);
    });
  });

  group('Phối hợp với player khác', () {
    testWidgets('vào phòng thi thì dừng Nghe rảnh tay đang chạy', (tester) async {
      await player.start(twoEntries());
      expect(player.state.isActive, isTrue);
      await pumpScreen(tester, const ExamRoomScreen(examUid: 'khong_co', mode: ExamMode.practice, resume: false));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 100));
      expect(player.calls, contains('stop'));
      expect(player.state.isActive, isFalse);
      await finish(tester);
    });

    testWidgets('phát audio gói (flashcard, bài học...) thì dừng Nghe rảnh tay; khi rảnh không đụng tới', (
      tester,
    ) async {
      await tester.runAsync(() async => env.importer.install(await env.buildSample()));
      final container = ProviderContainer(
        overrides: [
          appEnvProvider.overrideWithValue(appEnvFor(env)),
          audioPlayerServiceProvider.overrideWithValue(FakeAudioService()),
          commutePlayerProvider.overrideWithValue(player),
        ],
      );
      addTearDown(container.dispose);
      final pack = (await tester.runAsync(() => container.read(contentRepositoryProvider).enabledPacks()))!.first;
      final audio = container.read(packAudioPlayerProvider);

      expect(await tester.runAsync(() => audio.play(pack.mediaDir, 'media/audio/n5s_v_0001.mp3')), isNull);
      expect(player.calls, isEmpty, reason: 'đang rảnh: không gọi stop');

      await player.start(twoEntries());
      expect(await tester.runAsync(() => audio.play(pack.mediaDir, 'media/audio/n5s_v_0001.mp3')), isNull);
      expect(player.calls.last, 'stop');
      expect(player.state.isActive, isFalse);
    });
  });

  group('Màn Huy hiệu + thông báo mở khoá (M11.3)', () {
    testWidgets('liệt kê 7 huy hiệu: đã mở (kèm ngày) và chưa mở (kèm x/y)', (tester) async {
      final stats = _Stats(const AchievementStats(conjBlitzBest: 25, bossesConquered: 3));
      await pumpScreen(tester, const AchievementsScreen(), stats: stats);
      await pumpUntil(tester, find.byKey(const ValueKey('achievement_boss_5')));
      for (final d in achievementDefs) {
        expect(find.byKey(ValueKey('achievement_${d.id}')), findsOneWidget, reason: d.id);
      }
      expect(find.text('3/5'), findsOneWidget);
      expect(find.text('0/7'), findsOneWidget);
      // Vừa mở màn → tự kiểm → mở conj_20 → cập nhật.
      await pumpUntil(tester, find.textContaining('Đã mở ngày'));
      expect(find.text('Đã mở 1/7 huy hiệu'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('mở khoá mới: SnackBar + âm sessionDone 1 lần; mở lại màn không báo nữa', (tester) async {
      final stats = _Stats(const AchievementStats(strictPasses: 1));
      await pumpScreen(tester, const AchievementsScreen(), stats: stats);
      await pumpUntil(tester, find.byKey(const ValueKey('achievement_snack')));
      expect(find.textContaining('Thí sinh thực thụ'), findsWidgets);
      expect(feedback.count('sessionDone'), 1);
      await finish(tester);

      await pumpScreen(tester, const AchievementsScreen(), stats: stats);
      await pumpUntil(tester, find.byKey(const ValueKey('achievement_strict_pass')));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const ValueKey('achievement_snack')), findsNothing);
      expect(feedback.count('sessionDone'), 1, reason: 'idempotent: không phát lại âm');
      await finish(tester);
    });
  });
}
