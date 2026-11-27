import 'dart:convert';
import 'dart:io';

import 'package:jpack_core/jpack_core.dart';
import 'package:test/test.dart';

typedef _Case = (String word, WordClass cls, ConjForm form, String expected);

const _g = WordClass.godan, _i = WordClass.ichidan, _s = WordClass.suru, _k = WordClass.kuru;
const _ai = WordClass.adjI, _an = WordClass.adjNa;

/// Bảng ca chuẩn: mỗi nhóm × mỗi thể + ngoại lệ.
final _cases = <_Case>[
  // Nhóm I: mọi hàng đuôi.
  ('飲む', _g, ConjForm.masu, '飲みます'),
  ('飲む', _g, ConjForm.masuNeg, '飲みません'),
  ('飲む', _g, ConjForm.te, '飲んで'),
  ('飲む', _g, ConjForm.ta, '飲んだ'),
  ('飲む', _g, ConjForm.nai, '飲まない'),
  ('飲む', _g, ConjForm.potential, '飲める'),
  ('飲む', _g, ConjForm.volitional, '飲もう'),
  ('飲む', _g, ConjForm.ba, '飲めば'),
  ('飲む', _g, ConjForm.passive, '飲まれる'),
  ('飲む', _g, ConjForm.causative, '飲ませる'),
  ('書く', _g, ConjForm.te, '書いて'),
  ('書く', _g, ConjForm.ta, '書いた'),
  ('書く', _g, ConjForm.nai, '書かない'),
  ('泳ぐ', _g, ConjForm.te, '泳いで'),
  ('泳ぐ', _g, ConjForm.ta, '泳いだ'),
  ('話す', _g, ConjForm.te, '話して'),
  ('話す', _g, ConjForm.potential, '話せる'),
  ('待つ', _g, ConjForm.te, '待って'),
  ('待つ', _g, ConjForm.nai, '待たない'),
  ('死ぬ', _g, ConjForm.te, '死んで'),
  ('死ぬ', _g, ConjForm.volitional, '死のう'),
  ('遊ぶ', _g, ConjForm.te, '遊んで'),
  ('遊ぶ', _g, ConjForm.ba, '遊べば'),
  ('買う', _g, ConjForm.te, '買って'),
  ('買う', _g, ConjForm.nai, '買わない'),
  ('買う', _g, ConjForm.passive, '買われる'),
  ('帰る', _g, ConjForm.masu, '帰ります'),
  ('帰る', _g, ConjForm.te, '帰って'),
  ('帰る', _g, ConjForm.causative, '帰らせる'),
  ('かえる', _g, ConjForm.nai, 'かえらない'),
  // Ngoại lệ 行く: て/た là って/った, các thể khác bình thường.
  ('行く', _g, ConjForm.te, '行って'),
  ('行く', _g, ConjForm.ta, '行った'),
  ('行く', _g, ConjForm.nai, '行かない'),
  ('行く', _g, ConjForm.masu, '行きます'),
  ('いく', _g, ConjForm.te, 'いって'),
  ('持って行く', _g, ConjForm.ta, '持って行った'),
  // Ngoại lệ ある.
  ('ある', _g, ConjForm.nai, 'ない'),
  ('ある', _g, ConjForm.masu, 'あります'),
  ('ある', _g, ConjForm.masuNeg, 'ありません'),
  ('ある', _g, ConjForm.te, 'あって'),
  ('ある', _g, ConjForm.ta, 'あった'),
  ('ある', _g, ConjForm.ba, 'あれば'),
  // Nhóm II.
  ('食べる', _i, ConjForm.masu, '食べます'),
  ('食べる', _i, ConjForm.masuNeg, '食べません'),
  ('食べる', _i, ConjForm.te, '食べて'),
  ('食べる', _i, ConjForm.ta, '食べた'),
  ('食べる', _i, ConjForm.nai, '食べない'),
  ('食べる', _i, ConjForm.potential, '食べられる'),
  ('食べる', _i, ConjForm.volitional, '食べよう'),
  ('食べる', _i, ConjForm.ba, '食べれば'),
  ('食べる', _i, ConjForm.passive, '食べられる'),
  ('食べる', _i, ConjForm.causative, '食べさせる'),
  ('見る', _i, ConjForm.te, '見て'),
  ('見る', _i, ConjForm.potential, '見られる'),
  ('みる', _i, ConjForm.nai, 'みない'),
  // する và 〜する.
  ('する', _s, ConjForm.masu, 'します'),
  ('する', _s, ConjForm.masuNeg, 'しません'),
  ('する', _s, ConjForm.te, 'して'),
  ('する', _s, ConjForm.ta, 'した'),
  ('する', _s, ConjForm.nai, 'しない'),
  ('する', _s, ConjForm.potential, 'できる'),
  ('する', _s, ConjForm.volitional, 'しよう'),
  ('する', _s, ConjForm.ba, 'すれば'),
  ('する', _s, ConjForm.passive, 'される'),
  ('する', _s, ConjForm.causative, 'させる'),
  ('勉強する', _s, ConjForm.masu, '勉強します'),
  ('勉強する', _s, ConjForm.potential, '勉強できる'),
  ('勉強する', _s, ConjForm.nai, '勉強しない'),
  ('散歩する', _s, ConjForm.te, '散歩して'),
  // 来る viết Hán: giữ 来.
  ('来る', _k, ConjForm.masu, '来ます'),
  ('来る', _k, ConjForm.masuNeg, '来ません'),
  ('来る', _k, ConjForm.te, '来て'),
  ('来る', _k, ConjForm.ta, '来た'),
  ('来る', _k, ConjForm.nai, '来ない'),
  ('来る', _k, ConjForm.potential, '来られる'),
  ('来る', _k, ConjForm.volitional, '来よう'),
  ('来る', _k, ConjForm.ba, '来れば'),
  ('来る', _k, ConjForm.passive, '来られる'),
  ('来る', _k, ConjForm.causative, '来させる'),
  ('持って来る', _k, ConjForm.nai, '持って来ない'),
  // 来る viết kana: đổi cả thân.
  ('くる', _k, ConjForm.masu, 'きます'),
  ('くる', _k, ConjForm.te, 'きて'),
  ('くる', _k, ConjForm.nai, 'こない'),
  ('くる', _k, ConjForm.potential, 'こられる'),
  ('くる', _k, ConjForm.volitional, 'こよう'),
  ('くる', _k, ConjForm.ba, 'くれば'),
  ('くる', _k, ConjForm.causative, 'こさせる'),
  // Tính từ い.
  ('大きい', _ai, ConjForm.adjNegative, '大きくない'),
  ('大きい', _ai, ConjForm.adjPast, '大きかった'),
  ('大きい', _ai, ConjForm.adjPastNegative, '大きくなかった'),
  ('大きい', _ai, ConjForm.adjTe, '大きくて'),
  ('大きい', _ai, ConjForm.adjAdverb, '大きく'),
  ('新しい', _ai, ConjForm.adjPast, '新しかった'),
  ('おいしい', _ai, ConjForm.adjNegative, 'おいしくない'),
  // Ngoại lệ いい / かっこいい; 良い là tính từ thường.
  ('いい', _ai, ConjForm.adjNegative, 'よくない'),
  ('いい', _ai, ConjForm.adjPast, 'よかった'),
  ('いい', _ai, ConjForm.adjPastNegative, 'よくなかった'),
  ('いい', _ai, ConjForm.adjTe, 'よくて'),
  ('いい', _ai, ConjForm.adjAdverb, 'よく'),
  ('かっこいい', _ai, ConjForm.adjPast, 'かっこよかった'),
  ('良い', _ai, ConjForm.adjNegative, '良くない'),
  // Tính từ な (thể từ điển bỏ な; có な cuối cũng được).
  ('静か', _an, ConjForm.adjNegative, '静かじゃない'),
  ('静か', _an, ConjForm.adjPast, '静かだった'),
  ('静か', _an, ConjForm.adjPastNegative, '静かじゃなかった'),
  ('静か', _an, ConjForm.adjTe, '静かで'),
  ('静か', _an, ConjForm.adjAdverb, '静かに'),
  ('好き', _an, ConjForm.adjPast, '好きだった'),
  ('きれいな', _an, ConjForm.adjNegative, 'きれいじゃない'),
];

