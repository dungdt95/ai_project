// ignore_for_file: experimental_member_use
// StreamAudioSource là API experimental của just_audio (đã xác minh trong 0.9.46).

import 'package:just_audio/just_audio.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

/// Nguồn âm thanh cho nghe thử: đẩy byte từ HTTP client của youtube_explode vì URL
/// luồng gắn với session của client đó (client khác bị YouTube trả 403).
/// Chỉ hỗ trợ phát từ đầu tốt; `request(start > 0)` bỏ qua byte tới `start`.
class YoutubeStreamAudioSource extends StreamAudioSource {
  YoutubeStreamAudioSource(this._yt, this._info);

  final YoutubeExplode _yt;
  final AudioOnlyStreamInfo _info;

  @override
  Future<StreamAudioResponse> request([int? start, int? end]) async {
    final total = _info.size.totalBytes;
    final from = start ?? 0;
    final to = (end ?? total).clamp(from, total);
    return StreamAudioResponse(
      sourceLength: total,
      contentLength: to - from,
      offset: from,
      stream: _slice(_yt.videos.streamsClient.get(_info), from, to),
      contentType: _info.container.name.toLowerCase() == 'mp4'
          ? 'audio/mp4'
          : 'audio/webm',
    );
  }

  /// Cắt luồng liên tục thành đoạn [from, to).
  static Stream<List<int>> _slice(
      Stream<List<int>> source, int from, int to) async* {
    var pos = 0;
    await for (final chunk in source) {
      final chunkEnd = pos + chunk.length;
      if (chunkEnd > from && pos < to) {
        final a = from > pos ? from - pos : 0;
        final b = to < chunkEnd ? to - pos : chunk.length;
        yield (a == 0 && b == chunk.length) ? chunk : chunk.sublist(a, b);
      }
      pos = chunkEnd;
      if (pos >= to) break;
    }
  }
}

/// Luồng audio mp4 bitrate thấp nhất (nhanh nhất cho nghe thử); không có mp4 thì
/// lấy luồng bitrate thấp nhất bất kỳ.
AudioOnlyStreamInfo? pickPreviewStream(Iterable<AudioOnlyStreamInfo> streams) {
  final all = streams.toList();
  if (all.isEmpty) return null;
  final mp4 =
      all.where((s) => s.container.name.toLowerCase() == 'mp4').toList();
  final pool = mp4.isNotEmpty ? mp4 : all;
  return pool.reduce(
      (a, b) => a.bitrate.bitsPerSecond <= b.bitrate.bitsPerSecond ? a : b);
}
