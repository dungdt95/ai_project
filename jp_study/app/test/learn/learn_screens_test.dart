import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jpstudy/app/app.dart';
import 'package:jpstudy/data/settings/settings_repository.dart';

import '../support/legacy_pack.dart';
import '../support/pack_fixtures.dart';
import 'learn_test_support.dart';

void main() {
  late TestEnv env;
  late FakeAudioService audio;

  setUp(() {
    env = TestEnv.create();
    audio = FakeAudioService();
  });
  tearDown(() async => env.dispose());

  Future<void> pumpApp(WidgetTester tester, {AppSettingsData settings = const AppSettingsData()}) async {
    await tester.pumpWidget(providerScope(appEnvFor(env, settings: settings), audio, const JpStudyApp()));
  }

  // Gỡ cây widget để huỷ stream Drift (timer đóng) trước khi test kết thúc.
  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    await pumpUntil(tester, find.byKey(ValueKey(key)));
    await tester.ensureVisible(find.byKey(ValueKey(key)));
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('Home -> Học -> bài -> chi tiết từ: đủ trường, thêm vào ôn tập 1 lần', (tester) async {
    await installSample(tester, env);
    await pumpApp(tester);

    await tapKey(tester, 'home_learn');
    await tapKey(tester, 'lesson_n5s_l_01');
    expect(find.text('Từ vựng (10)'), findsOneWidget);
    expect(find.text('Kanji (4)'), findsOneWidget);
    expect(find.text('Ngữ pháp (3)'), findsOneWidget);

    await tapKey(tester, 'vocab_n5s_v_0001');
    await pumpUntil(tester, find.byKey(const ValueKey('vocab_word')));
    expect(find.text('私'), findsWidgets);
    expect(find.text('わたし  [0]'), findsOneWidget, reason: 'cách đọc + trọng âm [0]');
    expect(find.text('TƯ'), findsOneWidget);
    expect(find.text('Đại từ'), findsOneWidget);
    expect(find.text('tôi'), findsOneWidget);
    expect(find.text('Tôi là sinh viên.'), findsOneWidget);
    // Ruby: furigana hiện trên chữ Hán trong câu ví dụ.
    expect(find.text('がくせい'), findsOneWidget);

    // Nút nghe từ phát đúng file cục bộ.
    await tester.tap(find.byTooltip('Nghe từ'));
    await tester.pump();
    expect(audio.played.single, endsWith('n5s_v_0001.mp3'));

    await tester.tap(find.byKey(const ValueKey('add_review')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await pumpUntil(tester, find.byKey(const ValueKey('in_review')));
    expect(find.text('Đã trong ôn tập'), findsOneWidget);
    expect(await tester.runAsync(() => env.progress.countSrsCards()), 1);
    await finish(tester);
  });

  testWidgets('Flashcard: lật thẻ, tự phát âm, thêm thẻ / thêm cả bài không trùng', (tester) async {
    await installSample(tester, env);
    await pumpApp(tester);

    await tapKey(tester, 'home_learn');
    await tapKey(tester, 'lesson_n5s_l_01');
    await tapKey(tester, 'open_flashcards');
    await pumpUntil(tester, find.byKey(const ValueKey('card_front')));
    expect(find.text('1 / 10'), findsOneWidget);
    expect(find.text('私'), findsOneWidget);
    expect(find.byKey(const ValueKey('card_back')), findsNothing);
    expect(audio.played, hasLength(1), reason: 'tự phát khi hiện thẻ');
    expect(audio.played.single, endsWith('n5s_v_0001.mp3'));

    await tester.tap(find.byKey(const ValueKey('flashcard')));
    await tester.pump();
    expect(find.byKey(const ValueKey('card_back')), findsOneWidget);
    expect(find.text('わたし [0]'), findsOneWidget);
    expect(find.text('tôi'), findsOneWidget);
    expect(find.text('Hán-Việt: TƯ'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('next_card')));
    await tester.pump();
    expect(find.text('2 / 10'), findsOneWidget);
    expect(find.byKey(const ValueKey('card_front')), findsOneWidget, reason: 'sang thẻ mới về mặt trước');
    expect(audio.played, hasLength(2));

    // Thêm thẻ hiện tại, rồi "Thêm cả bài": chỉ thêm 9 thẻ còn lại.
    await tester.tap(find.byKey(const ValueKey('add_review')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await pumpUntil(tester, find.byKey(const ValueKey('in_review')));
    expect(await tester.runAsync(() => env.progress.countSrsCards()), 1);

    await tester.tap(find.byKey(const ValueKey('add_all_cards')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
    expect(find.textContaining('Đã thêm 9 thẻ'), findsOneWidget);
    expect(await tester.runAsync(() => env.progress.countSrsCards()), 10);

    ScaffoldMessenger.of(tester.element(find.byKey(const ValueKey('flashcard')))).clearSnackBars();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('add_all_cards')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
    expect(find.textContaining('đã có trong ôn tập'), findsOneWidget);
    expect(await tester.runAsync(() => env.progress.countSrsCards()), 10, reason: 'thêm lần 2 không trùng');
    await finish(tester);
  });

  testWidgets('Flashcard: tắt tự phát âm trong Cài đặt thì không phát', (tester) async {
    await installSample(tester, env);
    await pumpApp(tester, settings: const AppSettingsData(autoPlayAudio: false));
    await tapKey(tester, 'home_learn');
    await tapKey(tester, 'lesson_n5s_l_01');
    await tapKey(tester, 'open_flashcards');
    await pumpUntil(tester, find.byKey(const ValueKey('card_front')));
    expect(audio.played, isEmpty);
    await finish(tester);
  });

  testWidgets('Ngữ pháp: cấu trúc, giải thích, khung so sánh, ví dụ ruby; làm bài tập mcq', (tester) async {
    await installLegacySample(tester, env);
    await pumpApp(tester);
    await tapKey(tester, 'home_learn');
    await tapKey(tester, 'lesson_n5s_l_05');
    await tester.tap(find.text('Ngữ pháp (2)'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'grammar_n5s_g_0009');
    await pumpUntil(tester, find.byKey(const ValueKey('grammar_pattern')));
    expect(find.text('～てもいいです'), findsOneWidget);
    expect(find.text('Vて + もいいです'), findsOneWidget);
    expect(find.byKey(const ValueKey('grammar_usage')), findsOneWidget);
    // M8: khung so sánh và ví dụ nằm ở tab "Ví dụ & So sánh".
    await tester.tap(find.byKey(const ValueKey('grammar_tab_examples')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('grammar_compare')), findsOneWidget);
    expect(find.text('So sánh mẫu dễ nhầm'), findsOneWidget);
    expect(find.textContaining('てはいけません'), findsOneWidget);
    expect(find.text('しゃしん'), findsOneWidget, reason: 'ruby trong ví dụ');

    await tester.tap(find.byKey(const ValueKey('grammar_tab_practice')));
    await tester.pumpAndSettle();
    await tapKey(tester, 'grammar_exercises');
    await pumpUntil(tester, find.byKey(const ValueKey('piece_0')));
    // Câu n5s_q_p09: star_order đúng = ここに入ってもいいですか。
    for (final i in [1, 3, 0, 2]) {
      await tester.tap(find.byKey(ValueKey('piece_$i')));
      await tester.pump();
    }
    await tester.tap(find.byKey(const ValueKey('check_button')));
    await tester.pump();
    expect(find.byKey(const ValueKey('result_correct')), findsOneWidget);
    expect(find.text('ここに入ってもいいですか。'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('next_button')));
    await tester.pump();
    expect(find.byKey(const ValueKey('summary')), findsOneWidget);
    expect(find.text('Hoàn thành: 1/1 câu đúng'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('Gói bị tắt: danh sách bài trống với hướng dẫn', (tester) async {
    await installSample(tester, env);
    await tester.runAsync(() => env.content.setPackEnabled('n5_sample', false));
    await pumpApp(tester);
    await tapKey(tester, 'home_learn');
    await pumpUntil(tester, find.textContaining('Chưa có bài học nào'));
    expect(find.byKey(const ValueKey('lesson_n5s_l_01')), findsNothing);
    await finish(tester);
  });
}