void main() {
  group('conjugate - bảng ca (${_cases.length} ca)', () {
    test('đủ ít nhất 60 ca', () => expect(_cases.length, greaterThanOrEqualTo(60)));
    for (final (word, cls, form, expected) in _cases) {
      test('$word (${cls.name}) → ${form.id} = $expected', () => expect(conjugate(word, cls, form), expected));
    }
  });

  group('conjugate - ca lỗi / không áp dụng', () {
    test('thể tính từ cho động từ và ngược lại → null', () {
      expect(conjugate('食べる', WordClass.ichidan, ConjForm.adjNegative), isNull);
      expect(conjugate('大きい', WordClass.adjI, ConjForm.masu), isNull);
    });

    test('ある không có thể khả năng/bị động/sai khiến', () {
      for (final f in [ConjForm.potential, ConjForm.passive, ConjForm.causative]) {
        expect(conjugate('ある', WordClass.godan, f), isNull);
      }
    });

    test('từ sai đuôi so với nhóm → null', () {
      expect(conjugate('食べ', WordClass.ichidan, ConjForm.masu), isNull);
      expect(conjugate('大きく', WordClass.adjI, ConjForm.adjPast), isNull);
      expect(conjugate('勉強', WordClass.suru, ConjForm.masu), isNull);
      expect(conjugate('食べる', WordClass.kuru, ConjForm.masu), isNull);
      expect(conjugate('', WordClass.godan, ConjForm.masu), isNull);
      expect(conjugate('飲', WordClass.godan, ConjForm.masu), isNull);
    });
  });

  group('wordClassFromPos', () {
    test('ánh xạ chuỗi pos của gói', () {
      expect(wordClassFromPos('Động từ nhóm I'), WordClass.godan);
      expect(wordClassFromPos('Động từ nhóm II'), WordClass.ichidan);
      expect(wordClassFromPos('Tính từ -i'), WordClass.adjI);
      expect(wordClassFromPos('Tính từ い'), WordClass.adjI);
      expect(wordClassFromPos('Tính từ -na'), WordClass.adjNa);
      expect(wordClassFromPos('Tính từ な'), WordClass.adjNa);
    });

    test('nhóm III phân theo đuôi từ', () {
      expect(wordClassFromPos('Động từ nhóm III', word: 'する'), WordClass.suru);
      expect(wordClassFromPos('Động từ nhóm III', word: '勉強する'), WordClass.suru);
      expect(wordClassFromPos('Động từ nhóm III', word: '来る'), WordClass.kuru);
      expect(wordClassFromPos('Động từ nhóm III', word: 'くる'), WordClass.kuru);
      expect(wordClassFromPos('Động từ nhóm III', word: '食べる'), isNull);
      expect(wordClassFromPos('Động từ nhóm III'), isNull, reason: 'không có từ thì không đoán');
    });

    test('không phải động/tính từ → null', () {
      expect(wordClassFromPos(null), isNull);
      expect(wordClassFromPos('Danh từ'), isNull);
      expect(wordClassFromPos('Đại từ'), isNull);
      expect(wordClassFromPos('Danh từ chỉ thời gian'), isNull);
      expect(wordClassFromPos('Động từ'), isNull);
    });
  });

  group('ConjForm', () {
    test('id duy nhất, fromId khứ hồi, số thể mỗi loại', () {
      expect({for (final f in ConjForm.values) f.id}, hasLength(ConjForm.values.length));
      for (final f in ConjForm.values) {
        expect(ConjForm.fromId(f.id), f);
      }
      expect(ConjForm.fromId('xyz'), isNull);
      expect(conjFormsFor(WordClass.godan), hasLength(10));
      expect(conjFormsFor(WordClass.adjNa), hasLength(5));
    });
  });

  group('conjugationDistractors', () {
    final vocab = [
      for (final e in jsonDecode(File('../../sample_packs/n5_sample/data/vocab.json').readAsStringSync()) as List)
        e as Map<String, Object?>,
    ];
    // Bổ sung từ không có trong gói mẫu nhưng cần phủ ngoại lệ.
    final extra = <(String, WordClass)>[
      ('ある', WordClass.godan),
      ('いい', WordClass.adjI),
      ('する', WordClass.suru),
      ('勉強する', WordClass.suru),
      ('くる', WordClass.kuru),
      ('静か', WordClass.adjNa),
      ('買う', WordClass.godan),
    ];
    final words = <(String, WordClass)>[
      for (final v in vocab)
        if (wordClassFromPos(v['pos'] as String?, word: v['word'] as String) case final c?) (v['word'] as String, c),
      ...extra,
    ];

    test('gói mẫu có đủ động từ nhóm I/II/III và tính từ -i', () {
      final classes = {for (final (_, c) in words) c};
      expect(classes, containsAll([WordClass.godan, WordClass.ichidan, WordClass.kuru, WordClass.adjI]));
      expect(words.length, greaterThanOrEqualTo(15));
    });

    test('mọi từ × mọi thể: đúng 3 đáp án, khác nhau, khác đáp án đúng, không rỗng', () {
      for (final (w, cls) in words) {
        for (final f in conjFormsFor(cls)) {
          final correct = conjugate(w, cls, f);
          if (correct == null) continue; // vd ある không có thể khả năng
          final d = conjugationDistractors(w, cls, f);
          expect(d, hasLength(3), reason: '$w ${f.id}');
          expect(d.toSet(), hasLength(3), reason: '$w ${f.id}: trùng nhau $d');
          expect(d, isNot(contains(correct)), reason: '$w ${f.id}');
          expect(d.every((x) => x.isNotEmpty), isTrue);
        }
      }
    });

    test('tất định: gọi lại cho kết quả giống hệt', () {
      for (final (w, cls) in words) {
        for (final f in conjFormsFor(cls)) {
          expect(conjugationDistractors(w, cls, f), conjugationDistractors(w, cls, f));
        }
      }
    });

    test('đáp án nhiễu của て là lỗi âm tiện điển hình (書いて không trùng 2 lần)', () {
      final d = conjugationDistractors('書く', WordClass.godan, ConjForm.te);
      expect(d.toSet(), hasLength(3));
      expect(d, isNot(contains('書いて')));
      expect(d.every((x) => x.startsWith('書')), isTrue);
    });

    test('ら抜き không được dùng làm đáp án nhiễu của thể khả năng', () {
      expect(conjugationDistractors('食べる', WordClass.ichidan, ConjForm.potential), isNot(contains('食べれる')));
      expect(conjugationDistractors('来る', WordClass.kuru, ConjForm.potential), isNot(contains('来れる')));
    });

    test('いい: không lấy cách chia thường (いくない) làm đáp án đúng, nhưng dùng làm nhiễu được', () {
      final d = conjugationDistractors('いい', WordClass.adjI, ConjForm.adjNegative);
      expect(d, isNot(contains('よくない')));
      expect(d, contains('いくない'));
    });

    test('từ không chia được → danh sách rỗng', () {
      expect(conjugationDistractors('食べ', WordClass.ichidan, ConjForm.masu), isEmpty);
      expect(conjugationDistractors('ある', WordClass.godan, ConjForm.potential), isEmpty);
    });

    test('không đưa dạng hợp lệ khác (lịch sự / nhấn mạnh) vào đáp án nhiễu', () {
      const validAlternates = {
        ('高い', WordClass.adjI, ConjForm.adjNegative): ['高くはない', '高くありません'],
        ('高い', WordClass.adjI, ConjForm.adjPast): ['高かったです'],
        ('静か', WordClass.adjNa, ConjForm.adjNegative): ['静かではない', '静かじゃありません', '静かではありません'],
        ('静か', WordClass.adjNa, ConjForm.adjPast): ['静かでした', '静かだった'],
        ('静か', WordClass.adjNa, ConjForm.adjPastNegative): ['静かではなかった', '静かじゃありませんでした'],
        ('食べる', WordClass.ichidan, ConjForm.potential): ['食べれる'],
      };
      validAlternates.forEach((k, alts) {
        final d = conjugationDistractors(k.$1, k.$2, k.$3);
        for (final a in alts) {
          expect(d, isNot(contains(a)), reason: '${k.$1} ${k.$3.id}: $a là dạng hợp lệ');
        }
      });
    });
  });
}
