import '../../core/clock.dart';
import '../progress_db/progress_database.dart';

/// Tạo thẻ ôn tập trong `progress.db`. M2 chỉ TẠO thẻ (state = mới, đến hạn ngay);
/// lịch ôn (SrsScheduler) làm ở M3.
class SrsRepository {
  SrsRepository({required this.progress, required this.clock});

  final ProgressDatabase progress;
  final Clock clock;

  /// Thêm thẻ nếu chưa có. Trả `true` nếu thêm mới, `false` nếu đã có (không trùng).
  Future<bool> addCard(String itemUid, String itemType) {
    final now = clock.nowMs();
    return progress.addSrsCardIfAbsent(
      SrsCardsCompanion.insert(itemUid: itemUid, itemType: itemType, dueAt: now, createdAt: now),
    );
  }

  /// Thêm nhiều thẻ; trả số thẻ thực sự được thêm mới.
  Future<int> addCards(Iterable<({String uid, String type})> items) async {
    var added = 0;
    for (final i in items) {
      if (await addCard(i.uid, i.type)) added++;
    }
    return added;
  }

  /// `item_uid` của mọi thẻ hiện có (cập nhật theo thời gian thực).
  Stream<Set<String>> watchCardUids() => progress.watchSrsItemUids();
}
