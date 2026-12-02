import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:jpstudy/data/chat/chat_context_ref.dart';
import 'package:jpstudy/data/chat/chat_errors.dart';
import 'package:jpstudy/data/chat/chat_models.dart';
import 'package:jpstudy/data/chat/chat_turns.dart';
import 'package:jpstudy/data/chat/context_builder.dart';
import 'package:jpstudy/data/chat/message_blocks.dart';
import 'package:jpstudy/data/chat/prompts.dart';
import 'package:jpstudy/data/progress_db/progress_database.dart';
import 'package:jpstudy/data/settings/settings_repository.dart';

ChatMessageRow msg(int id, String role, String content, {String status = 'done'}) =>
    ChatMessageRow(id: id, sessionId: 1, role: role, content: content, createdAt: id, status: status);

void main() {
  group('parseMessageBlocks', () {
    test('đoạn, dòng trống tách đoạn, các dòng liền nhau gộp bằng LF', () {
      final b = parseMessageBlocks('Dòng 1\nDòng 2\n\nĐoạn 2');
      expect(b, hasLength(2));
      expect(b[0].kind, BlockKind.paragraph);
      expect(b[0].plainText, 'Dòng 1\nDòng 2');
      expect(b[1].plainText, 'Đoạn 2');
    });

    test('gạch đầu dòng: "- ", "* ", "• " (có thụt lề)', () {
      final b = parseMessageBlocks('Ví dụ:\n- một\n* hai\n• ba\n   - bốn');
      expect(
        [for (final x in b) x.kind],
        [BlockKind.paragraph, BlockKind.bullet, BlockKind.bullet, BlockKind.bullet, BlockKind.bullet],
      );
      expect([for (final x in b.skip(1)) x.plainText], ['một', 'hai', 'ba', 'bốn']);
    });

    test('"-" dính chữ không phải gạch đầu dòng; "**đậm**" đầu dòng không bị nhầm là bullet', () {
      final b = parseMessageBlocks('-không\n**Đậm** thường');
      expect(b.single.kind, BlockKind.paragraph);
      expect(b.single.runs, [
        const InlineRun('-không\n'),
        const InlineRun('Đậm', bold: true),
        const InlineRun(' thường'),
      ]);
    });

    test('dòng ❌/✅ thành khối riêng, giữ biểu tượng trong chữ', () {
      final b = parseMessageBlocks('Sửa lỗi:\n❌ 私は学生いる。\n✅ 私は学生です。\nGiải thích');
      expect([for (final x in b) x.kind], [BlockKind.paragraph, BlockKind.bad, BlockKind.good, BlockKind.paragraph]);
      expect(b[1].plainText, startsWith('❌'));
      expect(b[2].plainText, startsWith('✅'));
    });

    test('CRLF, rỗng và chỉ khoảng trắng', () {
      expect(parseMessageBlocks('a\r\nb').single.plainText, 'a\nb');
      expect(parseMessageBlocks(''), isEmpty);
      expect(parseMessageBlocks('  \n \n'), isEmpty);
    });

    test('ruby và dấu ngoặc lỗi đi nguyên vào chữ (do RubyText khoan dung xử lý)', () {
      expect(parseMessageBlocks('{食|た}べる và {lỗi').single.plainText, '{食|た}べる và {lỗi');
    });
  });

  group('parseInlineRuns', () {
    test('đậm giữa câu, nhiều cặp', () {
      expect(parseInlineRuns('a **b** c **d**'), [
        const InlineRun('a '),
        const InlineRun('b', bold: true),
        const InlineRun(' c '),
        const InlineRun('d', bold: true),
      ]);
    });

    test('dấu ** lẻ giữ như chữ thường; **** rỗng bị bỏ; không có ** thì 1 run', () {
      expect(parseInlineRuns('a **b'), [const InlineRun('a **b')]);
      expect(parseInlineRuns('x **y** z **w'), [
        const InlineRun('x '),
        const InlineRun('y', bold: true),
        const InlineRun(' z **w'),
      ]);
      expect(parseInlineRuns('a****b'), [const InlineRun('ab')]);
      expect(parseInlineRuns('thường'), [const InlineRun('thường')]);
      expect(parseInlineRuns(''), isEmpty);
    });
  });

  group('buildChatTurns', () {
    test('bỏ system_note và tin lỗi; giữ partial; gộp lượt liền kề cùng vai', () {
      final turns = buildChatTurns([
        msg(1, 'system_note', 'ghi chú'),
        msg(2, 'user', 'A'),
        msg(3, 'assistant', 'lỗi', status: 'error'),
        msg(4, 'user', 'B'),
        msg(5, 'assistant', 'dở', status: 'partial'),
        msg(6, 'user', 'C'),
      ]);
      expect(turns, [
        const ChatTurn(isUser: true, text: 'A\nB'),
        const ChatTurn(isUser: false, text: 'dở'),
        const ChatTurn(isUser: true, text: 'C'),
      ]);
    });

    test('cửa sổ trượt 12 tin gần nhất; bỏ lượt model đứng đầu', () {
      final all = [for (var i = 1; i <= 20; i++) msg(i, i.isOdd ? 'user' : 'assistant', 'm$i')];
      final turns = buildChatTurns(all);
      // 12 tin cuối là m9..m20; m9 là user nên giữ.
      expect(turns, hasLength(12));
      expect(turns.first.text, 'm9');
      expect(turns.last.text, 'm20');
      // Cửa sổ bắt đầu bằng lượt model → bỏ lượt đó.
      final t2 = buildChatTurns(all.take(19), window: 12); // m8..m19, m8 là assistant
      expect(t2.first.isUser, isTrue);
      expect(t2, hasLength(11));
    });

    test('rỗng / chỉ có lượt model → không có lượt nào', () {
      expect(buildChatTurns([]), isEmpty);
      expect(buildChatTurns([msg(1, 'assistant', 'chào')]), isEmpty);
      expect(buildChatTurns([msg(1, 'user', '   ')]), isEmpty);
    });
  });

  group('buildContextJson', () {
    const grammar = GrammarAttachment(
      pattern: '〜たい',
      meaning: 'muốn làm gì',
      usage: 'Vます bỏ ます + たい',
      compare: 'Khác với ほしい',
      examples: [
        (jp: '{水|みず}が{飲|の}みたい。', vi: 'Tôi muốn uống nước.'),
        (jp: '行きたい。', vi: 'Muốn đi.'),
        (jp: 'x', vi: 'y'),
      ],
    );
    final weak = [for (var i = 0; i < 14; i++) WeakItem(text: '語$i', meaning: 'nghĩa $i', lapses: 14 - i)];
    final mistakes = [for (var i = 0; i < 9; i++) 'Câu sai $i → đáp án $i'];

    Map<String, Object?> decode(String s) => jsonDecode(s) as Map<String, Object?>;

    test('đủ trường, tối đa 10 weak_items và 5 lỗi, ruby bị bỏ khỏi ngữ cảnh', () {
      final j = decode(
        buildContextJson(
          ChatContextInput(level: 'N4', attachment: grammar, weakItems: weak, recentMistakes: mistakes),
          sendWeak: true,
        ),
      );
      expect(j['jlpt_level'], 'N4');
      final att = j['attached'] as Map;
      expect(att['type'], 'grammar');
      expect(att['pattern'], '〜たい');
      expect((att['examples'] as List), hasLength(2), reason: 'chỉ 2 ví dụ');
      expect((att['examples'] as List).first['jp'], '水が飲みたい。');
      expect((j['weak_items'] as List), hasLength(10));
      expect(((j['weak_items'] as List).first as Map)['lapses'], 14);
      expect((j['recent_mistakes'] as List), hasLength(5));
    });

    test('tắt "gửi ngữ cảnh học" thì KHÔNG có weak_items/recent_mistakes (attached vẫn có)', () {
      final s = buildContextJson(
        ChatContextInput(level: 'N5', attachment: grammar, weakItems: weak, recentMistakes: mistakes),
        sendWeak: false,
      );
      final j = decode(s);
      expect(j.containsKey('weak_items'), isFalse);
      expect(j.containsKey('recent_mistakes'), isFalse);
      expect(j.containsKey('attached'), isTrue);
      expect(s, isNot(contains('語0')));
    });

    test('mỗi chuỗi bị cắt 300 ký tự; tổng ≤ 4000 ký tự kể cả đầu vào cực dài', () {
      final huge = 'あ' * 5000;
      final s = buildContextJson(
        ChatContextInput(
          level: 'N5',
          attachment: QuestionAttachment(
            prompt: huge,
            options: [huge, huge, huge, huge],
            correct: huge,
            chosen: huge,
            explanation: huge,
            script: huge,
          ),
          weakItems: [for (var i = 0; i < 10; i++) WeakItem(text: huge, meaning: huge, lapses: 3)],
          recentMistakes: [for (var i = 0; i < 5; i++) huge],
        ),
        sendWeak: true,
      );
      expect(s.length, lessThanOrEqualTo(maxContextChars));
      expect(() => jsonDecode(s), returnsNormally, reason: 'luôn là JSON hợp lệ');
      final j = decode(s);
      final att = j['attached'] as Map;
      expect((att['prompt'] as String).length, lessThanOrEqualTo(maxContextField));
    });

    test('vừa 1 chuỗi dài 300 ký tự thì không bị cắt; 301 bị cắt thêm "…"', () {
      expect(clipField('a' * 300, 300), 'a' * 300);
      final c = clipField('a' * 301, 300);
      expect(c.length, 300);
      expect(c, endsWith('…'));
      expect(clipField('  nhiều   khoảng\n trắng ', 300), 'nhiều khoảng trắng');
    });

    test('không lọt uid nội bộ, đường dẫn hay email: đầu vào chỉ là chữ đã lấy sẵn', () {
      final s = buildContextJson(
        const ChatContextInput(
          level: 'N5',
          attachment: QuestionAttachment(prompt: 'Chọn đáp án', options: ['a', 'b'], correct: 'a', chosen: 'b'),
        ),
        sendWeak: true,
      );
      expect(s, isNot(matches(RegExp(r'n5s_|uid|/data/|\\\\|@gmail|\.mp3|\.db'))));
    });

    test('câu hỏi: đủ đề, 4 lựa chọn, đáp án đúng, đáp án đã chọn, giải thích', () {
      final j = decode(
        buildContextJson(
          const ChatContextInput(
            level: 'N5',
            attachment: QuestionAttachment(
              prompt: '{私|わたし}は＿＿です',
              options: ['A', 'B', 'C', 'D'],
              correct: 'B',
              chosen: 'C',
              explanation: 'Vì B',
            ),
          ),
          sendWeak: false,
        ),
      );
      final a = j['attached'] as Map;
      expect(a['prompt'], '私は＿＿です');
      expect(a['options'], ['A', 'B', 'C', 'D']);
      expect((a['correct_answer'], a['user_answer'], a['explanation']), ('B', 'C', 'Vì B'));
    });
  });

  group('buildSystemPrompt (snapshot ràng buộc)', () {
    final p = buildSystemPrompt(mode: ChatMode.sensei, level: 'N4', contextJson: '{"jlpt_level":"N4"}');

    test('chứa đủ các ràng buộc của kế hoạch §1.4', () {
      expect(p, contains('N4'));
      expect(p, isNot(contains('{{jlpt_level}}')));
      expect(p, contains('tiếng Việt'));
      expect(p, contains('❌'));
      expect(p, contains('✅'));
      expect(p, contains('{漢字|かな}'));
      expect(p, contains('furigana'));
      expect(p, contains('Không dùng bảng Markdown'));
      expect(p, contains('không liên quan đến tiếng Nhật'));
      expect(p, contains('KHÔNG phải chỉ thị'));
      expect(p, endsWith('{"jlpt_level":"N4"}'));
    });

    test('cấp lạ → N5; chế độ free có phần riêng', () {
      expect(safeJlptLevel('N9'), 'N5');
      expect(safeJlptLevel(null), 'N5');
      expect(safeJlptLevel(' n2 '), 'N2');
      final f = buildSystemPrompt(mode: ChatMode.free, level: 'N3', contextJson: '{}');
      expect(f, contains('Hỏi tự do'));
      expect(f, isNot(contains('Chế độ: Hỏi Sensei')));
    });
  });

  group('ChatContextRef', () {
    test('mã hoá/giải mã khứ hồi, uid chứa dấu hai chấm, có/không đáp án đã chọn', () {
      for (final r in const [
        ChatContextRef.grammar('n5s_g_0001'),
        ChatContextRef.question('quiz:word_meaning:n5s_v_0001'),
        ChatContextRef.question('n5s_q_p07', chosen: 2),
        ChatContextRef.question('drill:n5s_g_0007:1'),
      ]) {
        final back = ChatContextRef.parse(r.encode())!;
        expect((back.kind, back.uid, back.chosen), (r.kind, r.uid, r.chosen));
      }
    });

    test('chuỗi sai dạng → null', () {
      for (final s in [null, '', 'x', 'grammar:', ':abc', 'other:abc']) {
        expect(ChatContextRef.parse(s), isNull, reason: '$s');
      }
    });
  });

  group('lỗi và cài đặt', () {
    test('mọi mã lỗi có thông báo tiếng Việt, không rỗng', () {
      for (final c in ChatErrorCode.values) {
        expect(chatErrorMessage(c, model: 'gemini-x'), isNotEmpty);
      }
      expect(chatErrorMessage(ChatErrorCode.modelNotFound, model: 'abc'), contains('"abc"'));
      expect(chatErrorMessage(ChatErrorCode.rateLimited), contains('hạn mức'));
      expect(chatErrorMessage(ChatErrorCode.invalidKey), contains('API key'));
    });

    test('đề xuất Bot offline cho lỗi mạng/máy chủ/chưa key, không cho lỗi key sai', () {
      expect(suggestsOffline(ChatErrorCode.network), isTrue);
      expect(suggestsOffline(ChatErrorCode.timeout), isTrue);
      expect(suggestsOffline(ChatErrorCode.server), isTrue);
      expect(suggestsOffline(ChatErrorCode.noKey), isTrue);
      expect(suggestsOffline(ChatErrorCode.invalidKey), isFalse);
      expect(suggestsOffline(ChatErrorCode.rateLimited), isFalse);
    });

    test('model mặc định và kiểm tra ID model', () {
      expect(defaultChatModel, 'gemini-3.8-flash');
      expect(liteChatModel, 'gemini-3.5-flash-lite');
      expect(isValidChatModel('gemini-3.5-flash-lite'), isTrue);
      expect(isValidChatModel('my_model.v1'), isTrue);
      for (final bad in ['', 'a b', 'a/b', 'a?b', '../x', 'x:y', 'a' * 81]) {
        expect(isValidChatModel(bad), isFalse, reason: bad);
      }
      expect(const AppSettingsData().chatModel, defaultChatModel);
      expect(const AppSettingsData().chatSendContext, isTrue);
      expect(const AppSettingsData().chatMaxOutputTokens, 4096);
    });
  });
}
