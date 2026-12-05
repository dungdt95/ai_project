import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum PickSource { camera, gallery }

/// Chọn/chụp ảnh. Đặt sau interface để widget test thay bằng bản giả.
abstract class ImagePickerService {
  /// Trả về byte ảnh gốc, hoặc null nếu người dùng huỷ.
  Future<Uint8List?> pick(PickSource source);
}

/// Ảnh khôi phục sau khi Android huỷ activity lúc đang mở camera.
class LostPhoto {
  const LostPhoto(this.bytes, {this.slotId});

  final Uint8List bytes;

  /// Ô ảnh đang chụp dở nếu biết; null → coi là "ảnh khác".
  final String? slotId;
}

/// Khôi phục ảnh bị mất khi Android huỷ activity (ImagePicker.retrieveLostData).
/// Tách khỏi [ImagePickerService] để các bản giả chỉ-chọn-ảnh không phải cài đặt.
abstract interface class LostPhotoSource {
  /// Ghi nhớ lượt chụp đang mở để khôi phục đúng ô sau khi activity bị huỷ.
  Future<void> rememberPending({required String checkId, String? slotId});

  Future<void> clearPending();

  /// Ảnh bị mất của [checkId]; null nếu không có hoặc thuộc lượt kiểm tra khác.
  Future<LostPhoto?> retrieveLost({required String checkId});
}

class PluginImagePickerService implements ImagePickerService, LostPhotoSource {
  PluginImagePickerService([ImagePicker? picker, this._prefs])
    : _picker = picker ?? ImagePicker();

  static const String _pendingKey = 'pending_capture';

  final ImagePicker _picker;
  final SharedPreferences? _prefs;

  @override
  Future<Uint8List?> pick(PickSource source) async {
    final file = await _picker.pickImage(
      source: source == PickSource.camera
          ? ImageSource.camera
          : ImageSource.gallery,
    );
    return file?.readAsBytes();
  }

  @override
  Future<void> rememberPending({
    required String checkId,
    String? slotId,
  }) async {
    await _prefs?.setStringList(_pendingKey, [checkId, slotId ?? '']);
  }

  @override
  Future<void> clearPending() async {
    await _prefs?.remove(_pendingKey);
  }

  @override
  Future<LostPhoto?> retrieveLost({required String checkId}) async {
    final pending = _prefs?.getStringList(_pendingKey);
    final pendingCheck = pending != null && pending.isNotEmpty
        ? pending.first
        : null;
    // Ảnh của lượt kiểm tra khác: để màn đó tự nhận.
    if (pendingCheck != null && pendingCheck != checkId) return null;
    try {
      final res = await _picker.retrieveLostData();
      if (res.isEmpty) {
        await clearPending();
        return null;
      }
      final file =
          res.file ??
          (res.files?.isNotEmpty ?? false ? res.files?.first : null);
      if (file == null) {
        debugPrint('Không khôi phục được ảnh bị mất: ${res.exception}');
        await clearPending();
        return null;
      }
      final bytes = await file.readAsBytes();
      final slot =
          pending != null && pending.length > 1 && pending[1].isNotEmpty
          ? pending[1]
          : null;
      await clearPending();
      return LostPhoto(bytes, slotId: slot);
    } on Object catch (e) {
      debugPrint('Lỗi khôi phục ảnh bị mất: $e');
      return null;
    }
  }
}
