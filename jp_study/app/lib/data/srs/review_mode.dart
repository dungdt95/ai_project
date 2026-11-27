import 'dart:convert' show utf8;

/// Chế độ hiển thị của một thẻ ôn (M7.2). Chỉ đổi cách hỏi, không đổi lịch FSRS.
enum ReviewMode {
  flip('Lật thẻ'),
  cloze('Điền khuyết'),
  listen('Nghe'),
  typing('Gõ kana');

  const ReviewMode(this.label);

  final String label;
}

/// FNV-1a 32 bit: ổn định giữa các lần chạy/máy (khác `String.hashCode`), dùng để chọn chế độ tất định.
int stableHash(String s) {
  var h = 0x811C9DC5;
  for (final byte in utf8.encode(s)) {
    h ^= byte;
    h = (h * 0x01000193) & 0xFFFFFFFF;
  }
  return h;
}

/// Chọn chế độ cho thẻ theo bảng M7.2 (hàm thuần, tất định theo `(type, reps, uid, cài đặt, dữ liệu có sẵn)`):
///
/// ```
/// vocab:   reps 0–1 → flip | 2–3 → cloze (nếu [hasCloze]) | ≥4 → listen (nếu [hasAudio])
///          [typingEnabled] và (reps + hash(uid)) chẵn → typing thay cho listen (reps ≥ 4)
/// kanji:   flip
/// grammar: reps ≥ 1 và [hasCloze] → cloze; còn lại flip
/// note:    flip
/// [modesEnabled] = false → luôn flip. Nhánh thiếu dữ liệu → flip.
/// ```
ReviewMode chooseReviewMode({
  required String type,
  required int reps,
  required String uid,
  required bool modesEnabled,
  required bool typingEnabled,
  required bool hasCloze,
  required bool hasAudio,
}) {
  if (!modesEnabled) return ReviewMode.flip;
  switch (type) {
    case 'vocab':
      if (reps <= 1) return ReviewMode.flip;
      if (reps <= 3) return hasCloze ? ReviewMode.cloze : ReviewMode.flip;
      if (typingEnabled && (reps + stableHash(uid)).isEven) return ReviewMode.typing;
      return hasAudio ? ReviewMode.listen : ReviewMode.flip;
    case 'grammar':
      return reps >= 1 && hasCloze ? ReviewMode.cloze : ReviewMode.flip;
    default:
      return ReviewMode.flip;
  }
}
