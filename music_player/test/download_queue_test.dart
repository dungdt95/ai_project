import 'package:flutter_test/flutter_test.dart';
import 'package:music_player/features/library/domain/file_id.dart';
import 'package:music_player/features/youtube/domain/download_queue.dart';

void main() {
  group('DownloadQueue', () {
    test('enqueue bỏ qua bài thuộc skip và bài trùng', () {
      final q = DownloadQueue();
      final added = q.enqueue(['a', 'b', 'c', 'a'], skip: {'b'});
      expect(added, ['a', 'c']);
      expect(q.enqueue(['c', 'd']), ['d']);
    });

    test('takeNext theo thứ tự và bỏ qua bài đã có', () {
      final q = DownloadQueue()..enqueue(['a', 'b', 'c']);
      final r = q.takeNext((id) => id == 'a' || id == 'b');
      expect(r.next, 'c');
      expect(r.skipped, ['a', 'b']);
      expect(q.takeNext((_) => false).next, isNull);
    });

    test('remove bỏ bài khỏi hàng đợi', () {
      final q = DownloadQueue()..enqueue(['a', 'b']);
      expect(q.remove('a'), isTrue);
      expect(q.remove('zzz'), isFalse);
      expect(q.takeNext((_) => false).next, 'b');
    });
  });

  group('id file chọn tay', () {
    test('id mới có tiền tố, id cũ không', () {
      expect(manualFileId('/a/b.mp3'), startsWith('file:'));
      expect(legacyManualFileId('/a/b.mp3'), isNot(contains(':')));
    });

    test('trùng nếu có id mới hoặc id cũ', () {
      const path = '/a/b.mp3';
      expect(manualFileExists(path, (id) => id == legacyManualFileId(path)),
          isTrue);
      expect(manualFileExists(path, (id) => id == manualFileId(path)), isTrue);
      expect(manualFileExists(path, (_) => false), isFalse);
    });
  });
}
