import 'video_topic.dart';

enum GameType { tapFind, balloonPop, feedMomo, memoryMatch }

/// Một vòng chơi. Với 3 game chọn: [target] + [choices] (3 lựa chọn, gồm cả target).
/// Với memoryMatch: [pairs] (3 từ → 6 thẻ).
class QuizRound {
  const QuizRound.pick({
    required this.type,
    required TopicWord this.target,
    required this.choices,
  }) : pairs = const [];

  const QuizRound.memory({required this.pairs})
    : type = GameType.memoryMatch,
      target = null,
      choices = const [];

  final GameType type;
  final TopicWord? target;
  final List<TopicWord> choices;
  final List<TopicWord> pairs;
}

class RoundOutcome {
  const RoundOutcome({required this.firstTry});

  /// Đúng ngay lần đầu (memoryMatch: số lần lật sai ≤ 2).
  final bool firstTry;
}

class QuizResult {
  const QuizResult({
    required this.stars,
    required this.firstTryCount,
    required this.total,
  });

  final int stars;
  final int firstTryCount;
  final int total;
}
