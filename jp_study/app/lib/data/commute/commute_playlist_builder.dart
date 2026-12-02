import 'commute_models.dart';

/// Thẻ SRS rút gọn để chọn nguồn playlist (tách khỏi Drift để test thuần).
class CommuteCard {
  const CommuteCard({required this.uid, required this.type, required this.lapses, required this.dueAt});

  final String uid, type;
  final int lapses, dueAt;
}

/// Ngưỡng "hay quên": quên từ 2 lần trở lên.
const forgetfulLapses = 2;

bool _speakable(String type) => type == 'vocab' || type == 'grammar';

/// Thẻ hay quên: `lapses >= 2` hoặc nằm trong Sổ lỗi sai chưa giải quyết ([mistakeUids]); chỉ vocab/grammar.
/// Quên nhiều nhất trước, hoà thì theo uid (tất định).
List<String> pickForgetfulUids(Iterable<CommuteCard> cards, Set<String> mistakeUids) {
  final out = [
    for (final c in cards)
      if (_speakable(c.type) && (c.lapses >= forgetfulLapses || mistakeUids.contains(c.uid))) c,
  ]..sort((a, b) => a.lapses != b.lapses ? b.lapses.compareTo(a.lapses) : a.uid.compareTo(b.uid));
  return [for (final c in out) c.uid];
}

/// Thẻ đến hạn tại [nowMs]: đến hạn sớm nhất trước, hoà thì theo uid; chỉ vocab/grammar.
List<String> pickDueUids(Iterable<CommuteCard> cards, int nowMs) {
  final out = [
    for (final c in cards)
      if (_speakable(c.type) && c.dueAt <= nowMs) c,
  ]..sort((a, b) => a.dueAt != b.dueAt ? a.dueAt.compareTo(b.dueAt) : a.uid.compareTo(b.uid));
  return [for (final c in out) c.uid];
}

/// Dựng playlist từ [items] theo đúng thứ tự đưa vào:
/// `[audio từ] → nghỉ → [TTS nghĩa vi] → [audio ví dụ]`. Bước thiếu file (không resolve được) bị bỏ; khoảng nghỉ
/// chỉ có khi có audio từ VÀ còn bước phía sau. Mục không còn bước nào thì bị bỏ. uid trùng chỉ giữ lần đầu.
CommutePlaylist buildCommutePlaylist(
  Iterable<CommuteItem> items, {
  required AudioResolver resolve,
  int maxEntries = commuteMaxItems,
}) {
  final seen = <String>{};
  final entries = <CommuteEntry>[];
  for (final item in items) {
    if (entries.length >= maxEntries) break;
    if (!seen.add(item.uid)) continue;
    final word = resolve(item.mediaDir, item.wordAudioRef);
    final example = resolve(item.mediaDir, item.exampleAudioRef);
    final meaning = item.meaningVi.trim();
    final tail = <CommuteStep>[if (meaning.isNotEmpty) SpeakStep(meaning), if (example != null) AudioStep(example)];
    final steps = <CommuteStep>[
      if (word != null) AudioStep(word),
      if (word != null && tail.isNotEmpty) const GapStep(),
      ...tail,
    ];
    if (steps.isEmpty) continue;
    entries.add(CommuteEntry(uid: item.uid, title: item.label, meaning: meaning, steps: steps));
  }
  return CommutePlaylist(entries);
}
