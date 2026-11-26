import '../models/exam.dart';
import '../models/manifest.dart';
import '../models/question.dart';
import '../scoring/jlpt_standards.dart';
import 'context.dart';

const _examFile = 'data/exams.json';
const _questionFile = 'data/questions.json';

/// Tổng điểm tối đa của mọi nhóm điểm trong một đề (thang JLPT).
const examTotalMax = 180;

void checkExams(ValidationContext c, List<Exam> exams) {
  for (var i = 0; i < exams.length; i++) {
    final e = exams[i];
    final b = '[$i]';
    c.registerUid(_examFile, '$b.uid', e.uid);
    if (e.jlptLevel != null && !jlptLevels.contains(e.jlptLevel)) {
      c.error(_examFile, '$b.jlpt_level', 'cấp độ "${e.jlptLevel}" không hợp lệ (N5…N1 hoặc null)');
    }
    if (e.scoreGroups.isEmpty) c.error(_examFile, '$b.score_groups', 'phải có ít nhất 1 nhóm điểm');
    if (e.sections.isEmpty) c.error(_examFile, '$b.sections', 'phải có ít nhất 1 phần thi');

    final groupIds = <String>{};
    var sum = 0;
    for (var g = 0; g < e.scoreGroups.length; g++) {
      final sg = e.scoreGroups[g];
      final gp = '$b.score_groups[$g]';
      c.checkId(_examFile, '$gp.id', sg.id, label: 'id nhóm điểm');
      if (!groupIds.add(sg.id)) c.error(_examFile, '$gp.id', 'id nhóm điểm "${sg.id}" bị trùng');
      if (sg.max <= 0) c.error(_examFile, '$gp.max', 'max phải > 0');
      if (sg.cutoff < 0 || sg.cutoff > sg.max) c.error(_examFile, '$gp.cutoff', 'cutoff phải trong khoảng 0…max (${sg.max})');
      sum += sg.max;
    }
    if (e.scoreGroups.isNotEmpty && sum != examTotalMax) {
      c.error(_examFile, '$b.score_groups', 'tổng max các nhóm phải bằng $examTotalMax (hiện là $sum)');
    }
    if (e.passTotal < 0 || e.passTotal > sum) {
      c.error(_examFile, '$b.pass_total', 'pass_total phải trong khoảng 0…$sum');
    }

    final sectionIds = <String>{};
    for (var s = 0; s < e.sections.length; s++) {
      final sec = e.sections[s];
      final sp = '$b.sections[$s]';
      c.checkId(_examFile, '$sp.id', sec.id, label: 'id phần thi');
      if (!sectionIds.add(sec.id)) c.error(_examFile, '$sp.id', 'id phần thi "${sec.id}" bị trùng');
      if (sec.durationMinutes <= 0) c.error(_examFile, '$sp.duration_minutes', 'thời lượng phải > 0 phút');
    }

    final std = jlptStandards[e.jlptLevel];
    if (std != null && e.scoreGroups.isNotEmpty && e.passTotal != std.passTotal) {
      c.warn(_examFile, '$b.pass_total', 'chuẩn JLPT ${std.level} là ${std.passTotal}, đề đặt ${e.passTotal}');
    }
  }
}

void checkPassages(ValidationContext c, List<Passage> passages, Set<String> examUids) {
  for (var i = 0; i < passages.length; i++) {
    final p = passages[i];
    final b = 'passages[$i]';
    c.registerUid(_questionFile, '$b.uid', p.uid);
    if (p.examUid != null && !examUids.contains(p.examUid)) {
      c.error(_questionFile, '$b.exam_uid', 'exam_uid "${p.examUid}" không tồn tại trong data/exams.json');
    }
    c.checkRuby(_questionFile, '$b.text_jp', p.textJp);
  }
}

