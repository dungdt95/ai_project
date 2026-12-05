import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../../models/image_quality.dart';
import '../utils/isolate_utils.dart';
import 'image_quality.dart';
import 'image_resize.dart';

/// Ảnh đã xử lý để lưu trữ: JPEG ≤ 2048px, không EXIF.
class ProcessedPhoto {
  const ProcessedPhoto({
    required this.bytes,
    required this.width,
    required this.height,
    required this.quality,
  });

  final Uint8List bytes;
  final int width;
  final int height;
  final ImageQuality quality;
}

class ImageProcessingException implements Exception {
  const ImageProcessingException(this.message);

  final String message;

  @override
  String toString() => 'ImageProcessingException: $message';
}

class ImageLimits {
  const ImageLimits._();

  static const int storageMaxSide = 2048;
  static const int storageJpegQuality = 85;
  static const int aiMaxSide = 1600;
  static const int aiJpegQuality = 80;
}

img.Image _decode(Uint8List bytes) {
  img.Image? decoded;
  try {
    decoded = img.decodeImage(bytes);
  } on Object {
    // Bộ giải mã ném ImageException/RangeError… với file hỏng: gộp về một lỗi.
    decoded = null;
  }
  if (decoded == null) {
    throw const ImageProcessingException(
      'Không đọc được ảnh. Hãy thử chọn ảnh khác.',
    );
  }
  return decoded;
}

/// Thu nhỏ nếu cạnh dài > [maxSide] và bỏ toàn bộ EXIF (ảnh đã được chỉnh hướng).
img.Image _shrinkAndStrip(img.Image image, int maxSide) {
  final size = fitWithin(image.width, image.height, maxSide);
  final out = size.width == image.width && size.height == image.height
      ? image
      : img.copyResize(
          image,
          width: size.width,
          height: size.height,
          interpolation: img.Interpolation.average,
        );
  // encodeJpg ghi EXIF nếu có; thay bằng EXIF rỗng để không lộ GPS.
  out.exif = img.ExifData();
  return out;
}

/// Đồng bộ: nén ảnh lưu trữ (≤ 2048px, JPEG 85, không EXIF) và đo chất lượng.
ProcessedPhoto processPickedPhotoSync(Uint8List raw) {
  // Xoay theo EXIF trước khi bỏ EXIF để ảnh không bị nằm ngang.
  final upright = img.bakeOrientation(_decode(raw));
  final quality = assessDecodedImage(upright);
  final image = _shrinkAndStrip(upright, ImageLimits.storageMaxSide);
  return ProcessedPhoto(
    bytes: Uint8List.fromList(
      img.encodeJpg(image, quality: ImageLimits.storageJpegQuality),
    ),
    width: image.width,
    height: image.height,
    quality: quality,
  );
}

/// Đồng bộ: chuẩn bị ảnh gửi AI (≤ 1600px, JPEG 80, không EXIF).
Uint8List prepareForAiSync(Uint8List stored) {
  final image = _shrinkAndStrip(
    img.bakeOrientation(_decode(stored)),
    ImageLimits.aiMaxSide,
  );
  return Uint8List.fromList(
    img.encodeJpg(image, quality: ImageLimits.aiJpegQuality),
  );
}

/// Xử lý ảnh nặng ngoài UI isolate. Lớp thường để test thay bằng bản giả.
class ImageProcessor {
  const ImageProcessor();

  Future<ProcessedPhoto> processPickedPhoto(Uint8List raw) =>
      runIsolated(processPickedPhotoSync, raw);

  Future<Uint8List> prepareForAi(Uint8List stored) =>
      runIsolated(prepareForAiSync, stored);
}
