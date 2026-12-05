import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../../models/image_quality.dart';
import '../utils/isolate_utils.dart';
import 'image_resize.dart';

/// Ngưỡng cảnh báo chất lượng ảnh (PLAN §3.4), hiệu chỉnh bằng ảnh sinh trong test.
class QualityThresholds {
  const QualityThresholds._();

  /// Cạnh dài của ảnh dùng để đo.
  static const int analysisSize = 512;

  /// Phương sai Laplacian (ảnh xám 0–255, cạnh dài 512) dưới mức này → mờ.
  static const double minSharpness = 80;

  /// Độ sáng trung bình dưới mức này → quá tối.
  static const double minBrightness = 50;

  /// Pixel ≥ [overexposedLevel] chiếm quá tỉ lệ này → lóa.
  static const int overexposedLevel = 250;
  static const double maxOverexposedRatio = 0.25;

  /// Cạnh ngắn của ảnh gốc dưới mức này → độ phân giải thấp.
  static const int minShortSide = 720;
}

/// Đo chất lượng ảnh đã giải mã (đồng bộ, thuần Dart).
ImageQuality assessDecodedImage(img.Image image) {
  final shortSide = image.width < image.height ? image.width : image.height;
  final size = fitWithin(
    image.width,
    image.height,
    QualityThresholds.analysisSize,
  );
  final small = size.width == image.width && size.height == image.height
      ? image
      : img.copyResize(
          image,
          width: size.width,
          height: size.height,
          interpolation: img.Interpolation.average,
        );

  final w = small.width;
  final h = small.height;
  final gray = Float64List(w * h);
  var sum = 0.0;
  var bright = 0;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final px = small.getPixel(x, y);
      final v =
          255 *
          (0.299 * px.rNormalized +
              0.587 * px.gNormalized +
              0.114 * px.bNormalized);
      gray[y * w + x] = v;
      sum += v;
      if (v >= QualityThresholds.overexposedLevel) bright++;
    }
  }
  final brightness = sum / (w * h);
  final overRatio = bright / (w * h);

  var sharpness = 0.0;
  if (w >= 3 && h >= 3) {
    var lapSum = 0.0;
    var lapSq = 0.0;
    var n = 0;
    for (var y = 1; y < h - 1; y++) {
      for (var x = 1; x < w - 1; x++) {
        final i = y * w + x;
        final lap =
            gray[i - w] + gray[i + w] + gray[i - 1] + gray[i + 1] - 4 * gray[i];
        lapSum += lap;
        lapSq += lap * lap;
        n++;
      }
    }
    final mean = lapSum / n;
    sharpness = lapSq / n - mean * mean;
  }

  final issues = <ImageIssue>[
    if (shortSide < QualityThresholds.minShortSide) ImageIssue.lowResolution,
    // Ảnh quá tối có phương sai thấp vì thiếu tín hiệu, không phải vì mờ.
    if (brightness >= QualityThresholds.minBrightness &&
        sharpness < QualityThresholds.minSharpness)
      ImageIssue.blurry,
    if (brightness < QualityThresholds.minBrightness) ImageIssue.tooDark,
    if (overRatio > QualityThresholds.maxOverexposedRatio)
      ImageIssue.overexposed,
  ];
  return ImageQuality(
    sharpness: sharpness,
    brightness: brightness,
    overexposedRatio: overRatio,
    shortSide: shortSide,
    issues: issues,
  );
}

/// Giải mã [bytes] rồi đo chất lượng ngoài UI isolate.
Future<ImageQuality> assessImageQuality(Uint8List bytes) =>
    runIsolated(assessImageBytesSync, bytes);

/// Bản đồng bộ để chạy bên trong isolate hoặc trong test.
ImageQuality assessImageBytesSync(Uint8List bytes) {
  img.Image? decoded;
  try {
    decoded = img.decodeImage(bytes);
  } on Object {
    // Bộ giải mã ném ImageException/RangeError… với file hỏng.
    decoded = null;
  }
  if (decoded == null) {
    throw const FormatException('Không đọc được ảnh để kiểm tra chất lượng.');
  }
  return assessDecodedImage(decoded);
}
