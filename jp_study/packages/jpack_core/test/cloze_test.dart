import 'package:jpack_core/jpack_core.dart';
import 'package:test/test.dart';

void main() {
  ClozeResult? c(String s, String target, {String? reading, String? pos}) =>
      makeCloze(s, target: target, reading: reading, pos: pos);

  void expectCloze(ClozeResult? r, String before, String answer, String after) {
    expect(r, isNotNull);
    expect((r!.before, r.answer, r.after), (before, answer, after));
  }

  group('makeCloze - khớp đúng chữ', () {
    test('kanji thuần có ruby', () {
      expectCloze(c('{私|わたし}は{学生|がくせい}です。', '学生'), '{私|わたし}は', '{学生|がくせい}', 'です。');
    });

    test('kana thuần', () {
      expectCloze(c('パンと{牛乳|ぎゅうにゅう}をください。', 'パン'), '', 'パン', 'と{牛乳|ぎゅうにゅう}をください。');
    });

    test('từ có okurigana giữ ruby ở phần còn lại: ご飯', () {
      expectCloze(c('{朝|あさ}ご{飯|はん}を{食|た}べます。', 'ご飯'), '{朝|あさ}', 'ご{飯|はん}', 'を{食|た}べます。');
    });

    test('từ xuất hiện 2 lần → che lần đầu', () {
      expectCloze(c('{水|みず}と{水|みず}です。', '水'), '', '{水|みず}', 'と{水|みず}です。');
    });

    test('đáp án giữ ruby, có answerText/answerReading/full', () {
      final r = c('{私|わたし}は{学生|がくせい}です。', '学生')!;
      expect(r.answerText, '学生');
      expect(r.answerReading, 'がくせい');
      expect(r.full, '{私|わたし}は{学生|がくせい}です。');
    });
  });

  group('makeCloze - động từ / tính từ đã chia', () {
    test('ichidan ます: 食べる trong {朝|あさ}ごはんを{食|た}べます', () {
      expectCloze(c('{朝|あさ}ごはんを{食|た}べます。', '食べる', pos: 'Động từ nhóm II'), '{朝|あさ}ごはんを', '{食|た}べます', '。');
    });

    test('ichidan: 見る → {見|み}ました, không che か ở sau', () {
      expectCloze(c('{見|み}ましたか。', '見る', pos: 'Động từ nhóm II'), '', '{見|み}ました', 'か。');
    });

    test('godan thể ます: 飲む → {飲|の}みます', () {
      expectCloze(c('{牛乳|ぎゅうにゅう}を{飲|の}みます。', '飲む', pos: 'Động từ nhóm I'), '{牛乳|ぎゅうにゅう}を', '{飲|の}みます', '。');
    });

    test('godan thể て (âm tiện ん): 飲んでください → che 飲んで', () {
      expectCloze(c('{水|みず}を{飲|の}んでください。', '飲む', pos: 'Động từ nhóm I'), '{水|みず}を', '{飲|の}んで', 'ください。');
    });

    test('godan thể て (く → いて): 書いて; 行く → 行った', () {
      expectCloze(c('{名前|なまえ}を{書|か}いてください。', '書く', pos: 'Động từ nhóm I'), '{名前|なまえ}を', '{書|か}いて', 'ください。');
      expectCloze(c('{学校|がっこう}へ{行|い}った。', '行く', pos: 'Động từ nhóm I'), '{学校|がっこう}へ', '{行|い}った', '。');
    });

    test('godan thể ない và thể từ điển trong câu', () {
      expectCloze(c('{本|ほん}を{読|よ}まない。', '読む', pos: 'Động từ nhóm I'), '{本|ほん}を', '{読|よ}まない', '。');
      expectCloze(c('{本|ほん}を{読|よ}む。', '読む', pos: 'Động từ nhóm I'), '{本|ほん}を', '{読|よ}む', '。');
    });

    test('nhóm III: 来る → {来|き}ます; 勉強する → {勉強|べんきょう}します', () {
      expectCloze(c('{友達|ともだち}が{来|き}ます。', '来る', pos: 'Động từ nhóm III'), '{友達|ともだち}が', '{来|き}ます', '。');
      expectCloze(c('{九時|くじ}から{勉強|べんきょう}します。', '勉強する', pos: 'Động từ nhóm III'), '{九時|くじ}から', '{勉強|べんきょう}します', '。');
    });

    test('tính từ -i: 大きい → {大|おお}きいです / {大|おお}きくない', () {
      expectCloze(c('この{犬|いぬ}は{大|おお}きいです。', '大きい', pos: 'Tính từ -i'), 'この{犬|いぬ}は', '{大|おお}きい', 'です。');
      expectCloze(c('{大|おお}きくないです。', '大きい', pos: 'Tính từ -i'), '', '{大|おお}きくない', 'です。');
    });

    test('không có pos → không đoán chia thể', () {
      expect(c('{朝|あさ}ごはんを{食|た}べます。', '食べる'), isNull);
    });
  });

  group('makeCloze - theo cách đọc và ca không khớp', () {
    test('câu viết toàn kana, khớp theo reading', () {
      expectCloze(c('きょうはあめです。', '今日', reading: 'きょう'), '', 'きょう', 'はあめです。');
    });

    test('reading katakana so với hiragana', () {
      expectCloze(c('これはぱんです。', 'パン', reading: 'パン'), 'これは', 'ぱん', 'です。');
    });

    test('động từ viết kana: khớp theo gốc đọc', () {
      expectCloze(c('あさごはんをたべます。', '食べる', reading: 'たべる', pos: 'Động từ nhóm II'), 'あさごはんを', 'たべます', '。');
    });

    test('ruby vắt qua ranh giới: 生 trong {先生|せんせい} không được cắt đôi', () {
      expect(c('{先生|せんせい}です。', '生', reading: 'せい'), isNull);
      expect(c('{日曜日|にちようび}です。', '日'), isNull);
    });

    test('không có từ trong câu / chuỗi ruby sai / target rỗng → null', () {
      expect(c('{私|わたし}は{学生|がくせい}です。', '先生'), isNull);
      expect(c('{私|わたし は学生です。', '学生'), isNull);
      expect(c('これはペンです。', ''), isNull);
      expect(c('', '学生'), isNull);
    });

    test('gốc kana quá ngắn (ある → あ) không khớp bừa', () {
      expect(c('{私|わたし}はあそこにいます。', 'ある', pos: 'Động từ nhóm I'), isNull);
    });
  });
}
