import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Ảnh sinh trong test: hoạ tiết bàn cờ có cạnh sắc (nét) và các biến thể xấu.
class ImageFixtures {
  const ImageFixtures._();

  /// Bàn cờ [cell]px với hai mức xám [low]/[high].
  static img.Image checker({
    int width = 1200,
    int height = 900,
    int cell = 16,
    int low = 60,
    int high = 200,
  }) {
    final image = img.Image(width: width, height: height);
    for (final p in image) {
      final on = ((p.x ~/ cell) + (p.y ~/ cell)).isEven;
      final v = on ? high : low;
      p.setRgb(v, v, v);
    }
    return image;
  }

  static img.Image sharp() => checker();

  /// Cùng hoạ tiết nhưng làm mờ gaussian mạnh.
  static img.Image blurry() => img.gaussianBlur(checker(), radius: 14);

  /// Hoạ tiết nét nhưng toàn ảnh rất tối (độ sáng TB ≈ 20).
  static img.Image dark() => checker(low: 5, high: 35);

  /// 40% bên trái là vùng trắng cháy, phần còn lại có hoạ tiết nét.
  static img.Image overexposed() {
    final image = checker();
    final edge = (image.width * 0.4).round();
    for (final p in image) {
      if (p.x < edge) p.setRgb(255, 255, 255);
    }
    return image;
  }

  /// Ảnh nét nhưng cạnh ngắn chỉ 400px.
  static img.Image lowRes() => checker(width: 600, height: 400);

  static Uint8List jpg(img.Image image, {int quality = 92}) =>
      Uint8List.fromList(img.encodeJpg(image, quality: quality));

  static Uint8List png(img.Image image) =>
      Uint8List.fromList(img.encodePng(image));

  /// JPEG có EXIF chứa GPS + hướng chụp (orientation) để test việc xoá EXIF.
  static Uint8List jpgWithGps(
    img.Image image, {
    double lat = 10.762622,
    double lng = 106.660172,
    int? orientation,
  }) {
    image.exif.gpsIfd.gpsLatitude = lat;
    image.exif.gpsIfd.gpsLongitude = lng;
    image.exif.gpsIfd.gpsLatitudeRef = 'N';
    image.exif.gpsIfd.gpsLongitudeRef = 'E';
    image.exif.imageIfd.make = 'TestCam';
    if (orientation != null) image.exif.imageIfd.orientation = orientation;
    return jpg(image);
  }
}
