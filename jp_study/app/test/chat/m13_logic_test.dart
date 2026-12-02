import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:jpack_core/jpack_core.dart' show parseRuby;
import 'package:jpstudy/app/m12_providers.dart';
import 'package:jpstudy/app/m13_providers.dart';
import 'package:jpstudy/app/providers.dart';
import 'package:jpstudy/app/study_providers.dart';
import 'package:jpstudy/data/chat/chat_context_ref.dart';
import 'package:jpstudy/data/chat/chat_controller.dart';
import 'package:jpstudy/data/chat/chat_models.dart';
import 'package:jpstudy/data/chat/chat_turns.dart';
import 'package:jpstudy/data/chat/coach_service.dart';
import 'package:jpstudy/data/chat/coach_verdict.dart';
import 'package:jpstudy/data/chat/gemini_client.dart';
import 'package:jpstudy/data/chat/japanese_speech.dart';
import 'package:jpstudy/data/chat/kaiwa_scenarios.dart';
import 'package:jpstudy/data/chat/kaiwa_session.dart';
import 'package:jpstudy/data/chat/prompts.dart';
import 'package:jpstudy/data/progress_db/progress_database.dart';

import 'chat_test_support.dart';

final _kanji = RegExp(r'[㐀-䶿一-鿿]');

