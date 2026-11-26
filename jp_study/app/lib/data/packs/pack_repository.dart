import '../content_db/content_database.dart';
import 'pack_storage.dart';

/// Quản lý gói đã cài: danh sách, bật/tắt, xoá. Không có tham chiếu tới `progress.db`
/// nên không thể làm mất tiến độ học (DEV_RULES §2.2).
class PackRepository {
  PackRepository({required this.content, required this.storage});

  final ContentDatabase content;
  final PackStorage storage;

  Stream<List<PackRow>> watchInstalled() => content.watchPacks();

  Future<List<PackRow>> installed() => content.allPacks();

  /// Tắt gói = ẩn nội dung khỏi các màn học (M2+ lọc theo [ContentDatabase.enabledPackIds]); dữ liệu giữ nguyên.
  Future<void> setEnabled(String packId, bool enabled) => content.setPackEnabled(packId, enabled);

  /// Xoá content + media của gói. Tiến độ (`progress.db`) giữ nguyên, theo `uid`.
  Future<void> remove(String packId) async {
    await content.transaction(() => content.deletePackData(packId));
    final live = storage.packDir(packId);
    final old = storage.oldDir(packId);
    tryDeleteDir(old);
    if (live.existsSync()) {
      try {
        live.renameSync(old.path); // đổi tên trước để lỡ xoá dở cũng không còn là thư mục "đang dùng"
      } on Exception {
        tryDeleteDir(live);
        return;
      }
    }
    tryDeleteDir(old); // nếu lỗi, lần khởi động sau cleanupLeftovers sẽ dọn
  }
}
