import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:jpstudy/app/m12_providers.dart';
import 'package:jpstudy/app/providers.dart';
import 'package:jpstudy/data/chat/chat_context_ref.dart';
import 'package:jpstudy/data/chat/chat_controller.dart';
import 'package:jpstudy/data/chat/chat_errors.dart';
import 'package:jpstudy/data/chat/chat_models.dart';
import 'package:jpstudy/data/progress_db/progress_database.dart';

import 'chat_test_support.dart';

/// Key giả trong test; mọi kiểm tra "không lộ key" dùng chuỗi này.
const _key = 'AIzaSyFAKE-test-key-0000';

void main() {
  late ChatTestEnv t;
  setUp(() => t = ChatTestEnv.create(apiKey: _key));
  tearDown(() => t.dispose());

  Future<int> newSession({String mode = ChatMode.free, String title = 'Hỏi tự do', String? ctx}) =>
      t.container.read(chatRepositoryProvider).createSession(mode: mode, title: title, contextUid: ctx);

  ChatSessionController ctl(int id) {
    t.container.listen(chatControllerProvider(id), (_, _) {}); // giữ provider autoDispose sống
    return t.container.read(chatControllerProvider(id).notifier);
  }

  Future<List<ChatMessageRow>> rows(int id) => t.container.read(chatRepositoryProvider).messages(id);

  test('stream: chữ đến từng mảnh hiện trong state, DB CHỈ ghi tin trả lời 1 lần khi kết thúc', () async {
    final id = await newSession();
    final live = t.llm.enqueueLive();
    final c = ctl(id);
    final sending = c.send('Xin chào');
    await pumpEventQueue();
    expect(t.container.read(chatControllerProvider(id)).streaming, isTrue);

    live.add(const ChatText('Chào '));
    await pumpEventQueue();
    expect(t.container.read(chatControllerProvider(id)).streamingText, 'Chào ');
    live.add(const ChatText('bạn!'));
    await pumpEventQueue();
    expect(t.container.read(chatControllerProvider(id)).streamingText, 'Chào bạn!');
    // Đang stream: DB mới chỉ có tin của người dùng (không ghi mỗi token).
    expect((await rows(id)).map((m) => m.role), ['user']);

    live.add(const ChatFinish('STOP'));
    await live.close();
    await sending;
    final all = await rows(id);
    expect(
      [for (final m in all) (m.role, m.content, m.status)],
      [('user', 'Xin chào', 'done'), ('assistant', 'Chào bạn!', 'done')],
    );
    final s = t.container.read(chatControllerProvider(id));
    expect((s.streaming, s.streamingText, s.lastError), (false, '', null));
    expect(t.container.read(chatNetworkFailedProvider), isFalse);
  });

  test('yêu cầu gửi đi: model/token từ cài đặt, system prompt có ngữ cảnh, KHÔNG có key, lịch sử đúng', () async {
    final id = await newSession();
    t.llm.enqueue([const ChatText('a'), const ChatFinish('STOP')]);
    await ctl(id).send('Câu 1');
    t.llm.enqueue([const ChatText('b'), const ChatFinish('STOP')]);
    await ctl(id).send('Câu 2');

    expect(t.llm.requests, hasLength(2));
    final r = t.llm.requests.last;
    expect(r.model, 'gemini-3.8-flash');
    expect(r.maxOutputTokens, 4096);
    expect([for (final x in r.turns) (x.isUser, x.text)], [(true, 'Câu 1'), (false, 'a'), (true, 'Câu 2')]);
    expect(r.systemPrompt, contains('Ngữ cảnh học (JSON)'));
    expect(r.systemPrompt, contains('"jlpt_level":"N5"'));
    expect(r.systemPrompt, isNot(contains(_key)));
    for (final x in r.turns) {
      expect(x.text, isNot(contains(_key)));
    }
  });

  test('phiên Hỏi Sensei: ngữ cảnh gồm mẫu ngữ pháp đính kèm + thẻ hay quên; không lọt uid nội bộ', () async {
    await t.env.importer.install(await t.env.buildSample());
    final grammar = (await t.env.content.select(t.env.content.grammars).get()).first;
    final vocab = (await t.env.content.select(t.env.content.vocabs).get()).first;
    // Thẻ hay quên: lapses = 3.
    await t.env.progress.customStatement(
      "INSERT INTO srs_cards (item_uid, item_type, lapses, due_at, created_at) VALUES ('${vocab.uid}','vocab',3,1,1)",
    );
    final id = await newSession(
      mode: ChatMode.sensei,
      title: 'Hỏi về',
      ctx: ChatContextRef.grammar(grammar.uid).encode(),
    );
    t.llm.enqueue([const ChatText('ok'), const ChatFinish('STOP')]);
    await ctl(id).send('Giải thích lại dễ hơn');

    final prompt = t.llm.requests.single.systemPrompt;
    final json = jsonDecode(prompt.substring(prompt.indexOf('{"jlpt_level"'))) as Map<String, Object?>;
    final attached = json['attached'] as Map;
    expect(attached['type'], 'grammar');
    expect(attached['pattern'], grammar.pattern);
    expect(attached['meaning'], grammar.meaningVi);
    final weak = json['weak_items'] as List;
    expect(weak.single, {'item': vocab.word, 'meaning': vocab.meaningVi, 'lapses': 3});
    expect(prompt, isNot(contains(grammar.uid)), reason: 'uid nội bộ không được gửi đi');
    expect(prompt, isNot(contains(vocab.uid)));
    expect(prompt, isNot(contains('personal_notes')));
  });

  test('tắt "gửi ngữ cảnh học": không có weak_items dù có thẻ hay quên', () async {
    await t.env.importer.install(await t.env.buildSample());
    final vocab = (await t.env.content.select(t.env.content.vocabs).get()).first;
    await t.env.progress.customStatement(
      "INSERT INTO srs_cards (item_uid, item_type, lapses, due_at, created_at) VALUES ('${vocab.uid}','vocab',5,1,1)",
    );
    await t.container.read(settingsProvider.notifier).setChatSendContext(false);
    final id = await newSession();
    t.llm.enqueue([const ChatText('ok'), const ChatFinish('STOP')]);
    await ctl(id).send('Hi');
    final prompt = t.llm.requests.single.systemPrompt;
    expect(prompt, isNot(contains('weak_items')));
    expect(prompt, isNot(contains(vocab.word)));
  });

  test('Dừng: huỷ request, giữ phần đã nhận với status partial', () async {
    final id = await newSession();
    final live = t.llm.enqueueLive();
    final c = ctl(id);
    final sending = c.send('Hỏi dài');
    await pumpEventQueue();
    live.add(const ChatText('Mới nhận được '));
    await pumpEventQueue();
    await c.stop();
    await sending;
    expect(live.hasListener, isFalse, reason: 'subscription đã bị huỷ');
    final all = await rows(id);
    expect((all.last.role, all.last.content, all.last.status), ('assistant', 'Mới nhận được ', 'partial'));
    expect(t.container.read(chatControllerProvider(id)).streaming, isFalse);
  });

  test('Dừng khi chưa nhận chữ nào: không ghi tin rỗng', () async {
    final id = await newSession();
    t.llm.enqueueLive();
    final c = ctl(id);
    final sending = c.send('x');
    await pumpEventQueue();
    await c.stop();
    await sending;
    expect((await rows(id)).map((m) => m.role), ['user']);
  });

  test('mất mạng: lưu tin error tiếng Việt + system_note, bật cờ network; Thử lại thành công thì bỏ tin lỗi', () async {
    final id = await newSession();
    t.llm.enqueue([const ChatError(ChatErrorCode.network)]);
    final c = ctl(id);
    await c.send('Hỏi');
    var all = await rows(id);
    expect(
      [for (final m in all) (m.role, m.status)],
      [('user', 'done'), ('assistant', 'error'), ('system_note', 'done')],
    );
    expect(all[1].content, chatErrorMessage(ChatErrorCode.network));
    expect(t.container.read(chatNetworkFailedProvider), isTrue);
    expect(t.container.read(chatControllerProvider(id)).lastError, ChatErrorCode.network);

    t.llm.enqueue([const ChatText('Được rồi'), const ChatFinish('STOP')]);
    await c.retry();
    all = await rows(id);
    expect([for (final m in all) (m.role, m.content)], [('user', 'Hỏi'), ('assistant', 'Được rồi')]);
    expect(t.container.read(chatNetworkFailedProvider), isFalse);
    // Lần gửi lại KHÔNG chứa tin lỗi hay ghi chú hệ thống.
    expect([for (final x in t.llm.requests.last.turns) x.text], ['Hỏi']);
  });

  test('stream đứt giữa chừng: giữ phần đã nhận (partial); Thử lại thay thế bằng bản đầy đủ', () async {
    final id = await newSession();
    t.llm.enqueue([const ChatText('Nửa chừng'), const ChatError(ChatErrorCode.timeout)]);
    final c = ctl(id);
    await c.send('Hỏi');
    var all = await rows(id);
    expect((all[1].content, all[1].status), ('Nửa chừng', 'partial'));
    expect(all.last.role, 'system_note');

    t.llm.enqueue([const ChatText('Đầy đủ'), const ChatFinish('STOP')]);
    await c.retry();
    all = await rows(id);
    expect(
      [for (final m in all) (m.role, m.content, m.status)],
      [('user', 'Hỏi', 'done'), ('assistant', 'Đầy đủ', 'done')],
    );
  });

  test('model chính quá tải → system_note báo đã chuyển model, rồi câu trả lời bình thường', () async {
    final id = await newSession();
    t.llm.enqueue([const ChatFallback('gemini-3.5-flash-lite'), const ChatText('OK.'), const ChatFinish('STOP')]);
    await ctl(id).send('Hỏi');
    final all = await rows(id);
    expect([for (final m in all) m.role], ['user', 'system_note', 'assistant']);
    expect(all[1].content, chatFallbackNote('gemini-3.8-flash', 'gemini-3.5-flash-lite'));
    expect((all[2].content, all[2].status), ('OK.', 'done'));
  });

  test('MAX_TOKENS: giữ phần đã nhận ở partial + ghi chú bị cắt; Thử lại thay bằng bản đầy đủ', () async {
    final id = await newSession();
    t.llm.enqueue([const ChatText('Giải thích dài…'), const ChatFinish('MAX_TOKENS')]);
    final c = ctl(id);
    await c.send('Hỏi');
    var all = await rows(id);
    expect((all[1].content, all[1].status), ('Giải thích dài…', 'partial'));
    expect((all.last.role, all.last.content), ('system_note', chatTruncatedNote));
    expect(t.container.read(chatNetworkFailedProvider), isFalse);

    t.llm.enqueue([const ChatText('Đầy đủ'), const ChatFinish('STOP')]);
    await c.retry();
    all = await rows(id);
    expect([for (final m in all) (m.role, m.status)], [('user', 'done'), ('assistant', 'done')]);
  });

  test('bị chặn (SAFETY): thông báo "Sensei không trả lời được câu này", không đề xuất offline', () async {
    final id = await newSession();
    t.llm.enqueue([const ChatBlocked('SAFETY')]);
    await ctl(id).send('x');
    final last = (await rows(id)).last;
    expect((last.content, last.status), (chatBlockedMessage, 'error'));
    expect(t.container.read(chatNetworkFailedProvider), isFalse);
  });

  test('lỗi key / hạn mức: thông báo đúng bảng §1.5, không bật cờ mất mạng', () async {
    for (final code in [ChatErrorCode.invalidKey, ChatErrorCode.rateLimited, ChatErrorCode.modelNotFound]) {
      final id = await newSession();
      t.llm.enqueue([ChatError(code)]);
      await ctl(id).send('x');
      final last = (await rows(id)).last;
      expect(last.status, 'error');
      expect(last.content, chatErrorMessage(code, model: 'gemini-3.8-flash'), reason: '$code');
      expect(t.container.read(chatNetworkFailedProvider), isFalse);
      expect((await rows(id)).where((m) => m.role == 'system_note'), isEmpty);
    }
  });

  test('chưa có key: tin lỗi noKey và bật cờ để đề xuất Bot offline', () async {
    final id = await newSession();
    t.llm.enqueue([const ChatError(ChatErrorCode.noKey)]);
    await ctl(id).send('x');
    expect((await rows(id)).last.content, chatErrorMessage(ChatErrorCode.noKey));
    expect(t.container.read(chatNetworkFailedProvider), isTrue);
  });

  test('stream kết thúc nhưng rỗng chữ → báo lỗi dữ liệu, không ghi bong bóng trống', () async {
    final id = await newSession();
    t.llm.enqueue([const ChatFinish('STOP')]);
    await ctl(id).send('x');
    final last = (await rows(id)).last;
    expect((last.status, last.content), ('error', chatErrorMessage(ChatErrorCode.badResponse)));
  });

  test('phiên free: tên phiên lấy từ câu hỏi đầu tiên; gửi khi đang stream bị bỏ qua', () async {
    final id = await newSession();
    final live = t.llm.enqueueLive();
    final c = ctl(id);
    final first = c.send('Phân biệt は và が giúp mình');
    await pumpEventQueue();
    await c.send('câu thứ hai');
    expect((await rows(id)).where((m) => m.role == 'user'), hasLength(1));
    live.add(const ChatFinish('STOP'));
    live.add(const ChatText('zzz'));
    await live.close();
    await first;
    expect((await t.container.read(chatRepositoryProvider).session(id))!.title, 'Phân biệt は và が giúp mình');
  });

  test('chat KHÔNG ghi srs_cards / review_logs / mistake_bank', () async {
    await t.env.importer.install(await t.env.buildSample());
    final before = (
      await t.env.progress.select(t.env.progress.srsCards).get(),
      await t.env.progress.select(t.env.progress.reviewLogs).get(),
      await t.env.progress.select(t.env.progress.mistakeBank).get(),
    );
    final id = await newSession();
    t.llm.enqueue([const ChatText('ok'), const ChatFinish('STOP')]);
    await ctl(id).send('Hi');
    t.llm.enqueue([const ChatError(ChatErrorCode.network)]);
    await ctl(id).send('Lỗi');
    expect(await t.env.progress.select(t.env.progress.srsCards).get(), before.$1);
    expect(await t.env.progress.select(t.env.progress.reviewLogs).get(), before.$2);
    expect(await t.env.progress.select(t.env.progress.mistakeBank).get(), before.$3);
  });

  test('văn bản AI chứa "lệnh" chỉ được lưu như chữ, không thực thi gì (ruby lỗi, HTML, đường dẫn)', () async {
    final id = await newSession();
    const evil = '{漢|}<script>alert(1)</script> /data/user/0/x.db DROP TABLE srs_cards; **x';
    t.llm.enqueue([const ChatText(evil), const ChatFinish('STOP')]);
    await ctl(id).send('x');
    expect((await rows(id)).last.content, evil);
    expect(await t.env.progress.countSrsCards(), 0);
    expect(() => t.env.progress.select(t.env.progress.srsCards).get(), returnsNormally);
  });
}
