import 'package:flutter_test/flutter_test.dart';
import 'package:music_player/core/audio/audio_handler.dart';
import 'package:music_player/core/audio/queue_ops.dart';

void main() {
  group('moveItem', () {
    final l = ['a', 'b', 'c', 'd', 'e'];
    test('chuyển bài đang phát', () {
      final r = moveItem(l, 1, 1, 3)!;
      expect(r.list, ['a', 'c', 'd', 'b', 'e']);
      expect(r.currentIndex, 3);
    });
    test('kéo bài trước bài đang phát qua nó', () {
      final r = moveItem(l, 2, 0, 3)!;
      expect(r.list, ['b', 'c', 'd', 'a', 'e']);
      expect(r.currentIndex, 1);
    });
    test('kéo bài sau bài đang phát lên trước nó', () {
      final r = moveItem(l, 2, 4, 1)!;
      expect(r.list, ['a', 'e', 'b', 'c', 'd']);
      expect(r.list[r.currentIndex], 'c');
    });
    test('không ảnh hưởng bài đang phát khi di chuyển cùng phía', () {
      expect(moveItem(l, 0, 2, 4)!.currentIndex, 0);
      expect(moveItem(l, 4, 0, 2)!.currentIndex, 4);
    });
    test('không đổi hoặc ngoài biên trả null', () {
      expect(moveItem(l, 0, 2, 2), isNull);
      expect(moveItem(l, 0, 2, 9), isNull);
    });
    test('bài đang phát luôn là cùng phần tử với mọi cặp from/to', () {
      for (var c = 0; c < 5; c++) {
        for (var f = 0; f < 5; f++) {
          for (var t = 0; t < 5; t++) {
            final r = moveItem(l, c, f, t);
            if (r != null) expect(r.list[r.currentIndex], l[c]);
          }
        }
      }
    });
  });

  group('insertItem', () {
    test('chèn sau bài đang phát giữ chỉ số', () {
      final r = insertItem(['a', 'b'], 0, 1, 'x');
      expect(r.list, ['a', 'x', 'b']);
      expect(r.currentIndex, 0);
    });
    test('chèn trước bài đang phát dịch chỉ số', () {
      expect(insertItem(['a', 'b'], 1, 0, 'x').currentIndex, 2);
    });
  });

  group('planPlayNext', () {
    final p = ['a', 'b', 'c', 'd'];
    test('chưa có: chèn sau bài đang phát', () {
      final r = planPlayNext(p, 1, 'z');
      expect(r.kind, QueueOpKind.insert);
      expect(r.to, 2);
    });
    test('bài đang phát: không làm gì', () {
      expect(planPlayNext(p, 1, 'b').kind, QueueOpKind.none);
    });
    test('đã ở ngay sau: không làm gì', () {
      expect(planPlayNext(p, 1, 'c').kind, QueueOpKind.none);
    });
    test('ở sau xa: chuyển lên ngay sau', () {
      final r = planPlayNext(p, 0, 'd');
      expect(r.kind, QueueOpKind.move);
      expect([r.from, r.to], [3, 1]);
    });
    test('ở trước bài đang phát: chuyển ra sau nó', () {
      final r = planPlayNext(p, 2, 'a');
      expect(r.kind, QueueOpKind.move);
      final e = moveItem(p, 2, r.from, r.to)!;
      expect(e.list, ['b', 'c', 'a', 'd']);
      expect(e.list[e.currentIndex], 'c');
    });
  });

  group('planAddToQueue', () {
    test('thêm cuối', () {
      final r = planAddToQueue(['a', 'b'], 'z');
      expect(r.kind, QueueOpKind.insert);
      expect(r.to, 2);
    });
    test('trùng (kể cả bài đang phát) bị từ chối', () {
      expect(planAddToQueue(['a', 'b'], 'a').kind, QueueOpKind.duplicate);
    });
  });

  group('AnchoredShuffleOrder', () {
    test('có anchor: bài mới đứng ngay sau bài anchor trong thứ tự phát', () {
      final o = AnchoredShuffleOrder()..insert(0, 4);
      o.shuffle(initialIndex: 2);
      o.anchor = 2;
      o.insert(3, 1);
      final i = o.indices;
      expect(i[i.indexOf(2) + 1], 3);
      expect(i.toSet(), {0, 1, 2, 3, 4});
    });
    test('không anchor: vẫn là hoán vị hợp lệ', () {
      final o = AnchoredShuffleOrder()..insert(0, 3);
      o.insert(3, 1);
      expect(o.indices.toSet(), {0, 1, 2, 3});
    });
  });
}
