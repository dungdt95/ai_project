import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/lyrics_repo.dart';
import '../domain/lyrics_data.dart';

final lyricsRepoProvider = Provider<LyricsRepo>((_) => LyricsRepo());

/// Quản lý lời bài hát offline (Map songId -> LyricsEntry), đồng bộ với Hive.
class LyricsNotifier extends StateNotifier<Map<String, LyricsEntry>> {
  LyricsNotifier(this._repo) : super(_repo.loadAll());

  final LyricsRepo _repo;

  Future<void> save(String songId, LyricsEntry entry) async {
    final stamped = entry.updatedAtMs != null
        ? entry
        : entry.copyWith(updatedAtMs: DateTime.now().millisecondsSinceEpoch);
    // Cập nhật state đồng bộ trước khi ghi Hive để bấm +/- liên tục không bị mất lượt.
    state = {...state, songId: stamped};
    await _repo.save(songId, stamped);
  }

  Future<void> adjustOffset(String songId, int deltaMs) async {
    final cur = state[songId];
    if (cur == null) return;
    final next = cur.copyWith(
      offsetMs: (cur.offsetMs + deltaMs).clamp(-60000, 60000),
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    await save(songId, next);
  }

  Future<void> resetOffset(String songId) async {
    final cur = state[songId];
    if (cur == null) return;
    await save(
      songId,
      cur.copyWith(
        offsetMs: 0,
        updatedAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  Future<void> setUseSynced(String songId, bool useSynced) async {
    final cur = state[songId];
    if (cur == null) return;
    await save(
      songId,
      cur.copyWith(
        useSynced: useSynced,
        updatedAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  Future<void> delete(String songId) async {
    await _repo.delete(songId);
    final next = Map<String, LyricsEntry>.from(state)..remove(songId);
    state = next;
  }

  /// Nạp lại toàn bộ lời bài hát từ Hive (dùng sau khi phục hồi bản sao lưu).
  void reloadFromHive() {
    state = _repo.loadAll();
  }
}

final lyricsProvider =
    StateNotifierProvider<LyricsNotifier, Map<String, LyricsEntry>>((ref) {
  return LyricsNotifier(ref.read(lyricsRepoProvider));
});
