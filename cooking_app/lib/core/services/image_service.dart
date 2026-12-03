import 'dart:typed_data';

import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';

enum ImageSourceKind { camera, gallery }

/// Chọn ảnh + nén. Mặc định nén cho AI (cạnh dài ≤ 1024px, JPEG 75), tối đa
/// [maxImages] ảnh; ảnh nhật ký bếp dùng cỡ lớn hơn (1280px, JPEG 80).
abstract class ImageService {
  static const int maxImages = 4;
  static const int maxDimension = 1024;
  static const int jpegQuality = 75;

  /// Danh sách rỗng nếu người dùng huỷ hoặc không cấp quyền.
  Future<List<Uint8List>> pick(
    ImageSourceKind source, {
    int maxCount = maxImages,
    int dimension = maxDimension,
    int quality = jpegQuality,
  });

  /// Nén lại ảnh đã có (ví dụ ảnh nhật ký 1280px → bản ≤ 1024px gửi AI).
  Future<Uint8List> compress(
    Uint8List raw, {
    int dimension = maxDimension,
    int quality = jpegQuality,
  });
}

class PluginImageService implements ImageService {
  PluginImageService([ImagePicker? picker]) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<List<Uint8List>> pick(
    ImageSourceKind source, {
    int maxCount = ImageService.maxImages,
    int dimension = ImageService.maxDimension,
    int quality = ImageService.jpegQuality,
  }) async {
    final limit = maxCount.clamp(1, ImageService.maxImages);
    final side = dimension.toDouble();
    final List<XFile> files;
    try {
      if (source == ImageSourceKind.camera) {
        final f = await _picker.pickImage(
          source: ImageSource.camera,
          maxWidth: side,
          maxHeight: side,
          imageQuality: quality,
        );
        files = f == null ? const [] : [f];
      } else if (limit == 1) {
        final f = await _picker.pickImage(
          source: ImageSource.gallery,
          maxWidth: side,
          maxHeight: side,
          imageQuality: quality,
        );
        files = f == null ? const [] : [f];
      } else {
        files = await _picker.pickMultiImage(
          maxWidth: side,
          maxHeight: side,
          imageQuality: quality,
          limit: limit,
        );
      }
    } on Object {
      return const [];
    }
    final out = <Uint8List>[];
    for (final f in files.take(limit)) {
      final raw = await f.readAsBytes();
      out.add(await compress(raw, dimension: dimension, quality: quality));
    }
    return out;
  }

  @override
  Future<Uint8List> compress(
    Uint8List raw, {
    int dimension = ImageService.maxDimension,
    int quality = ImageService.jpegQuality,
  }) async {
    try {
      return await FlutterImageCompress.compressWithList(
        raw,
        minWidth: dimension,
        minHeight: dimension,
        quality: quality,
        format: CompressFormat.jpeg,
      );
    } on Object {
      return raw; // đã được picker thu nhỏ; vẫn dùng được
    }
  }
}