/// [indices][i] = vị trí của questions[i] trong file (các câu sai kiểu bị bỏ nên có thể lệch).
void checkQuestions(
  ValidationContext c,
  List<Question> questions,
  List<int> indices,
  List<Exam> exams,
  List<Passage> passages,
) {
  final examByUid = {for (final e in exams) e.uid: e};
  final passageByUid = {for (final p in passages) p.uid: p};
  final used = <String, Set<String>>{}; // examUid → score_group đã có câu
  final usedSections = <String, Set<String>>{};

  for (var i = 0; i < questions.length; i++) {
    final q = questions[i];
    final b = 'questions[${indices[i]}]';
    c.registerUid(_questionFile, '$b.uid', q.uid);
    if (q.points < 1) c.error(_questionFile, '$b.points', 'points phải ≥ 1');

    if (q.examUid != null) {
      final exam = examByUid[q.examUid];
      if (exam == null) {
        c.error(_questionFile, '$b.exam_uid', 'exam_uid "${q.examUid}" không tồn tại trong data/exams.json');
      } else {
        if (q.sectionId == null || !exam.sections.any((s) => s.id == q.sectionId)) {
          c.error(_questionFile, '$b.section_id',
              'section_id "${q.sectionId}" không thuộc đề ${exam.uid} (có: ${exam.sections.map((s) => s.id).join(', ')})');
        } else {
          usedSections.putIfAbsent(exam.uid, () => {}).add(q.sectionId!);
        }
        if (q.scoreGroup == null || !exam.scoreGroups.any((g) => g.id == q.scoreGroup)) {
          c.error(_questionFile, '$b.score_group',
              'score_group "${q.scoreGroup}" không thuộc đề ${exam.uid} (có: ${exam.scoreGroups.map((g) => g.id).join(', ')})');
        } else {
          used.putIfAbsent(exam.uid, () => {}).add(q.scoreGroup!);
        }
      }
    }

    switch (q) {
      case McqQuestion():
        c.checkRuby(_questionFile, '$b.prompt_jp', q.promptJp);
        _checkOptions(c, b, q.options, q.correctIndex);
      case ReadingMcqQuestion():
        c.checkRuby(_questionFile, '$b.prompt_jp', q.promptJp);
        _checkOptions(c, b, q.options, q.correctIndex);
        final p = passageByUid[q.passageUid];
        if (p == null) {
          c.error(_questionFile, '$b.passage_uid', 'passage_uid "${q.passageUid}" không tồn tại trong passages');
        } else if (p.examUid != q.examUid) {
          c.error(_questionFile, '$b.passage_uid', 'đoạn văn "${p.uid}" thuộc đề khác (${p.examUid}) với câu hỏi (${q.examUid})');
        }
      case ListeningMcqQuestion():
        c.checkRuby(_questionFile, '$b.prompt_jp', q.promptJp);
        c.checkRef(_questionFile, '$b.audio_ref', q.audioRef, audioExtensions);
        c.checkRef(_questionFile, '$b.image_ref', q.imageRef, imageExtensions);
        _checkOptions(c, b, q.options, q.correctIndex);
      case StarOrderQuestion():
        _checkStar(c, b, q);
    }
  }

  for (final e in exams) {
    for (var g = 0; g < e.scoreGroups.length; g++) {
      if (!(used[e.uid]?.contains(e.scoreGroups[g].id) ?? false)) {
        final idx = exams.indexOf(e);
        c.error(_examFile, '[$idx].score_groups[$g]', 'nhóm điểm "${e.scoreGroups[g].id}" không có câu hỏi nào');
      }
    }
    for (var s = 0; s < e.sections.length; s++) {
      if (!(usedSections[e.uid]?.contains(e.sections[s].id) ?? false)) {
        c.warn(_examFile, '[${exams.indexOf(e)}].sections[$s]', 'phần thi "${e.sections[s].id}" không có câu hỏi nào');
      }
    }
  }
}

void _checkOptions(ValidationContext c, String b, List<String> options, int correct) {
  if (options.length < 2 || options.length > 4) {
    c.error(_questionFile, '$b.options', 'phải có 2–4 lựa chọn (hiện có ${options.length})');
  }
  for (var k = 0; k < options.length; k++) {
    if (options[k].trim().isEmpty) c.error(_questionFile, '$b.options[$k]', 'lựa chọn không được để trống');
    c.checkRuby(_questionFile, '$b.options[$k]', options[k]);
  }
  if (correct < 0 || correct >= options.length) {
    c.error(_questionFile, '$b.correct_index', 'correct_index $correct nằm ngoài phạm vi 0…${options.length - 1}');
  }
}

void _checkStar(ValidationContext c, String b, StarOrderQuestion q) {
  c.checkRuby(_questionFile, '$b.prompt_prefix', q.promptPrefix);
  c.checkRuby(_questionFile, '$b.prompt_suffix', q.promptSuffix);
  if (q.pieces.length != 4) c.error(_questionFile, '$b.pieces', 'phải có đúng 4 mảnh (hiện có ${q.pieces.length})');
  for (var k = 0; k < q.pieces.length; k++) {
    if (q.pieces[k].trim().isEmpty) c.error(_questionFile, '$b.pieces[$k]', 'mảnh không được để trống');
    c.checkRuby(_questionFile, '$b.pieces[$k]', q.pieces[k]);
  }
  if (q.starPosition < 0 || q.starPosition > 3) {
    c.error(_questionFile, '$b.star_position', 'star_position ${q.starPosition} phải trong 0…3');
  }
  final sorted = [...q.correctOrder]..sort();
  final isPerm = sorted.length == 4 && [0, 1, 2, 3].every((n) => sorted[n] == n);
  if (!isPerm) {
    c.error(_questionFile, '$b.correct_order', 'phải là hoán vị của [0,1,2,3] (nhận được ${q.correctOrder})');
  }
}
