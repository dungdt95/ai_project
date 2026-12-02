// Làm sạch tiêu đề/nghệ sĩ lấy từ YouTube (hàm thuần, không phụ thuộc plugin).

// Các từ "nhiễu" thường nằm trong ngoặc: nếu nội dung ngoặc chỉ gồm các từ này
// thì cả cụm bị bỏ. `(Live)` không nằm trong danh sách vì là phiên bản khác.
const _noiseWords = {
  'official',
  'music',
  'video',
  'mv',
  'lyric',
  'lyrics',
  'audio',
  'visualizer',
  'visualiser',
  'hd',
  'hq',
  '4k',
  '8k',
  '1080p',
  '720p',
  'full',
  'clip',
  'with',
  'lời',
  'bài',
  'hát',
  'chính',
  'thức',
  'karaoke',
};

final _bracketGroup = RegExp(r'[\(\[]([^\)\]]*)[\)\]]');
final _trailingHashtags = RegExp(r'(\s+#\S+)+\s*$');
final _dashSeparator = RegExp(r'\s[-–—]\s');
final _topicSuffix = RegExp(r'\s*-\s*topic$', caseSensitive: false);
final _vevoSuffix = RegExp(r'\s*vevo$', caseSensitive: false);
final _officialSuffix = RegExp(r'\s+official$', caseSensitive: false);

bool _isNoise(String inner) {
  final words = inner
      .toLowerCase()
      .replaceAll('m/v', 'mv')
      .split(RegExp(r'[\s,.:;]+'))
      .where((w) => w.isNotEmpty)
      .toList();
  return words.isNotEmpty && words.every(_noiseWords.contains);
}

String _tidy(String s) => s
    .replaceAll(RegExp(r'\s+'), ' ')
    .replaceAll(RegExp(r'^[\s\-–—|]+|[\s\-–—|]+$'), '')
    .trim();

String _stripNoise(String input) {
  var s = input;
  final bar = s.indexOf('|');
  if (bar > 0) s = s.substring(0, bar);
  s = s.replaceAllMapped(
      _bracketGroup, (m) => _isNoise(m.group(1)!) ? ' ' : m.group(0)!);
  s = s.replaceFirst(_trailingHashtags, '');
  return _tidy(s);
}

bool _isChannelName(String artist) {
  final a = artist.trim().toLowerCase();
  return a.isEmpty ||
      a == 'unknown' ||
      a.endsWith('- topic') ||
      a.endsWith('vevo') ||
      a.endsWith(' official');
}

/// Bỏ cụm nhiễu trong tiêu đề, tách "Ca sĩ - Bài hát" khi nghệ sĩ hiện tại chỉ là
/// tên kênh. Không bao giờ trả title rỗng (rỗng thì giữ title gốc).
({String title, String artist}) cleanYoutubeTitle(String title, String artist) {
  var t = _stripNoise(title);
  var a = _tidy(artist);

  if (_isChannelName(a)) {
    final isTopic = _topicSuffix.hasMatch(a);
    final match = _dashSeparator.firstMatch(t);
    if (match != null && !isTopic) {
      final left = _tidy(t.substring(0, match.start));
      final right = _tidy(t.substring(match.end));
      if (left.isNotEmpty && right.isNotEmpty) {
        a = left;
        t = right;
      }
    } else {
      // Kênh "X - Topic" / "XVEVO" / "X Official": lấy X làm nghệ sĩ.
      final stripped = _tidy(a
          .replaceFirst(_topicSuffix, '')
          .replaceFirst(_vevoSuffix, '')
          .replaceFirst(_officialSuffix, ''));
      if (stripped.isNotEmpty) a = stripped;
    }
  }

  if (t.isEmpty) t = title.trim();
  return (title: t, artist: a.isEmpty ? artist.trim() : a);
}
