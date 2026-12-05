import 'package:flutter_test/flutter_test.dart';
import 'package:music_player/features/youtube/domain/pending_download.dart';

PendingDownload _p(String id, {int? d = 60}) => PendingDownload(
    videoId: id, title: 't$id', author: 'a', thumbnailUrl: 'u', durationSeconds: d);

void main() {
  test('mã hoá rồi giải mã giữ nguyên dữ liệu và thứ tự', () {
    final out = decodePendingDownloads(encodePendingDownloads([_p('1'), _p('2', d: null)]));
    expect(out.map((e) => e.videoId), ['1', '2']);
    expect(out[0].title, 't1');
    expect(out[0].durationSeconds, 60);
    expect(out[1].durationSeconds, isNull);
  });

  test('dữ liệu hỏng: bỏ phần tử hỏng, không ném lỗi', () {
    final out = decodePendingDownloads([
      {'videoId': 'ok', 'title': 'x'},
      'rác',
      null,
      {'title': 'thiếu id'},
      {'videoId': 5},
      {'videoId': ''},
      {'videoId': 'ok', 'title': 'trùng'},
      {'videoId': 'b', 'title': 7, 'durationSeconds': 'abc'},
    ]);
    expect(out.map((e) => e.videoId), ['ok', 'b']);
    expect(out[0].title, 'x');
    expect(out[1].title, '');
    expect(out[1].durationSeconds, isNull);
  });

  test('không phải danh sách -> rỗng', () {
    expect(decodePendingDownloads(null), isEmpty);
    expect(decodePendingDownloads('x'), isEmpty);
    expect(decodePendingDownloads({'videoId': 'a'}), isEmpty);
  });

  test('mergePending: đang tải trước, bài còn dở chưa trùng theo sau', () {
    final m = mergePending([_p('2'), _p('3')], [_p('1'), _p('2')]);
    expect(m.map((e) => e.videoId), ['2', '3', '1']);
    expect(mergePending(const [], const []), isEmpty);
  });
}
