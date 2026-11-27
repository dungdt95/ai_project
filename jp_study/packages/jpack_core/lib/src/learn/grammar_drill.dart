import 'dart:math';

import '../models/grammar_extras.dart';
import '../ruby/ruby.dart';
import 'stable_seed.dart';

/// Câu trả lời của người học cho một [MiniDrill]; kiểu phải khớp kiểu drill.
sealed class DrillAnswer {
  const DrillAnswer();
}

/// Các mảnh người học đã xếp, theo thứ tự (chữ gốc của mảnh, không phải chỉ số — mảnh trùng chữ đổi chỗ vẫn đúng).
class BuildAnswer extends DrillAnswer {
  const BuildAnswer(this.placed);
  final List<String> placed;
}

class ClozeAnswer extends DrillAnswer {
  const ClozeAnswer(this.optionIndex);
  final int optionIndex;
}

/// Mảnh người học cho là sai ([chunkIndex]) và cách sửa đã chọn ([correction]).
class SpotErrorAnswer extends DrillAnswer {
  const SpotErrorAnswer(this.chunkIndex, this.correction);
  final int chunkIndex;
  final String? correction;
}

/// Chấm một drill. Thuần, tất định. Sai kiểu câu trả lời → sai.
bool scoreDrill(MiniDrill drill, DrillAnswer answer) {
  switch ((drill, answer)) {
    case (BuildDrill d, BuildAnswer a):
      if (a.placed.length != d.chunks.length) return false;
      for (var i = 0; i < d.chunks.length; i++) {
        if (a.placed[i] != d.chunks[i]) return false;
      }
      return true;
    case (ClozeDrill d, ClozeAnswer a):
      return a.optionIndex == d.correctIndex && a.optionIndex >= 0 && a.optionIndex < d.options.length;
    case (SpotErrorDrill d, SpotErrorAnswer a):
      return a.chunkIndex == d.errorIndex && a.correction == d.correction;
    default:
      return false;
  }
}

/// Uid của drill trong Mistake Bank: `drill:<grammar_uid>:<index>` (index trong `mini_drills`).
String drillUid(String grammarUid, int index) => 'drill:$grammarUid:$index';

/// Phân tích [drillUid]; `null` nếu không đúng dạng.
({String grammarUid, int index})? parseDrillUid(String uid) {
  final m = RegExp(r'^drill:([a-z0-9][a-z0-9_]*):(\d+)$').firstMatch(uid);
  if (m == null) return null;
  final index = int.tryParse(m.group(2)!);
  return index == null ? null : (grammarUid: m.group(1)!, index: index);
}

List<T> _shuffled<T>(List<T> items, int seed) => List<T>.of(items)..shuffle(Random(seed));

/// Thứ tự HIỂN THỊ các mảnh của [drill] (hoán vị các chỉ số của `chunks`), tất định theo [seedKey]
/// và luôn khác thứ tự gốc (trừ khi mọi mảnh giống nhau).
List<int> buildDisplayOrder(BuildDrill drill, String seedKey) {
  final n = drill.chunks.length;
  final identity = List<int>.generate(n, (i) => i);
  bool sameAsOriginal(List<int> order) {
    for (var i = 0; i < n; i++) {
      if (drill.chunks[order[i]] != drill.chunks[i]) return false;
    }
    return true;
  }

  final base = stableSeed(seedKey);
  for (var attempt = 0; attempt < 8; attempt++) {
    final order = _shuffled(identity, base + attempt);
    if (!sameAsOriginal(order)) return order;
  }
  final rotated = [...identity.skip(1), ...identity.take(1)];
  return n > 1 && !sameAsOriginal(rotated) ? rotated : identity;
}

String _plain(String s) => (tryParseRuby(s) == null ? s : stripRuby(s)).trim();

/// Các lựa chọn sửa lỗi cho [drill] (gồm `correction` + tối đa 3 nhiễu), đã trộn tất định theo [seedKey].
/// Nhiễu lấy từ lựa chọn cloze, đáp án sửa của drill khác, các mảnh ngắn của drill khác trong cùng mẫu
/// ([extras]); thiếu thì bù bằng chính mảnh sai. Luôn khác nhau và có đúng một `correction`.
List<String> spotErrorOptions(SpotErrorDrill drill, GrammarExtras extras, String seedKey) {
  final seed = stableSeed(seedKey);
  final correctPlain = _plain(drill.correction);
  final wrong = drill.errorIndex >= 0 && drill.errorIndex < drill.sentenceChunks.length
      ? drill.sentenceChunks[drill.errorIndex]
      : null;
  final seen = <String>{correctPlain};
  final distractors = <String>[];
  // Đáp án không có dấu câu thì nhiễu cũng không được có (tránh lộ đáp án và loại cả câu dài).
  final allowPeriod = correctPlain.contains('。');

  bool take(String s) {
    final p = _plain(s);
    if (p.isEmpty || (!allowPeriod && p.contains('。')) || !seen.add(p)) return false;
    distractors.add(s);
    return true;
  }

  final options = <String>[];
  final corrections = <String>[];
  final shortChunks = <String>[];
  for (final d in extras.miniDrills) {
    switch (d) {
      case ClozeDrill():
        options.addAll(d.options);
      case SpotErrorDrill():
        if (!identical(d, drill)) corrections.add(d.correction);
        shortChunks.addAll(d.sentenceChunks);
      case BuildDrill():
        shortChunks.addAll(d.chunks);
    }
  }
  final wrongPlain = wrong == null ? null : _plain(wrong);
  // Mảnh nhiễu phải ngắn tương đương đáp án để không lộ đáp án; mảnh sai gốc để dành làm phương án cuối.
  final maxLen = max(correctPlain.length + 2, 4);
  final pool = [
    ..._shuffled(options, seed),
    ..._shuffled(corrections, seed + 1),
    ..._shuffled([
      for (final c in shortChunks)
        if (_plain(c).length <= maxLen && _plain(c) != wrongPlain) c,
    ], seed + 2),
  ];
  for (final s in pool) {
    if (distractors.length >= 3) break;
    take(s);
  }
  if (distractors.length < 3 && wrong != null) take(wrong);
  return _shuffled([drill.correction, ...distractors], seed + 3);
}
