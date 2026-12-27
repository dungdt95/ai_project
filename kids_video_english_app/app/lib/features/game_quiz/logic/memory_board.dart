import 'dart:math';

import '../../../domain/models/video_topic.dart';

class MemoryCardData {
  const MemoryCardData({required this.word, required this.copy});

  final TopicWord word;

  /// 0 hoặc 1: phân biệt hai thẻ cùng một từ.
  final int copy;

  String get id => '${word.id}_$copy';
}

enum FlipResult { ignored, first, match, mismatch }

/// Trạng thái bàn lật thẻ (logic thuần).
class MemoryBoard {
  MemoryBoard(List<TopicWord> pairs, Random random)
    : cards = [
        for (final w in pairs) ...[
          MemoryCardData(word: w, copy: 0),
          MemoryCardData(word: w, copy: 1),
        ],
      ]..shuffle(random);

  final List<MemoryCardData> cards;
  final Set<int> matched = {};
  final List<int> faceUp = [];
  int wrong = 0;

  /// Từ của thẻ đầu tiên trong lần lật sai gần nhất (dùng làm gợi ý).
  String? lastMismatchWordId;

  bool get complete => matched.length == cards.length;

  bool isFaceUp(int i) => faceUp.contains(i) || matched.contains(i);

  FlipResult flip(int i) {
    if (i < 0 || i >= cards.length || isFaceUp(i) || faceUp.length >= 2) {
      return FlipResult.ignored;
    }
    faceUp.add(i);
    if (faceUp.length == 1) return FlipResult.first;
    final a = faceUp[0];
    if (cards[a].word.id == cards[i].word.id) {
      matched
        ..add(a)
        ..add(i);
      faceUp.clear();
      return FlipResult.match;
    }
    wrong++;
    lastMismatchWordId = cards[a].word.id;
    return FlipResult.mismatch;
  }

  /// Úp lại hai thẻ vừa lật sai.
  void hideMismatch() => faceUp.clear();
}
