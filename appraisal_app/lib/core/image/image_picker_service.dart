import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

enum PickSource { camera, gallery }

/// Chọn/chụp ảnh. Đặt sau interface để widget test thay bằng bản giả.
abstract class ImagePickerService {
  /// Trả về byte ảnh gốc, hoặc null nếu người dùng huỷ.
  Future<Uint8List?> pick(PickSource source);
}

class PluginImagePickerService implements ImagePickerService {
  PluginImagePickerService([ImagePicker? picker])
    : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<Uint8List?> pick(PickSource source) async {
    final file = await _picker.pickImage(
      source: source == PickSource.camera
          ? ImageSource.camera
          : ImageSource.gallery,
    );
    return file?.readAsBytes();
  }
}
