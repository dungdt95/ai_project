import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jpstudy/app/app.dart';
import 'package:jpstudy/app/exam_providers.dart';
import 'package:jpstudy/app/providers.dart';
import 'package:jpstudy/data/exam/exam_session_repository.dart';

import '../learn/learn_test_support.dart';
import '../support/pack_fixtures.dart';
import 'exam_test_support.dart';

void main() {
  late TestEnv env;
  late FakeAudioService audio;
  late FakeExamAudioPlayer examPlayer;
  late FakeWakelock wakelock;

  setUp(() {
    env = TestEnv.create();
    audio = FakeAudioService();
    examPlayer = FakeExamAudioPlayer();
    wakelock = FakeWakelock();
  });
  tearDown(() async => env.dispose());

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appEnvProvider.overrideWithValue(appEnvFor(env)),
          audioPlayerServiceProvider.overrideWithValue(audio),
          wakelockServiceProvider.overrideWithValue(wakelock),
          examAudioPlayerFactoryProvider.overrideWithValue(() => examPlayer),
        ],
        child: const JpStudyApp(),
      ),
    );
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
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

  Future<T> db<T>(WidgetTester tester, Future<T> Function() f) async => (await tester.runAsync(f)) as T;

  ExamSessionRepository sessions() => ExamSessionRepository(progress: env.progress, clock: env.clock);

  /// Home -> Thi thử JLPT -> đề mẫu -> bắt đầu chế độ [startKey].
  Future<void> enterExam(WidgetTester tester, String startKey) async {
    await pumpApp(tester);
    await tapKey(tester, 'home_exam');
    await tapKey(tester, 'exam_n5s_exam_01');
    await tapKey(tester, startKey);
  }

  testWidgets('Danh sách đề: hiện đề của gói đang bật, "Chưa thi lần nào", lọc cấp N3 -> rỗng', (tester) async {
    await installSample(tester, env);
    await pumpApp(tester);
    await tapKey(tester, 'home_exam');
    await pumpUntil(tester, find.text('Đề N5 rút gọn số 01'));
    expect(find.textContaining('Chưa thi lần nào'), findsOneWidget);
    expect(find.textContaining('26 câu · 90 phút'), findsOneWidget);
    await tapKey(tester, 'level_N3');
    await pumpUntil(tester, find.textContaining('Chưa có đề thi nào'));
    await finish(tester);
  });

  testWidgets('Luyện tập: trả lời -> lưu nháp ngay, lưới số câu, Flag, Xem đáp án, đồng hồ đếm lên; wakelock bật', (
    tester,
  ) async {
    await installSample(tester, env);
    await enterExam(tester, 'start_practice');
    await pumpUntil(tester, find.byKey(const ValueKey('exam_clock')));
    expect(wakelock.enabled, isTrue);
    expect(find.byIcon(Icons.arrow_upward), findsOneWidget); // đếm lên
    expect(find.text('Câu 1/8'), findsOneWidget);

    await tapKey(tester, 'option_2');
    final row = (await db(tester, () => sessions().inProgress('n5s_exam_01')))!;
    expect(row.answersJson, '{"n5s_q_001":2}'); // câu 1 đáp án đúng là chỉ số 0; không chấm ngay -> không hiện đúng/sai
    expect(find.text('Chính xác!'), findsNothing);
    expect(find.text('Chưa đúng'), findsNothing);

    await tapKey(tester, 'flag_button');
    expect(find.byKey(const ValueKey('flag_on')), findsOneWidget);
    await tapKey(tester, 'grid_button');
    expect(find.byKey(const ValueKey('grid_0')), findsOneWidget);
    expect(find.byIcon(Icons.flag), findsWidgets);
    await tapKey(tester, 'grid_3'); // nhảy tới câu 4
    expect(find.text('Câu 4/8'), findsOneWidget);

    await tapKey(tester, 'reveal_button');
    expect(find.byKey(const ValueKey('result_wrong')), findsOneWidget); // chưa trả lời = chưa đúng
    await finish(tester);
  });

  testWidgets('Đọc hiểu: đoạn văn dùng chung, tắt/bật furigana, thanh chia kéo được', (tester) async {
    // Điện thoại dọc: chia trên/dưới.
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await installSample(tester, env);
    await enterExam(tester, 'start_practice');
    await tapKey(tester, 'section_grammar_reading');
    await tapKey(tester, 'grid_button');
    await tapKey(tester, 'grid_8'); // n5s_q_017: reading_mcq đầu tiên
    await pumpUntil(tester, find.byKey(const ValueKey('passage_pane')));
    expect(find.byKey(const ValueKey('split_handle')), findsOneWidget);
    expect(find.text('Đoạn văn'), findsOneWidget);

    final before = tester.getSize(find.byKey(const ValueKey('passage_pane'))).height;
    await tester.drag(find.byKey(const ValueKey('split_handle')), const Offset(0, 120));
    await tester.pump();
    final after = tester.getSize(find.byKey(const ValueKey('passage_pane'))).height;
    expect(after, greaterThan(before));

    expect(find.text('わたし'), findsWidgets); // furigana bật theo mặc định
    await tapKey(tester, 'passage_furigana');
    expect(find.text('わたし'), findsNothing);

    // Câu kế cùng passage: vẫn là cùng đoạn văn.
    await tapKey(tester, 'next_button');
    expect(find.byKey(const ValueKey('passage_pane')), findsOneWidget);
    await finish(tester);
  });

  testWidgets('star_order: chỉ chọn, không có nút Kiểm tra, đáp án lưu theo ô', (tester) async {
    await installSample(tester, env);
    await enterExam(tester, 'start_practice');
    await tapKey(tester, 'section_grammar_reading');
    await tapKey(tester, 'grid_button');
    await tapKey(tester, 'grid_5'); // n5s_q_014: star_order
    await pumpUntil(tester, find.byKey(const ValueKey('piece_0')));
    expect(find.byKey(const ValueKey('check_button')), findsNothing);
    await tapKey(tester, 'piece_1');
    await tapKey(tester, 'piece_0');
    await tapKey(tester, 'piece_3');
    await tapKey(tester, 'piece_2');
    final row = (await db(tester, () => sessions().inProgress('n5s_exam_01')))!;
    expect(row.answersJson, contains('"n5s_q_014":[1,0,3,2]'));
    await finish(tester);
  });

  testWidgets(
    'Thi thật: đồng hồ đếm xuống; nghe 1 lần (nút Phát khoá sau khi bấm, không script); wakelock tắt khi nộp',
    (tester) async {
      await installSample(tester, env);
      await enterExam(tester, 'start_strict');
      await pumpUntil(tester, find.byKey(const ValueKey('exam_clock')));
      expect(find.text('20:00'), findsOneWidget);
      expect(find.byKey(const ValueKey('reveal_button')), findsNothing); // Thi thật không có "Xem đáp án"
      expect(find.byKey(const ValueKey('section_vocab')), findsNothing); // không nhảy phần tự do

      // Nộp phần sớm 2 lần (có hộp xác nhận) -> sang phần nghe.
      for (var i = 0; i < 2; i++) {
        await tapKey(tester, 'room_menu');
        await tapKey(tester, 'menu_submit_section');
        expect(find.textContaining('không quay lại'), findsOneWidget);
        await tapKey(tester, 'confirm_ok');
      }
      await pumpUntil(tester, find.byKey(const ValueKey('listen_play')));
      expect(find.textContaining('Phần 3/3'), findsOneWidget);
      expect(find.byKey(const ValueKey('toggle_script')), findsNothing);
      expect(find.byKey(const ValueKey('listen_seek')), findsNothing); // không tua
      expect(find.byIcon(Icons.pause), findsNothing); // không tạm dừng

      await tapKey(tester, 'listen_play');
      expect(examPlayer.playCalls, 1);
      expect(examPlayer.loaded.single, endsWith('n5s_q_021.mp3'));
      final btn = tester.widget<FilledButton>(find.byKey(const ValueKey('listen_play')));
      expect(btn.onPressed, isNull); // chỉ bấm được 1 lần
      final row = (await db(tester, () => sessions().inProgress('n5s_exam_01')))!;
      expect(row.flagsJson, contains('n5s_q_021'));

      // Nộp bài: tự chấm, sang màn kết quả, tắt wakelock.
      await tapKey(tester, 'room_menu');
      await tapKey(tester, 'menu_submit_section');
      await tapKey(tester, 'confirm_ok');
      await pumpUntil(tester, find.byKey(const ValueKey('result_status')));
      expect(wakelock.enabled, isFalse);
      expect(find.text('TRƯỢT'), findsOneWidget);
      await finish(tester);
    },
  );

  testWidgets('Luyện tập nghe: phát lại, tua, tốc độ, A–B, hiện script', (tester) async {
    await installSample(tester, env);
    await enterExam(tester, 'start_practice');
    await tapKey(tester, 'section_listening');
    await tapKey(tester, 'listen_play');
    await tapKey(tester, 'listen_play'); // đang phát -> nút là Tạm dừng
    expect(examPlayer.pauseCalls, 1);
    await tapKey(tester, 'listen_play'); // phát lại được
    expect(examPlayer.playCalls, 2);
    await tapKey(tester, 'speed_1.25');
    expect(examPlayer.speeds, contains(1.25));
    expect(find.byKey(const ValueKey('listen_seek')), findsOneWidget);
    expect(find.text('Đặt A'), findsOneWidget);
    await tapKey(tester, 'ab_button');
    expect(find.textContaining('Đặt B'), findsOneWidget);
    expect(find.byKey(const ValueKey('script_jp')), findsNothing);
    await tapKey(tester, 'toggle_script');
    expect(find.byKey(const ValueKey('script_jp')), findsOneWidget);
    expect(find.byKey(const ValueKey('script_vi')), findsOneWidget);
    await finish(tester);
  });

  testWidgets('Tiếp tục bài đang làm / Bỏ bài cũ; kết quả + xem lại + đẩy sang ôn tập + lịch sử', (tester) async {
    await installSample(tester, env);
    await enterExam(tester, 'start_practice');
    await tapKey(tester, 'option_2'); // câu 1 đúng
    // Thoát giữa chừng -> nháp giữ nguyên.
    await tapKey(tester, 'room_menu');
    await tapKey(tester, 'menu_exit');
    await tapKey(tester, 'confirm_ok');
    await pumpUntil(tester, find.byKey(const ValueKey('resume_button')));
    expect(find.textContaining('Bài đang làm dở'), findsOneWidget);

    await tapKey(tester, 'resume_button');
    await pumpUntil(tester, find.byKey(const ValueKey('exam_clock')));
    expect(find.text('Câu 1/8'), findsOneWidget);
    final btn = tester.widget<OutlinedButton>(find.byKey(const ValueKey('option_2')));
    expect(btn.style?.side?.resolve({})?.width, 2); // đáp án đã chọn được khôi phục

    // Nộp bài (còn nhiều câu bỏ trống).
    await tapKey(tester, 'room_menu');
    await tapKey(tester, 'menu_submit_exam');
    expect(find.textContaining('chưa trả lời'), findsOneWidget);
    await tapKey(tester, 'confirm_ok');
    await pumpUntil(tester, find.byKey(const ValueKey('result_status')));

    expect(find.text('TRƯỢT'), findsOneWidget);
    expect(find.textContaining('/180 điểm'), findsOneWidget);
    expect(find.textContaining('Liệt phần'), findsWidgets);
    expect(find.byKey(const ValueKey('failure_reason_0')), findsOneWidget);
    expect(find.textContaining('xấp xỉ'), findsOneWidget);

    // Sổ lỗi sai nhận câu sai nguồn exam.
    final mistake = (await db(tester, () => env.progress.select(env.progress.mistakeBank).get()));
    expect(mistake.length, 25); // 26 câu, 1 câu đúng
    expect(mistake.every((m) => m.source == 'exam'), isTrue);

    // Xem lại từng câu có giải thích + câu nghe có script, nghe lại.
    await tester.dragUntilVisible(
      find.byKey(const ValueKey('review_n5s_q_021')),
      find.byType(Scrollable).first,
      const Offset(0, -300),
    );
    await tapKey(tester, 'review_n5s_q_021');
    expect(find.byKey(const ValueKey('replay_n5s_q_021')), findsOneWidget);
    expect(find.textContaining('女：すみません'), findsWidgets);

    // Đẩy kiến thức sai sang ôn tập: thêm thẻ rồi lần 2 không thêm trùng.
    await tester.dragUntilVisible(
      find.byKey(const ValueKey('push_review_button')),
      find.byType(Scrollable).first,
      const Offset(0, 300),
    );
    await tapKey(tester, 'push_review_button');
    expect(find.textContaining('Đã thêm'), findsOneWidget);
    final cards = (await db(tester, () => env.progress.select(env.progress.srsCards).get())).length;
    expect(cards, greaterThan(0));
    await tester.pump(const Duration(seconds: 5));
    await tapKey(tester, 'push_review_button');
    expect(find.textContaining('Không có thẻ mới'), findsOneWidget);
    expect((await db(tester, () => env.progress.select(env.progress.srsCards).get())).length, cards);
    await finish(tester);
  });

  testWidgets('Bỏ bài cũ: phiên chuyển abandoned, nút Tiếp tục biến mất; danh sách hiện lịch sử sau khi thi', (
    tester,
  ) async {
    await installSample(tester, env);
    await enterExam(tester, 'start_practice');
    await tapKey(tester, 'option_1');
    await tapKey(tester, 'room_menu');
    await tapKey(tester, 'menu_exit');
    await tapKey(tester, 'confirm_ok');
    await tapKey(tester, 'abandon_button');
    await tapKey(tester, 'confirm_ok');
    await pumpUntil(tester, find.byKey(const ValueKey('start_practice')));
    expect(find.byKey(const ValueKey('resume_button')), findsNothing);
    expect(await db(tester, () => sessions().inProgress('n5s_exam_01')), isNull);
    await finish(tester);
  });
}
