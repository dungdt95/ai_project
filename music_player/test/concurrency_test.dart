import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_player/core/util/concurrency.dart';

void main() {
  group('mapWithConcurrency', () {
    test('giữ đúng thứ tự kết quả dù việc xong lệch nhau', () async {
      final out = await mapWithConcurrency<int, int>([5, 1, 4, 2, 3], 3, (n) async {
        await Future<void>.delayed(Duration(milliseconds: n * 5));
        return n * 10;
      });
      expect(out, [50, 10, 40, 20, 30]);
    });

    test('không vượt quá limit việc chạy đồng thời', () async {
      var running = 0;
      var peak = 0;
      await mapWithConcurrency<int, void>(List.generate(20, (i) => i), 4, (_) async {
        running++;
        peak = max(peak, running);
        await Future<void>.delayed(const Duration(milliseconds: 3));
        running--;
      });
      expect(peak, 4);
    });

    test('fn trả null cho phần tử lỗi, các kết quả khác vẫn còn', () async {
      final out = await mapWithConcurrency<int, int?>([1, 2, 3], 2, (n) async {
        try {
          if (n == 2) throw StateError('x');
          return n;
        } catch (_) {
          return null;
        }
      });
      expect(out, [1, null, 3]);
    });

    test('danh sách rỗng và limit lớn hơn số phần tử', () async {
      expect(await mapWithConcurrency<int, int>([], 4, (n) async => n), isEmpty);
      expect(await mapWithConcurrency<int, int>([7], 10, (n) async => n), [7]);
    });
  });
}
