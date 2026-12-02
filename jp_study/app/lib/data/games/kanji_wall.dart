import '../srs/srs_scheduler.dart';

/// Mức nhớ của một chữ Kanji trên Bức tường Kanji (M9.1).
enum KanjiTier {
  /// Chưa có thẻ ôn hoặc thẻ còn mới.
  unseen('Chưa học'),

  /// Đang học/học lại, hoặc đã vào ôn tập nhưng stability ≤ 7 ngày.
  learning('Đang học'),

  /// Ôn tập và stability > 7 ngày: coi là "đã nhớ".
  recalled('Đã nhớ'),

  /// Ôn tập và stability > 30 ngày.
  mastered('Nhớ lâu');

  const KanjiTier(this.label);

  final String label;
}

/// Ngưỡng stability (ngày, FSRS) cho "đã nhớ" và "nhớ lâu". Dùng so sánh `>` (đúng 7/30 chưa đạt).
const recalledStabilityDays = 7.0;
const masteredStabilityDays = 30.0;

/// Phân loại một Kanji theo thẻ SRS ([state]/[stability] = null khi chưa có thẻ). Thuần, không đụng DB.
KanjiTier classifyKanji({required int? state, required double? stability}) {
  if (state == null || state == SrsStates.newCard) return KanjiTier.unseen;
  if (state != SrsStates.review) return KanjiTier.learning; // learning | relearning
  final s = stability ?? 0;
  if (s > masteredStabilityDays) return KanjiTier.mastered;
  if (s > recalledStabilityDays) return KanjiTier.recalled;
  return KanjiTier.learning;
}

/// Một ô trên tường.
class KanjiWallEntry {
  const KanjiWallEntry({
    required this.uid,
    required this.character,
    required this.hanViet,
    required this.meaning,
    required this.tier,
  });

  final String uid, character, meaning;
  final String? hanViet;
  final KanjiTier tier;
}

/// Đếm theo mức; "đã nhớ" = recalled + mastered (stability > 7 ngày) — số hiện ở Home.
class KanjiWallSummary {
  const KanjiWallSummary(this.counts);

  factory KanjiWallSummary.of(Iterable<KanjiTier> tiers) {
    final c = {for (final t in KanjiTier.values) t: 0};
    for (final t in tiers) {
      c[t] = c[t]! + 1;
    }
    return KanjiWallSummary(c);
  }

  final Map<KanjiTier, int> counts;

  int get total => counts.values.fold(0, (a, b) => a + b);
  int get remembered => (counts[KanjiTier.recalled] ?? 0) + (counts[KanjiTier.mastered] ?? 0);

  /// Phủ xanh 100%: mọi chữ đã nhớ (dùng cho huy hiệu M11).
  bool get isComplete => total > 0 && remembered == total;
}
