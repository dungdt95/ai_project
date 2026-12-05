import 'dart:math';

import '../models/quiz_models.dart';
import '../models/video_topic.dart';

/// Chế độ phiên: trộn 3 kiểu game hoặc 6 vòng cùng 1 kiểu.
class QuizMode {
  const QuizMode.mixed() : single = null;
  const QuizMode.single(GameType this.single);

  final GameType? single;
  bool get isMixed => single == null;
}

class QuizGenerator {
  QuizGenerator({Random? random}) : _random = random ?? Random();

  final Random _random;

  static const int defaultRounds = 6;
  static const int maxMemoryRounds = 2;
  static const int memoryPairs = 3;

  List<QuizRound> generate(
    List<TopicWord> words, {
    QuizMode mode = const QuizMode.mixed(),
    int rounds = defaultRounds,
  }) {
    if (words.length < memoryPairs) {
      throw ArgumentError('Cần ít nhất $memoryPairs từ vựng để tạo vòng chơi.');
    }
    if (rounds <= 0) return const [];
    final types = _planTypes(mode, rounds);
    final targets = _TargetPicker(words, _random);
    final result = <QuizRound>[];
    for (final type in types) {
      if (type == GameType.memoryMatch) {
        final pool = List.of(words)..shuffle(_random);
        result.add(QuizRound.memory(pairs: pool.take(memoryPairs).toList()));
      } else {
        final target = targets.next();
        final others = words.where((w) => w.id != target.id).toList()
          ..shuffle(_random);
        final choices = [target, ...others.take(2)]..shuffle(_random);
        result.add(
          QuizRound.pick(type: type, target: target, choices: choices),
        );
      }
    }
    return result;
  }

  List<GameType> _planTypes(QuizMode mode, int rounds) {
    final single = mode.single;
    if (single != null) return List.filled(rounds, single);

    final chosen = List.of(GameType.values)..shuffle(_random);
    final kinds = chosen.take(3).toList();
    final counts = {for (final k in kinds) k: rounds ~/ 3};
    for (var i = 0; i < rounds % 3; i++) {
      final k = kinds[(i + _random.nextInt(3)) % 3];
      counts[k] = counts[k]! + 1;
    }
    // Giới hạn memoryMatch, chuyển phần dư sang kiểu khác.
    final memCount = counts[GameType.memoryMatch];
    if (memCount != null && memCount > maxMemoryRounds) {
      final extra = memCount - maxMemoryRounds;
      counts[GameType.memoryMatch] = maxMemoryRounds;
      final others = kinds.where((k) => k != GameType.memoryMatch).toList();
      for (var i = 0; i < extra; i++) {
        final k = others[i % others.length];
        counts[k] = counts[k]! + 1;
      }
    }

    // Xếp tham lam: luôn lấy kiểu còn nhiều nhất khác kiểu liền trước (hòa → ngẫu nhiên).
    final seq = <GameType>[];
    GameType? prev;
    while (seq.length < rounds) {
      final candidates = counts.entries
          .where((e) => e.value > 0 && e.key != prev)
          .toList();
      if (candidates.isEmpty) {
        // Bất khả kháng (vd. quá ít kiểu): chấp nhận lặp.
        final any = counts.entries.firstWhere((e) => e.value > 0);
        seq.add(any.key);
        counts[any.key] = any.value - 1;
        prev = any.key;
        continue;
      }
      final maxV = candidates.map((e) => e.value).reduce(max);
      final best = candidates.where((e) => e.value == maxV).toList();
      final pick = best[_random.nextInt(best.length)].key;
      seq.add(pick);
      counts[pick] = counts[pick]! - 1;
      prev = pick;
    }
    return seq;
  }

  /// Q8: ≥80% → 3 sao, ≥50% → 2 sao, còn lại 1 sao (hoàn thành luôn ≥ 1 sao).
  static int scoreStars(int firstTry, int total) {
    if (total <= 0) return 1;
    final f = firstTry.clamp(0, total);
    if (f * 10 >= total * 8) return 3;
    if (f * 2 >= total) return 2;
    return 1;
  }

  static QuizResult summarize(List<RoundOutcome> outcomes) {
    final firstTry = outcomes.where((o) => o.firstTry).length;
    return QuizResult(
      stars: scoreStars(firstTry, outcomes.length),
      firstTryCount: firstTry,
      total: outcomes.length,
    );
  }

  /// Q7: memoryMatch được tính "đúng lần đầu" nếu số lần lật sai ≤ 2.
  static bool memoryFirstTry(int wrongFlips) => wrongFlips <= 2;
}

/// Chọn từ đích không lặp lại cho tới khi hết lượt; khi cạn thì xáo lại, tránh lặp liền kề.
class _TargetPicker {
  _TargetPicker(this._words, this._random);

  final List<TopicWord> _words;
  final Random _random;
  final List<TopicWord> _queue = [];
  TopicWord? _last;

  TopicWord next() {
    if (_queue.isEmpty) {
      _queue.addAll(List.of(_words)..shuffle(_random));
      if (_words.length > 1 && _queue.last.id == _last?.id) {
        final swap = _queue.removeLast();
        _queue.insert(0, swap);
      }
    }
    final w = _queue.removeLast();
    _last = w;
    return w;
  }
}
