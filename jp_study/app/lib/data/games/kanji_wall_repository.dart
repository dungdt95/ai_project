import '../content_db/content_database.dart' show KanjiRow;
import '../progress_db/progress_database.dart';
import 'game_content_repository.dart';
import 'kanji_wall.dart';
import 'speed_match.dart';

/// Kết hợp Kanji của gói (`content.db`) với thẻ SRS (`progress.db`) cho Bức tường Kanji và nguồn trò Ghép 60 s.
/// Chỉ ĐỌC `srs_cards`, không bao giờ ghi (DEV_RULES §8.1).
class KanjiWallRepository {
  KanjiWallRepository({required this.content, required this.progress});

  final GameContentRepository content;
  final ProgressDatabase progress;

  Future<Map<String, SrsCardRow>> _kanjiCards() async {
    final rows = await (progress.select(progress.srsCards)..where((t) => t.itemType.equals('kanji'))).get();
    return {for (final r in rows) r.itemUid: r};
  }

  /// Mọi chữ Kanji của gói (hoặc mọi gói đang bật) kèm mức nhớ.
  Future<List<KanjiWallEntry>> entries({String? packId}) async {
    final cards = await _kanjiCards();
    return [
      for (final k in await content.kanjis(packId: packId))
        KanjiWallEntry(
          uid: k.uid,
          character: k.character,
          hanViet: k.hanViet,
          meaning: k.meaningVi,
          tier: classifyKanji(state: cards[k.uid]?.state, stability: cards[k.uid]?.stability),
        ),
    ];
  }

  /// Tóm tắt theo gói đang bật (`packId -> số chữ theo mức`).
  Future<Map<String, KanjiWallSummary>> summaryByPack() async {
    final cards = await _kanjiCards();
    final byPack = <String, List<KanjiTier>>{};
    for (final k in await content.kanjis()) {
      byPack
          .putIfAbsent(k.packId, () => [])
          .add(classifyKanji(state: cards[k.uid]?.state, stability: cards[k.uid]?.stability));
    }
    return {for (final e in byPack.entries) e.key: KanjiWallSummary.of(e.value)};
  }

  /// Nguồn trò Ghép 60 s: Kanji đã có thẻ ôn; nếu chưa đủ [matchPairsPerBoard] chữ thì lấy thêm Kanji của các bài
  /// "đã mở" (bài có ít nhất một mục — từ vựng/Kanji/ngữ pháp — đã vào ôn tập). Nhãn = Hán-Việt, thiếu thì nghĩa.
  Future<List<MatchCard>> matchPool({String? packId}) async {
    final kanjis = await content.kanjis(packId: packId);
    final cards = await _kanjiCards();
    MatchCard card(KanjiRow k) => MatchCard(
      uid: k.uid,
      character: k.character,
      label: (k.hanViet?.trim().isNotEmpty ?? false) ? k.hanViet!.trim() : k.meaningVi,
    );
    final inSrs = uniqueMatchPool([
      for (final k in kanjis)
        if (cards.containsKey(k.uid)) card(k),
    ]);
    if (inSrs.length >= matchPairsPerBoard) return inSrs;

    final allCards = await progress.select(progress.srsCards).get();
    final srsUids = {for (final c in allCards) c.itemUid};
    final opened = <String>{};
    for (final lessons in (await content.lessonsByPack(packId: packId)).values) {
      for (final l in lessons) {
        if (l.itemUids.any(srsUids.contains)) opened.add(l.uid);
      }
    }
    return uniqueMatchPool([
      for (final k in kanjis)
        if ((cards.containsKey(k.uid)) || opened.contains(k.lessonUid)) card(k),
    ]);
  }
}
