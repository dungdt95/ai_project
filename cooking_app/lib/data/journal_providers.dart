import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/services/journal_photo_store.dart';
import '../models/journal_entry.dart';
import 'journal_repository.dart';
import 'journal_service.dart';
import 'providers.dart';

/// Được override trong main() (thư mục app thật) hoặc trong test (thư mục tạm).
final journalPhotoStoreProvider = Provider<JournalPhotoStore>(
  (ref) =>
      throw UnimplementedError('journalPhotoStoreProvider chưa được override'),
);

final journalRepositoryProvider = Provider<JournalRepository>(
  (ref) => JournalRepository(ref.watch(appDatabaseProvider)),
);

final journalServiceProvider = Provider<JournalService>(
  (ref) => JournalService(
    repo: ref.watch(journalRepositoryProvider),
    photos: ref.watch(journalPhotoStoreProvider),
    ai: ref.watch(recipeAiServiceProvider),
    images: ref.watch(imageServiceProvider),
  ),
);

/// Tăng mỗi khi nhật ký đổi (lưu/sửa/xoá/khôi phục) để các màn tải lại.
class JournalRevision extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final journalRevisionProvider = NotifierProvider<JournalRevision, int>(
  JournalRevision.new,
);

final journalListProvider = FutureProvider.autoDispose<List<JournalEntry>>((
  ref,
) {
  ref.watch(journalRevisionProvider);
  ref.watch(recipeRevisionProvider); // lần nấu mới ghi khi thoát Cooking Mode
  return ref.watch(journalRepositoryProvider).list();
});

final journalEntryProvider = FutureProvider.autoDispose
    .family<JournalEntry?, int>((ref, id) {
      ref.watch(journalRevisionProvider);
      return ref.watch(journalRepositoryProvider).getById(id);
    });

/// "Lần nấu gần nhất" của một món (null nếu chưa nấu lần nào).
final lastCookedProvider = FutureProvider.autoDispose
    .family<JournalEntry?, String>((ref, recipeId) {
      ref.watch(journalRevisionProvider);
      ref.watch(recipeRevisionProvider);
      return ref.watch(journalRepositoryProvider).latestFor(recipeId);
    });

/// Số lần nấu trong 7 ngày gần nhất (Home).
final cookedLast7DaysProvider = FutureProvider.autoDispose<int>((ref) {
  ref.watch(journalRevisionProvider);
  ref.watch(recipeRevisionProvider);
  final since = ref
      .watch(clockProvider)
      .now()
      .subtract(const Duration(days: 7))
      .millisecondsSinceEpoch;
  return ref.watch(journalRepositoryProvider).countSince(since);
});
