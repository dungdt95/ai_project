import 'dart:typed_data';

import '../repositories/tenant_repository.dart';
import 'media_store.dart';

/// Lưu ảnh giấy tờ (CCCD, hợp đồng) cục bộ dưới `media/docs/`.
/// Mỗi lần chụp là một file mới (tên có dấu thời gian) nên không bị cache ảnh cũ.
/// Ảnh KHÔNG gửi cho AI.
class DocPhotoService {
  static const String folder = 'docs';

  /// Cạnh dài tối đa khi nén ảnh giấy tờ.
  static const int maxSide = 1600;

  final MediaStore store;
  DocPhotoService({MediaStore? store}) : store = store ?? MediaStore.instance;

  static String _kind(TenantDoc d) {
    switch (d) {
      case TenantDoc.idFront:
        return 'idfront';
      case TenantDoc.idBack:
        return 'idback';
      case TenantDoc.contract:
        return 'contract';
    }
  }

  /// Tên file: `t<tenantId>_<loai>_<stamp>.jpg`.
  static String tenantFileName(int tenantId, TenantDoc d, int stamp) =>
      't${tenantId}_${_kind(d)}_$stamp.jpg';

  /// Tên file: `m<memberId>_<front|back>_<stamp>.jpg`.
  static String memberFileName(int memberId, bool front, int stamp) =>
      'm${memberId}_${front ? 'front' : 'back'}_$stamp.jpg';

  Future<String> saveTenantDoc(int tenantId, TenantDoc d, Uint8List bytes) =>
      store.saveImage(bytes, folder,
          fileName: tenantFileName(
              tenantId, d, DateTime.now().microsecondsSinceEpoch));

  Future<String> saveMemberDoc(int memberId, bool front, Uint8List bytes) =>
      store.saveImage(bytes, folder,
          fileName: memberFileName(
              memberId, front, DateTime.now().microsecondsSinceEpoch));
}
