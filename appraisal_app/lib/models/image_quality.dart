import 'json_reader.dart';

/// Vấn đề chất lượng ảnh; chỉ cảnh báo, không chặn người dùng (PLAN §3.4).
enum ImageIssue {
  blurry('Ảnh bị mờ'),
  tooDark('Ảnh quá tối'),
  overexposed('Ảnh bị lóa'),
  lowResolution('Độ phân giải thấp');

  const ImageIssue(this.label);

  /// Câu cảnh báo tiếng Việt.
  final String label;

  static ImageIssue parse(String name) {
    for (final i in values) {
      if (i.name == name) return i;
    }
    throw DataFormatException('Loại cảnh báo ảnh "$name" không hợp lệ.');
  }
}

/// Kết quả đo chất lượng một ảnh.
class ImageQuality {
  const ImageQuality({
    required this.sharpness,
    required this.brightness,
    required this.overexposedRatio,
    required this.shortSide,
    required this.issues,
  });

  factory ImageQuality.fromJson(Object? raw) {
    final r = JsonReader.of(raw, 'chất lượng ảnh');
    double number(String key) {
      final v = r.json[key];
      if (v is num) return v.toDouble();
      throw DataFormatException('Trường "$key" của chất lượng ảnh phải là số.');
    }

    return ImageQuality(
      sharpness: number('sharpness'),
      brightness: number('brightness'),
      overexposedRatio: number('overexposedRatio'),
      shortSide: r.integer('shortSide'),
      issues: List.unmodifiable([
        for (final i in r.stringList('issues')) ImageIssue.parse(i),
      ]),
    );
  }

  /// Chưa đo (ảnh cũ/không có số liệu).
  static const ImageQuality unknown = ImageQuality(
    sharpness: 0,
    brightness: 0,
    overexposedRatio: 0,
    shortSide: 0,
    issues: [],
  );

  /// Phương sai Laplacian của ảnh xám đã thu nhỏ (càng cao càng nét).
  final double sharpness;

  /// Độ sáng trung bình 0–255.
  final double brightness;

  /// Tỉ lệ pixel ≥ 250, 0–1.
  final double overexposedRatio;

  /// Cạnh ngắn của ảnh gốc (px).
  final int shortSide;
  final List<ImageIssue> issues;

  bool get hasIssues => issues.isNotEmpty;

  Map<String, Object?> toJson() => {
    'sharpness': sharpness,
    'brightness': brightness,
    'overexposedRatio': overexposedRatio,
    'shortSide': shortSide,
    'issues': [for (final i in issues) i.name],
  };
}
