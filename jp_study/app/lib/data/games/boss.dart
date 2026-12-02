import 'dart:math';

import 'package:jpack_core/jpack_core.dart';

import '../quiz/quiz_generator.dart';
import '../quiz/quiz_item.dart';

/// Đấu Boss (M9.5). Gói không có khái niệm "Phần" nên định nghĩa: cụm [bossClusterSize] bài liên tiếp theo
/// `order_index` trong một gói (cụm cuối có thể ngắn hơn).
const bossClusterSize = 5;
const bossQuestionCount = 15;

/// Số câu bài tập của gói tối đa trong đề (phần còn lại là Quick Quiz; thiếu quiz thì bù thêm câu bài tập).
const bossExerciseShare = 5;

/// Mở khoá khi ≥ 80% mục của cụm đã có thẻ SRS; chinh phục khi đúng ≥ 80% số câu.
const bossRatioPercent = 80;

class BossLesson {
  const BossLesson({required this.uid, required this.title, required this.orderIndex, required this.itemUids});

  final String uid, title;
  final int orderIndex;

  /// uid từ vựng + Kanji + ngữ pháp của bài.
  final Set<String> itemUids;
}

class BossCluster {
  const BossCluster({required this.packId, required this.index, required this.lessons});

  final String packId;

  /// Số thứ tự "Phần k" (bắt đầu từ 1).
  final int index;
  final List<BossLesson> lessons;

  Set<String> get itemUids => {for (final l in lessons) ...l.itemUids};

  /// Khoá lưu `activity_records` và hạt giống chọn câu: `boss:<pack>:<k>`.
  String get scopeKey => bossScopeKey(packId, index);

  String get title => 'Phần $index';

  String get lessonRange =>
      lessons.length == 1 ? lessons.first.title : '${lessons.first.title} … ${lessons.last.title}';
}

String bossScopeKey(String packId, int index) => 'boss:$packId:$index';

/// Chia các bài của một gói thành cụm 5 bài theo (`order_index`, `uid`).
List<BossCluster> buildBossClusters(String packId, Iterable<BossLesson> lessons, {int size = bossClusterSize}) {
  final sorted = [...lessons]
    ..sort((a, b) {
      final o = a.orderIndex.compareTo(b.orderIndex);
      return o != 0 ? o : a.uid.compareTo(b.uid);
    });
  return [
    for (var i = 0; i < sorted.length; i += size)
      BossCluster(packId: packId, index: i ~/ size + 1, lessons: sorted.sublist(i, min(i + size, sorted.length))),
  ];
}

class BossProgress {
  const BossProgress({required this.done, required this.total});

  /// Số mục của cụm đã có thẻ SRS / tổng số mục.
  final int done, total;

  bool get unlocked => total > 0 && done * 100 >= total * bossRatioPercent;
  double get fraction => total == 0 ? 0 : done / total;
}

BossProgress bossProgress(BossCluster cluster, Set<String> srsUids) {
  final items = cluster.itemUids;
  return BossProgress(done: items.where(srsUids.contains).length, total: items.length);
}

/// Đạt khi đúng ≥ 80% số câu (và có ít nhất 1 câu).
bool bossPassed(int correct, int total) => total > 0 && correct * 100 >= total * bossRatioPercent;

/// Đề Boss tất định (hạt giống = `scope_key`): tối đa [exerciseShare] câu bài tập của gói + Quick Quiz từ các mục
/// trong cụm (dùng lại [QuizGenerator.rebuild], đáp án nhiễu lấy từ [quizPool] cùng gói); thiếu quiz thì bù thêm
/// câu bài tập. [exercises] là câu luyện (không thuộc đề thi) có `linked_uids` trong cụm; chỉ nhận `mcq`/`star_order`
/// vì đó là hai kiểu `ExerciseRunner` làm được. Ít hơn [count] câu nếu nguồn không đủ.
List<Question> pickBossQuestions({
  required BossCluster cluster,
  required List<QuizItem> quizPool,
  required List<Question> exercises,
  int count = bossQuestionCount,
  int exerciseShare = bossExerciseShare,
}) {
  final rng = Random(stableSeed(cluster.scopeKey));
  final gen = QuizGenerator(rng);
  final ex = [
    for (final q in exercises)
      if (q is McqQuestion || q is StarOrderQuestion) q,
  ]..sort((a, b) => a.uid.compareTo(b.uid));
  ex.shuffle(rng);

  final items = [
    for (final i in quizPool)
      if (cluster.itemUids.contains(i.uid)) i,
  ]..sort((a, b) => a.uid.compareTo(b.uid));
  items.shuffle(rng);

  final exFirst = ex.take(min(exerciseShare, count)).toList();
  final quiz = <Question>[];
  for (final item in items) {
    if (quiz.length >= count - exFirst.length) break;
    final pool = [
      for (final i in quizPool)
        if (i.packId == item.packId) i,
    ];
    // Xoay kiểu câu theo vị trí; kiểu không đủ dữ liệu (vd Kanji không có cách đọc) thì thử kiểu khác.
    for (var k = 0; k < QuizKind.values.length; k++) {
      final q = gen.rebuild(item, pool, QuizKind.values[(quiz.length + k) % QuizKind.values.length]);
      if (q != null) {
        quiz.add(q);
        break;
      }
    }
  }
  final extra = ex.skip(exFirst.length).take(max(0, count - exFirst.length - quiz.length));
  final all = <Question>[...exFirst, ...quiz, ...extra];
  final seen = <String>{};
  return [
    for (final q in all)
      if (seen.add(q.uid)) q,
  ]..shuffle(rng);
}
