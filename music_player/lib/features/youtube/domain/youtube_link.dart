/// Kết quả phân tích một link YouTube (hàm thuần, có unit test).
class YoutubeLink {
  const YoutubeLink({this.videoId, this.playlistId});

  final String? videoId;
  final String? playlistId;

  /// Mix tự động (`list=RD...`): không phải playlist thật, chỉ tải 1 bài.
  bool get isMix => playlistId != null && playlistId!.startsWith('RD');

  /// Có playlist thật để hỏi/tải cả danh sách.
  bool get hasRealPlaylist => playlistId != null && !isMix;

  /// Link chỉ có `list=` mà không có video cụ thể.
  bool get isPlaylistOnly => videoId == null && playlistId != null;
}

final _videoIdPattern = RegExp(r'^[A-Za-z0-9_-]{11}$');

String? _validId(String? s) =>
    s != null && _videoIdPattern.hasMatch(s) ? s : null;

/// Phân tích `watch?v=`, `youtu.be/ID`, `shorts/ID`, `playlist?list=`... Trả null
/// nếu không phải link YouTube nhận ra được.
YoutubeLink? parseYoutubeLink(String input) {
  var text = input.trim();
  if (text.isEmpty) return null;
  if (!text.contains('://')) text = 'https://$text';
  final uri = Uri.tryParse(text);
  if (uri == null) return null;
  final host = uri.host.toLowerCase();
  final isYoutu = host == 'youtu.be' || host == 'www.youtu.be';
  final isYoutube = host == 'youtube.com' || host.endsWith('.youtube.com');
  if (!isYoutu && !isYoutube) return null;

  String? videoId;
  if (isYoutu) {
    videoId =
        uri.pathSegments.isNotEmpty ? _validId(uri.pathSegments.first) : null;
  } else {
    videoId = _validId(uri.queryParameters['v']);
    final seg = uri.pathSegments;
    if (videoId == null &&
        seg.length >= 2 &&
        (seg.first == 'shorts' ||
            seg.first == 'embed' ||
            seg.first == 'live')) {
      videoId = _validId(seg[1]);
    }
  }
  final list = uri.queryParameters['list'];
  final playlistId = list != null && list.isNotEmpty ? list : null;
  if (videoId == null && playlistId == null) return null;
  return YoutubeLink(videoId: videoId, playlistId: playlistId);
}