void main() {
  group('kịch bản Kaiwa (nội dung tĩnh)', () {
    test('đúng 8 kịch bản: 5 N5 + 3 N4, id duy nhất, đủ trường', () {
      expect(kaiwaScenarios, hasLength(8));
      expect(kaiwaScenarios.where((s) => s.level == 'N5'), hasLength(5));
      expect(kaiwaScenarios.where((s) => s.level == 'N4'), hasLength(3));
      expect({for (final s in kaiwaScenarios) s.id}, hasLength(8));
      for (final s in kaiwaScenarios) {
        expect(s.suggestions, hasLength(3), reason: s.id);
        for (final t in [s.titleVi, s.botRoleVi, s.botName, s.goalVi, s.opening]) {
          expect(t.trim(), isNotEmpty, reason: s.id);
        }
      }
    });

    test('ruby đúng chuẩn: parse chặt được, ruby chỉ trên chữ Hán, mọi chữ Hán đều có ruby', () {
      for (final s in kaiwaScenarios) {
        for (final text in [s.opening, s.botName, ...s.suggestions]) {
          final segs = parseRuby(text); // ném lỗi nếu cú pháp sai
          for (final seg in segs) {
            if (seg.hasRuby) {
              // Phần chữ gốc của ruby chỉ gồm chữ Hán (không lẫn kana).
              expect(RegExp(r'^[㐀-䶿一-鿿]+$').hasMatch(seg.text), isTrue, reason: '${s.id}: $text');
            } else {
              expect(_kanji.hasMatch(seg.text), isFalse, reason: '${s.id}: chữ Hán thiếu ruby: $text');
            }
          }
        }
      }
    });

    test('tra theo id và theo context_uid', () {
      expect(kaiwaScenarioById('doctor')?.level, 'N4');
      expect(kaiwaScenarioById('khong-co'), isNull);
      expect(kaiwaScenarioFor('kaiwa:restaurant')?.id, 'restaurant');
      expect(kaiwaScenarioFor('grammar:x'), isNull);
      expect(kaiwaScenarioFor(null), isNull);
    });
  });

  group('ChatContextRef coach/kaiwa', () {
    test('mã hoá/giải mã khứ hồi; uid chứa ":"', () {
      final c = ChatContextRef.coach('vocab', 'pack:v:1');
      expect(c.encode(), 'coach:vocab:pack:v:1');
      final back = ChatContextRef.parse(c.encode())!;
      expect(back.kind, ChatContextRef.coachKind);
      expect(back.coachItem, (type: 'vocab', uid: 'pack:v:1'));
      expect(ChatContextRef.parse('kaiwa:restaurant')?.uid, 'restaurant');
      expect(ChatContextRef.parse('coach:kanji:x'), isNull);
      expect(ChatContextRef.parse('coach:vocab'), isNull);
      expect(ChatContextRef.parse('grammar:g1')?.kind, 'grammar');
    });
  });

  group('prompt (snapshot ràng buộc)', () {
    test('Coach: khung trả lời cố định', () {
      final p = buildSystemPrompt(mode: ChatMode.sentenceCoach, level: 'N5', contextJson: '{"x":1}');
      for (final must in [
        'Sentence Coach',
        'Đánh giá: <Đúng hoặc Gần đúng hoặc Sai>',
        '❌ <câu của học viên>',
        '✅ <câu đã sửa>',
        'tối đa 3 dòng',
        'Gợi ý tự nhiên hơn:',
        'attached',
        '{漢字|かな}',
        'Ngữ cảnh học (JSON):\n{"x":1}',
      ]) {
        expect(p, contains(must));
      }
      expect(p, isNot(contains('Chế độ: Hỏi Sensei')));
    });

    test('Kaiwa: vai, cấp, ≤ 3 câu, dòng "Sửa:", giữ vai, câu mở đầu, gợi ý, nhận xét', () {
      final s = kaiwaScenarioById('doctor')!;
      final p = buildSystemPrompt(mode: ChatMode.kaiwa, level: 'N5', contextJson: '{}', scenario: s);
      for (final must in [
        'Kaiwa nhập vai',
        'Bác sĩ phòng khám',
        'cấp N4 trở xuống',
        'Trình độ của học viên: N4',
        'tối đa 3 câu tiếng Nhật',
        'furigana',
        'đúng MỘT dòng cuối bắt đầu bằng "Sửa: "',
        'KHÔNG thêm dòng "Sửa:"',
        'không tự phá vai',
        'hỏi bằng tiếng Việt',
        s.opening,
        'đúng 3 gạch đầu dòng',
        'đúng 3 điểm tốt',
        '❌ <câu sai>',
        'đúng 2 mẫu câu',
      ]) {
        expect(p, contains(must), reason: must);
      }
      expect(p, isNot(contains('{{')), reason: 'còn placeholder chưa thay');
    });

    test('Kaiwa thiếu kịch bản → lùi về phần Hỏi Sensei; chế độ free không bị ảnh hưởng', () {
      expect(buildSystemPrompt(mode: ChatMode.kaiwa, level: 'N5', contextJson: '{}'), contains('Chế độ: Hỏi Sensei'));
      expect(buildSystemPrompt(mode: ChatMode.free, level: 'N3', contextJson: '{}'), contains('Hỏi tự do'));
    });
  });

  group('parseCoachVerdict', () {
    test('3 nhãn, thứ tự "Gần đúng" trước "Đúng"', () {
      expect(parseCoachVerdict('Đánh giá: Đúng\nGiải thích: ok'), CoachVerdict.correct);
      expect(parseCoachVerdict('Đánh giá: Gần đúng\n❌ a\n✅ b'), CoachVerdict.close);
      expect(parseCoachVerdict('Đánh giá: Sai'), CoachVerdict.wrong);
    });

    test('chịu định dạng lệch: đậm, bullet, dấu ：, hoa/thường, dòng không ở đầu', () {
      expect(parseCoachVerdict('**Đánh giá:** Đúng'), CoachVerdict.correct);
      expect(parseCoachVerdict('- Đánh giá: sai.'), CoachVerdict.wrong);
      expect(parseCoachVerdict('đánh giá：gần đúng'), CoachVerdict.close);
      expect(parseCoachVerdict('Mở đầu\nĐánh giá: Đúng\nGiải thích'), CoachVerdict.correct);
      expect(parseCoachVerdict('Đánh giá: Đúng 👍'), CoachVerdict.correct);
    });

    test('không parse được → null (hiển thị như thường)', () {
      for (final s in ['', 'Xin chào', 'Đánh giá: Tạm được', 'Đánh giá:', 'Câu này đúng', 'Đánh giá tổng quát: Đúng']) {
        expect(parseCoachVerdict(s), isNull, reason: s);
      }
      expect(parseCoachVerdict('Đánh giá: Đúng\nĐánh giá: Sai'), CoachVerdict.correct);
    });

    test('withoutVerdictLine bỏ đúng dòng đánh giá', () {
      expect(withoutVerdictLine('Đánh giá: Sai\n❌ a\n✅ b'), '❌ a\n✅ b');
      expect(withoutVerdictLine('Không có dòng đó'), 'Không có dòng đó');
    });
  });

  group('japaneseSpeechText', () {
    test('bỏ ruby nhưng giữ chữ Hán', () {
      expect(japaneseSpeechText('{毎朝|まいあさ}パンを{食|た}べます。'), '毎朝パンを食べます。');
    });

    test('bỏ dòng tiếng Việt, Sửa:, Đánh giá:, ❌/✅, Gợi ý, Giải thích', () {
      const msg = '''
Đánh giá: Gần đúng
❌ 私は学生いる。
✅ {私|わたし}は{学生|がくせい}です。
Giải thích: Dùng です sau danh từ.
Gợi ý tự nhiên hơn: {私|わたし}は{学生|がくせい}です。
Sửa: nên nói しゅみは…
いらっしゃいませ。{何人|なんにん}ですか。
Xin chào, đây là dòng tiếng Việt thôi.''';
      expect(japaneseSpeechText(msg), 'いらっしゃいませ。何人ですか。');
    });

    test('bỏ phần dịch trong ngoặc, nhãn đầu dòng, bullet, **đậm**, nhãn người nói', () {
      expect(japaneseSpeechText('- **ラーメン**を{一|ひと}つください。(Cho tôi một tô ramen)'), 'ラーメンを一つください。');
      expect(japaneseSpeechText('Ví dụ: {水|みず}をください。'), '水をください。');
      expect(japaneseSpeechText('A: こんにちは。\nB: はい。'), 'こんにちは。\nはい。');
      expect(japaneseSpeechText('こんにちは（挨拶）。'), 'こんにちは（挨拶）。');
    });

    test('dòng tiếng Việt có xen từ tiếng Nhật vẫn bị bỏ; không có tiếng Nhật → rỗng; ruby lỗi không ném', () {
      expect(japaneseSpeechText('Mẫu 〜たい diễn tả mong muốn của người nói'), isEmpty);
      expect(japaneseSpeechText('Chỉ có tiếng Việt'), isEmpty);
      expect(japaneseSpeechText(''), isEmpty);
      expect(japaneseSpeechText('{漢|}壊れた'), isNotEmpty);
    });
  });

  group('chọn mục Coach và phiên Coach', () {
    late ChatTestEnv t;
    setUp(() async {
      t = ChatTestEnv.create();
      await t.env.importer.install(await t.env.buildSample());
    });
    tearDown(() => t.dispose());

    Future<void> card(String uid, String type, {int state = 2, int dueOffsetDays = 0, int lapses = 0}) async {
      final now = t.env.clock.now().millisecondsSinceEpoch;
      await t.env.progress
          .into(t.env.progress.srsCards)
          .insertOnConflictUpdate(
            SrsCardsCompanion.insert(
              itemUid: uid,
              itemType: type,
              dueAt: now + dueOffsetDays * 86400000,
              createdAt: now,
              state: Value(state),
              lapses: Value(lapses),
            ),
          );
    }

    CoachPicker picker([int seed = 1]) => CoachPicker(
      review: t.container.read(reviewServiceProvider),
      content: t.container.read(contentRepositoryProvider),
      progress: t.env.progress,
      random: Random(seed),
    );

    test('ưu tiên thẻ đến hạn theo buildSession (quá hạn nhiều nhất trước); bỏ qua exclude', () async {
      await card('n5s_v_0001', 'vocab', dueOffsetDays: -1);
      await card('n5s_v_0002', 'vocab', dueOffsetDays: -10);
      await card('n5s_g_0001', 'grammar', state: 0); // thẻ mới không phải thẻ đến hạn
      final p = picker();
      expect((await p.pick())!.uid, 'n5s_v_0002');
      expect((await p.pick(exclude: {'n5s_v_0002'}))!.uid, 'n5s_v_0001');
    });

    test('không có thẻ đến hạn: lấy thẻ hay quên (lapses cao nhất)', () async {
      await card('n5s_v_0001', 'vocab', dueOffsetDays: 5, lapses: 1);
      await card('n5s_v_0002', 'vocab', dueOffsetDays: 5, lapses: 4);
      await card('n5s_g_0001', 'grammar', dueOffsetDays: 5, lapses: 2);
      final item = (await picker().pick())!;
      expect((item.type, item.uid), ('vocab', 'n5s_v_0002'));
      expect((await picker().pick(exclude: {'n5s_v_0002'}))!.uid, 'n5s_g_0001');
    });

    test('không đến hạn, không hay quên: ngẫu nhiên tất định theo seed, trong số thẻ có trong srs_cards', () async {
      final uids = [for (var i = 1; i <= 6; i++) 'n5s_v_000$i'];
      for (final u in uids) {
        await card(u, 'vocab', state: 0);
      }
      final a = (await picker(7).pick())!.uid;
      final b = (await picker(7).pick())!.uid;
      expect(a, b);
      expect(uids, contains(a));
      final seen = <String>{};
      for (var s = 0; s < 40; s++) {
        seen.add((await picker(s).pick())!.uid);
      }
      expect(seen.length, greaterThan(1));
    });

    test('chưa có thẻ từ vựng/ngữ pháp nào, hoặc chỉ thẻ kanji/ghi chú → null', () async {
      expect(await picker().pick(), isNull);
      await card('n5s_k_0001', 'kanji');
      await card('uid-ghi-chu', 'note');
      expect(await picker().pick(), isNull);
    });

    test('chọn mục KHÔNG ghi srs_cards/review_logs', () async {
      await card('n5s_v_0001', 'vocab', dueOffsetDays: -3, lapses: 1);
      final before = await t.env.progress.select(t.env.progress.srsCards).get();
      await picker().pick();
      expect(await t.env.progress.select(t.env.progress.srsCards).get(), before);
      expect(await t.env.progress.select(t.env.progress.reviewLogs).get(), isEmpty);
    });

    test('vocabDisplay: toàn Hán → ruby; Hán lẫn kana → ngoặc; không Hán → nguyên', () {
      expect(vocabDisplay('学生', 'がくせい'), '{学生|がくせい}');
      expect(vocabDisplay('食べる', 'たべる'), '食べる（たべる）');
      expect(vocabDisplay('ラーメン', 'らーめん'), 'ラーメン');
      expect(vocabDisplay('{学生|がくせい}', 'がくせい'), '{学生|がくせい}');
    });

    test(
      'CoachService.start/next: ghi system_note, đổi context_uid + tiêu đề, không lặp mục, không ghi FSRS',
      () async {
        await card('n5s_v_0001', 'vocab', dueOffsetDays: -3);
        await card('n5s_v_0002', 'vocab', dueOffsetDays: -2);
        await card('n5s_g_0001', 'grammar', dueOffsetDays: -1);
        final before = await t.env.progress.select(t.env.progress.srsCards).get();
        final svc = t.container.read(coachServiceProvider);
        final repo = t.container.read(chatRepositoryProvider);
        final id = (await svc.start())!;
        var s = (await repo.session(id))!;
        expect(s.mode, ChatMode.sentenceCoach);
        final used = <String>[ChatContextRef.parse(s.contextUid)!.coachItem!.uid];
        for (var i = 0; i < 2; i++) {
          expect(await svc.next(id), isTrue);
          s = (await repo.session(id))!;
          used.add(ChatContextRef.parse(s.contextUid)!.coachItem!.uid);
          expect(s.title, startsWith('Luyện câu: '));
        }
        expect(used.toSet(), hasLength(3), reason: 'ba mục khác nhau: $used');
        final notes = (await repo.messages(id)).where((m) => m.role == ChatRole.systemNote).toList();
        expect(notes, hasLength(3));
        expect(notes.first.content, startsWith('Luyện đặt câu'));
        expect(notes.last.content, startsWith('Mục tiếp theo'));
        expect(notes.first.content, contains('Hãy viết 1 câu'));
        // Hết mục: vòng mới, vẫn không lặp lại ngay mục hiện tại.
        expect(await svc.next(id), isTrue);
        expect(ChatContextRef.parse((await repo.session(id))!.contextUid)!.coachItem!.uid, isNot(used.last));
        expect(await t.env.progress.select(t.env.progress.srsCards).get(), before);
        expect(await t.env.progress.select(t.env.progress.reviewLogs).get(), isEmpty);
      },
    );

    test(
      'CoachService: chỉ có 1 thẻ → "Mục tiếp theo" trả false, giữ nguyên phiên; không có thẻ → start null',
      () async {
        final svc = t.container.read(coachServiceProvider);
        expect(await svc.start(), isNull);
        expect(await t.env.progress.select(t.env.progress.chatSessions).get(), isEmpty);
        await card('n5s_v_0001', 'vocab', dueOffsetDays: -1);
        final id = (await svc.start())!;
        expect(await svc.next(id), isFalse);
        expect(await t.container.read(chatRepositoryProvider).messages(id), hasLength(1));
      },
    );

    test('yêu cầu Coach: attached = mục đang luyện (không uid), prompt Coach, lượt đầu là user', () async {
      await card('n5s_v_0002', 'vocab', dueOffsetDays: -1);
      final id = (await t.container.read(coachServiceProvider).start())!;
      t.container.listen(chatControllerProvider(id), (_, _) {});
      t.llm.enqueue([const ChatText('Đánh giá: Đúng'), const ChatFinish('STOP')]);
      await t.container.read(chatControllerProvider(id).notifier).send('学生です。');
      final r = t.llm.requests.single;
      expect(r.turns.first.isUser, isTrue);
      expect(r.systemPrompt, contains('Sentence Coach'));
      final json = r.systemPrompt.split('Ngữ cảnh học (JSON):\n').last;
      final attached = (jsonDecode(json) as Map<String, Object?>)['attached']! as Map<String, Object?>;
      expect(attached['type'], 'practice_item');
      expect(attached['kind'], 'vocab');
      expect(attached['text'], isNotEmpty);
      expect(attached['meaning'], isNotEmpty);
      expect(json, isNot(contains('n5s_v_0002')));
      expect(json, isNot(contains('coach:')));
    });

    test('Coach ngữ pháp: attached có mẫu + nghĩa, không lộ uid', () async {
      await card('n5s_g_0001', 'grammar', dueOffsetDays: -1);
      final id = (await t.container.read(coachServiceProvider).start())!;
      final prompt = await t.container
          .read(chatContextLoaderProvider)
          .systemPrompt(
            mode: ChatMode.sentenceCoach,
            contextUid: (await t.container.read(chatRepositoryProvider).session(id))!.contextUid,
            sendContext: false,
          );
      expect(prompt, contains('"kind":"grammar"'));
      expect(prompt, contains('～は～です'));
      expect(prompt, isNot(contains('n5s_g_0001')));
    });
  });

  group('Kaiwa: yêu cầu gửi lên hợp lệ', () {
    late ChatTestEnv t;
    setUp(() => t = ChatTestEnv.create());
    tearDown(() => t.dispose());

    test('mọi kịch bản: tạo phiên = system_note + tin mở đầu của bot (assistant), context_uid đúng', () async {
      final repo = t.container.read(chatRepositoryProvider);
      for (final s in kaiwaScenarios) {
        final id = await createKaiwaSession(repo, s);
        final session = (await repo.session(id))!;
        expect((session.mode, session.contextUid, session.title), (ChatMode.kaiwa, 'kaiwa:${s.id}', s.titleVi));
        final msgs = await repo.messages(id);
        expect([for (final m in msgs) m.role], [ChatRole.systemNote, ChatRole.assistant]);
        expect(msgs.last.content, s.opening);
        expect(msgs.last.status, ChatStatus.done);
      }
    });

    test(
      'lượt đầu gửi đi là user (tin mở đầu của bot không gửi), body Gemini hợp lệ, vai nằm trong system prompt',
      () async {
        final repo = t.container.read(chatRepositoryProvider);
        final s = kaiwaScenarioById('restaurant')!;
        final id = await createKaiwaSession(repo, s);
        t.container.listen(chatControllerProvider(id), (_, _) {});
        final ctl = t.container.read(chatControllerProvider(id).notifier);
        t.llm.enqueue([const ChatText('二人ですね。'), const ChatFinish('STOP')]);
        await ctl.send('ふたりです。');
        final r = t.llm.requests.single;
        expect([for (final x in r.turns) (x.isUser, x.text)], [(true, 'ふたりです。')]);
        expect(r.systemPrompt, contains(s.opening));
        expect(r.systemPrompt, contains('Nhân viên quán ăn'));
        final contents = (GeminiClient.buildBody(r)['contents']! as List).cast<Map<String, Object?>>();
        expect(contents.first['role'], 'user');
        for (var i = 1; i < contents.length; i++) {
          expect(contents[i]['role'], i.isOdd ? 'model' : 'user', reason: 'vai phải xen kẽ');
        }
      },
    );

    test('hội thoại dài vượt cửa sổ trượt vẫn bắt đầu bằng user và xen kẽ vai', () async {
      final repo = t.container.read(chatRepositoryProvider);
      final id = await createKaiwaSession(repo, kaiwaScenarioById('doctor')!);
      t.container.listen(chatControllerProvider(id), (_, _) {});
      final ctl = t.container.read(chatControllerProvider(id).notifier);
      for (var i = 0; i < 9; i++) {
        t.llm.enqueue([ChatText('答え$i'), const ChatFinish('STOP')]);
        await ctl.send('はい$i');
      }
      final r = t.llm.requests.last;
      expect(r.turns.length, lessThanOrEqualTo(chatWindowSize));
      expect(r.turns.first.isUser, isTrue);
      expect(r.turns.last.isUser, isTrue);
      for (var i = 1; i < r.turns.length; i++) {
        expect(r.turns[i].isUser, r.turns[i - 1].isUser ? isFalse : isTrue);
      }
    });

    test('"Gợi ý câu tiếp"/"Kết thúc & nhận xét" gửi như tin người dùng bình thường', () async {
      final repo = t.container.read(chatRepositoryProvider);
      final id = await createKaiwaSession(repo, kaiwaScenarioById('konbini')!);
      t.container.listen(chatControllerProvider(id), (_, _) {});
      final ctl = t.container.read(chatControllerProvider(id).notifier);
      t.llm.enqueue([const ChatText('- ください'), const ChatFinish('STOP')]);
      await ctl.send(kaiwaHintRequest);
      t.llm.enqueue([const ChatText('Nhận xét'), const ChatFinish('STOP')]);
      await ctl.send(kaiwaFinishRequest);
      final users = (await repo.messages(id)).where((m) => m.role == ChatRole.user).map((m) => m.content).toList();
      expect(users, [kaiwaHintRequest, kaiwaFinishRequest]);
      expect(t.llm.requests.last.turns.last.text, kaiwaFinishRequest);
      expect(await t.env.progress.select(t.env.progress.srsCards).get(), isEmpty);
    });

    test('ngữ cảnh Kaiwa: attached là kịch bản (chữ), không có id/uid nội bộ', () async {
      final prompt = await t.container
          .read(chatContextLoaderProvider)
          .systemPrompt(mode: ChatMode.kaiwa, contextUid: 'kaiwa:doctor', sendContext: false);
      expect(prompt, contains('"type":"kaiwa_scenario"'));
      expect(prompt, contains('"level":"N4"'));
      expect(prompt, isNot(contains('kaiwa:doctor')));
    });
  });
}
