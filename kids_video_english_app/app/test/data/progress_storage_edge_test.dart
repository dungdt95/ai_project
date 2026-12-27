import 'package:flutter_test/flutter_test.dart';
import 'package:kids_video_english/data/progress_storage.dart';
import 'package:kids_video_english/domain/models/topic_progress.dart';

void main() {
  const stk = ['a', 'b', 'c', 'd'];

  test(
    '4 phiên mở đủ 4 sticker theo thứ tự, phiên 5 chỉ khen (null)',
    () async {
      final s = InMemoryProgressStorage();
      final got = [
        for (var i = 0; i < 5; i++) await s.recordSession('t', 2, stk),
      ];
      expect(got, ['a', 'b', 'c', 'd', null]);
      expect((await s.get('t')).unlockedStickers, stk);
    },
  );

  test('sao thấp hơn không hạ bestStars; sao cao hơn nâng lên', () async {
    final s = InMemoryProgressStorage();
    await s.recordSession('t', 3, stk);
    await s.recordSession('t', 1, stk);
    expect((await s.get('t')).bestStars, 3);
    await s.recordSession('u', 1, stk);
    await s.recordSession('u', 2, stk);
    expect((await s.get('u')).bestStars, 2);
  });

  test(
    'markVideoWatched không reset sao/sticker; recordSession không reset video',
    () async {
      final s = InMemoryProgressStorage();
      await s.recordSession('t', 3, stk);
      await s.markVideoWatched('t');
      final p = await s.get('t');
      expect(p.bestStars, 3);
      expect(p.unlockedStickers, ['a']);
      expect(p.videoWatched, isTrue);
      await s.recordSession('t', 1, stk);
      expect((await s.get('t')).videoWatched, isTrue);
    },
  );

  test('tiến độ độc lập giữa các topic', () async {
    final s = InMemoryProgressStorage();
    await s.recordSession('t1', 3, stk);
    expect(await s.get('t2'), TopicProgress.empty);
  });

  test(
    'applySession: sticker đã mở rời rạc → chọn sticker đầu tiên chưa có',
    () {
      String? u;
      final r = applySession(
        const TopicProgress(unlockedStickers: ['a', 'c']),
        2,
        stk,
        onUnlocked: (x) => u = x,
      );
      expect(u, 'b');
      expect(r.unlockedStickers, ['a', 'c', 'b']);
    },
  );

  test('applySession: sao ngoài 0..3 bị kẹp', () {
    expect(
      applySession(TopicProgress.empty, 9, stk, onUnlocked: (_) {}).bestStars,
      3,
    );
    expect(
      applySession(TopicProgress.empty, -4, stk, onUnlocked: (_) {}).bestStars,
      0,
    );
  });

  test('TopicProgress.fromMap: sai kiểu / null / thiếu → mặc định', () {
    expect(TopicProgress.fromMap(null), TopicProgress.empty);
    final p = TopicProgress.fromMap({
      'videoWatched': 'yes',
      'bestStars': 99,
      'unlockedStickers': ['a', 1, null, 'b'],
    });
    expect(p.videoWatched, isFalse);
    expect(p.bestStars, 3);
    expect(p.unlockedStickers, ['a', 'b']);
    expect(
      TopicProgress.fromMap({'bestStars': 'x', 'unlockedStickers': 5}),
      TopicProgress.empty,
    );
  });
}
