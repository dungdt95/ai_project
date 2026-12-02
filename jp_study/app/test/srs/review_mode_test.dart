import 'package:flutter_test/flutter_test.dart';
import 'package:jpstudy/data/srs/review_mode.dart';

void main() {
  group('stableHash (FNV-1a 32 bit trên UTF-8)', () {
    test('vector chuẩn của FNV-1a, ổn định giữa các lần chạy', () {
      expect(stableHash(''), 0x811C9DC5);
      expect(stableHash('a'), 0xE40C292C);
      expect(stableHash('foobar'), 0xBF9CF968);
      expect(stableHash('n5s_v_0001'), stableHash('n5s_v_0001'));
      expect(stableHash('n5s_v_0001'), isNot(stableHash('n5s_v_0002')));
    });

    test('chữ có dấu/Nhật không ném lỗi và khác nhau', () {
      expect(stableHash('食べる'), isNot(stableHash('飲む')));
      expect(stableHash('食べる'), lessThanOrEqualTo(0xFFFFFFFF));
    });
  });

  ReviewMode pick(
    String type,
    int reps, {
    String uid = 'u1',
    bool modes = true,
    bool typing = false,
    bool cloze = true,
    bool audio = true,
  }) => chooseReviewMode(
    type: type,
    reps: reps,
    uid: uid,
    modesEnabled: modes,
    typingEnabled: typing,
    hasCloze: cloze,
    hasAudio: audio,
  );

  group('vocab', () {
    test('reps 0-1 → flip dù có đủ dữ liệu', () {
      expect(pick('vocab', 0), ReviewMode.flip);
      expect(pick('vocab', 1), ReviewMode.flip);
    });

    test('reps 2-3 → cloze nếu che được, không thì flip', () {
      expect(pick('vocab', 2), ReviewMode.cloze);
      expect(pick('vocab', 3), ReviewMode.cloze);
      expect(pick('vocab', 2, cloze: false), ReviewMode.flip);
      expect(pick('vocab', 3, cloze: false, audio: true), ReviewMode.flip, reason: 'không nhảy sang listen');
    });

    test('reps ≥ 4 → listen nếu có audio, không thì flip', () {
      expect(pick('vocab', 4), ReviewMode.listen);
      expect(pick('vocab', 10), ReviewMode.listen);
      expect(pick('vocab', 4, audio: false), ReviewMode.flip);
      expect(pick('vocab', 9, audio: false, cloze: true), ReviewMode.flip);
    });

    test('typing bật: thay listen khi (reps + hash) chẵn, kể cả không có audio', () {
      const uid = 'n5s_v_0021';
      final h = stableHash(uid);
      for (var reps = 4; reps < 12; reps++) {
        final even = (reps + h).isEven;
        expect(pick('vocab', reps, uid: uid, typing: true), even ? ReviewMode.typing : ReviewMode.listen);
        expect(pick('vocab', reps, uid: uid, typing: true, audio: false), even ? ReviewMode.typing : ReviewMode.flip);
      }
    });

    test('typing tắt (mặc định) → không bao giờ ra typing', () {
      for (var reps = 0; reps < 20; reps++) {
        expect(pick('vocab', reps), isNot(ReviewMode.typing));
      }
    });

    test('typing không áp cho reps < 4', () {
      for (final reps in [0, 1, 2, 3]) {
        expect(pick('vocab', reps, typing: true), isNot(ReviewMode.typing));
      }
    });
  });

  group('kanji / grammar / note', () {
    test('kanji và note luôn flip', () {
      for (final reps in [0, 1, 2, 4, 9]) {
        expect(pick('kanji', reps), ReviewMode.flip);
        expect(pick('note', reps), ReviewMode.flip);
      }
    });

    test('grammar: reps 0 → flip; reps ≥ 1 và có cloze → cloze; thiếu cloze → flip', () {
      expect(pick('grammar', 0), ReviewMode.flip);
      expect(pick('grammar', 1), ReviewMode.cloze);
      expect(pick('grammar', 7), ReviewMode.cloze);
      expect(pick('grammar', 1, cloze: false), ReviewMode.flip);
      expect(pick('grammar', 5, typing: true), ReviewMode.cloze, reason: 'grammar không có typing/listen');
    });

    test('loại lạ → flip', () {
      expect(pick('xyz', 5), ReviewMode.flip);
    });
  });

  test('review_modes_enabled = false → luôn flip', () {
    for (final type in ['vocab', 'kanji', 'grammar', 'note']) {
      for (final reps in [0, 1, 2, 3, 4, 8]) {
        expect(pick(type, reps, modes: false, typing: true), ReviewMode.flip, reason: '$type reps=$reps');
      }
    }
  });

  test('tất định: cùng đầu vào → cùng chế độ', () {
    for (var i = 0; i < 50; i++) {
      expect(pick('vocab', 6, uid: 'n5s_v_0030', typing: true), pick('vocab', 6, uid: 'n5s_v_0030', typing: true));
    }
  });
}
