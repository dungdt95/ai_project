/// Loại link người dùng dán vào màn Import công thức.
enum LinkKind {
  /// Video YouTube công khai (watch / youtu.be / shorts): gửi thẳng cho Gemini.
  youtube,

  /// Trang web thường: tải HTML rồi lọc chữ.
  article,

  /// TikTok / Facebook / Instagram / trang YouTube không phải video: không đọc được.
  unsupported,

  /// Không phải URL http(s) hợp lệ.
  invalid,
}

class LinkInfo {
  const LinkInfo(this.kind, {this.url});

  final LinkKind kind;

  /// URL đã chuẩn hoá (YouTube → `https://www.youtube.com/watch?v=<id>`).
  final String? url;
}

const List<String> _unsupportedHosts = [
  'tiktok.com',
  'facebook.com',
  'fb.com',
  'fb.watch',
  'instagram.com',
];

final RegExp _videoId = RegExp(r'^[A-Za-z0-9_-]{6,20}$');

bool _hostIs(String host, String domain) =>
    host == domain || host.endsWith('.$domain');

/// Nhận diện loại link (thuần, có test). Không có scheme thì coi là https.
LinkInfo classifyLink(String input) {
  var text = input.trim();
  if (text.isEmpty || text.contains(RegExp(r'\s'))) {
    return const LinkInfo(LinkKind.invalid);
  }
  if (!text.contains('://')) text = 'https://$text';
  final uri = Uri.tryParse(text);
  if (uri == null ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty ||
      !uri.host.contains('.')) {
    return const LinkInfo(LinkKind.invalid);
  }
  final host = uri.host.toLowerCase();

  if (_unsupportedHosts.any((d) => _hostIs(host, d))) {
    return const LinkInfo(LinkKind.unsupported);
  }
  if (host == 'youtu.be') {
    final id = uri.pathSegments.isEmpty ? '' : uri.pathSegments.first;
    return _youtube(id);
  }
  if (_hostIs(host, 'youtube.com')) {
    final seg = uri.pathSegments;
    if (seg.isNotEmpty && seg.first == 'watch') {
      return _youtube(uri.queryParameters['v'] ?? '');
    }
    if (seg.length >= 2 && seg.first == 'shorts') return _youtube(seg[1]);
    return const LinkInfo(LinkKind.unsupported);
  }
  return LinkInfo(LinkKind.article, url: uri.toString());
}

LinkInfo _youtube(String id) => _videoId.hasMatch(id)
    ? LinkInfo(LinkKind.youtube, url: 'https://www.youtube.com/watch?v=$id')
    : const LinkInfo(LinkKind.unsupported);
