import 'package:unorm_dart/unorm_dart.dart' show nfc;

import '../core/utils/vi_normalize.dart';
import 'analysis_modules.dart';
import 'analysis_result.dart';
import 'identify_result.dart';

/// Kết quả sau chốt chặn: [result] đã chỉnh và [notes] mô tả từng điều chỉnh (tiếng Việt).
class PolicyOutcome {
  const PolicyOutcome({required this.result, required this.notes});

  final AnalysisResult result;
  final List<String> notes;
}

/// Nhóm ăn/uống/làm thuốc: áp dụng cho cây ("plant") và "other" (không phải quần áo).
const List<String> foodPhrases = [
  'ăn được',
  'có thể ăn',
  'uống được',
  'dùng làm thuốc',
  'làm thuốc',
];

/// Nhóm liều lượng: áp dụng cho động vật ("animal") và "other". Quần áo không lọc nhóm nào.
const List<String> dosePhrases = [
  'liều',
  'liều lượng',
  'mg/kg',
  'ml/kg',
  'viên/ngày',
];

List<String> _phrasesFor(String categoryId) => switch (categoryId) {
  'plant' => foodPhrases,
  'animal' => dosePhrases,
  'other' => [...foodPhrases, ...dosePhrases],
  _ => const [],
};

RegExp _pattern(String phrase) =>
    RegExp(r'(?<!\p{L})' + RegExp.escape(phrase) + r'(?!\p{L})', unicode: true);

final Map<String, List<RegExp>> _patternCache = {};

/// Mỗi cụm khớp bằng hai mẫu: bản có dấu và bản bỏ dấu (cùng chạy trên văn bản gốc).
List<RegExp> _patternsFor(String phrase) =>
    _patternCache.putIfAbsent(phrase, () {
      final folded = foldVietnamese(phrase);
      return [_pattern(phrase), if (folded != phrase) _pattern(folded)];
    });

/// NFC + chữ thường + gộp khoảng trắng; không bỏ dấu văn bản để "chất liệu" không khớp "lieu".
String _normalizeText(String text) =>
    nfc(text).toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

/// Dòng có chứa cụm từ cấm của danh mục [categoryId] không (không phân biệt hoa/thường,
/// NFC/NFD, số khoảng trắng). Ranh giới chỉ chặn chữ cái nên "5mg/kg" vẫn bị lọc.
bool containsBannedPhrase(String text, {required String categoryId}) {
  final phrases = _phrasesFor(categoryId);
  if (phrases.isEmpty) return false;
  final normalized = _normalizeText(text);
  return phrases.any(
    (p) => _patternsFor(p).any((re) => re.hasMatch(normalized)),
  );
}

const String dangerWarning =
    'Có thể nguy hiểm (độc hoặc gây hại). Tránh chạm, nhai hay ăn; '
    'giữ xa trẻ em và vật nuôi.';

/// Id câu hỏi dùng cho luật khẩn cấp của danh mục động vật (khớp categories.json).
const String _eatingQuestion = 'eating';
const String _durationQuestion = 'symptom_duration';

/// Chốt chặn tại máy (PLAN §4.6), áp dụng sau validator và trước khi lưu/hiển thị.
PolicyOutcome applyResultPolicy({
  required AnalysisResult result,
  required IdentifyResult identify,
  required String categoryId,
  required int missingRequiredSlots,
  required Map<String, Object?> answers,
}) {
  final notes = <String>[];
  var r = result;

  // 1. Thiếu ảnh bắt buộc.
  if (missingRequiredSlots >= 2) {
    if (r.confidence > 40) {
      r = r.copyWith(confidence: 40);
      notes.add(
        'Thiếu $missingRequiredSlots ảnh bắt buộc nên độ tin cậy bị hạ xuống tối đa 40.',
      );
    }
    final a = r.authenticity;
    if (a != null && a.verdict != AuthVerdict.inconclusive) {
      r = r.copyWith(
        authenticity: a.copyWith(verdict: AuthVerdict.inconclusive),
      );
      notes.add(
        'Thiếu nhiều ảnh bắt buộc nên chưa đủ cơ sở kết luận thật/giả.',
      );
    }
  } else if (missingRequiredSlots == 1 && r.confidence > 60) {
    r = r.copyWith(confidence: 60);
    notes.add('Thiếu 1 ảnh bắt buộc nên độ tin cậy bị hạ xuống tối đa 60.');
  }

  // 2. Xác thực.
  final auth = r.authenticity;
  if (auth != null) {
    var verdict = auth.verdict;
    if (verdict == AuthVerdict.likelyAuthentic &&
        auth.checkpoints.any((c) => c.result == CheckpointResult.fail)) {
      verdict = AuthVerdict.suspicious;
      notes.add(
        'Có điểm kiểm không đạt nên kết luận "có vẻ thật" được đổi thành "có điểm đáng ngờ".',
      );
    }
    final cps = auth.checkpoints;
    final notVisible = cps
        .where((c) => c.result == CheckpointResult.notVisible)
        .length;
    if (cps.isEmpty || notVisible * 2 > cps.length) {
      if (verdict != AuthVerdict.inconclusive) {
        verdict = AuthVerdict.inconclusive;
        notes.add(
          'Phần lớn điểm kiểm không thấy rõ trong ảnh nên chưa đủ cơ sở kết luận thật/giả.',
        );
      }
      if (r.confidence > 40) {
        r = r.copyWith(confidence: 40);
        notes.add(
          'Điểm kiểm không đủ rõ nên độ tin cậy bị hạ xuống tối đa 40.',
        );
      }
    }
    if (verdict != auth.verdict) {
      r = r.copyWith(authenticity: auth.copyWith(verdict: verdict));
    }
  }

  // 3. Sức khoẻ.
  var health = r.health;
  if (health != null) {
    var status = health.status;
    var urgency = health.urgency;
    final hasHigh = health.issues.any((i) => i.severity == Severity.high);
    if (hasHigh &&
        (status == HealthStatus.healthy ||
            status == HealthStatus.minorIssues)) {
      status = HealthStatus.unhealthy;
      notes.add('Có vấn đề mức nặng nên trạng thái được nâng lên "Có vấn đề".');
    }
    if (status == HealthStatus.critical && urgency != Urgency.urgent) {
      urgency = Urgency.urgent;
      notes.add(
        'Tình trạng nghiêm trọng nên mức khẩn cấp được nâng lên "Khẩn cấp".',
      );
    }
    if (categoryId == 'animal') {
      final folded = foldVietnamese(_answerText(answers));
      if (folded.contains('kho tho') || folded.contains('chay mau')) {
        if (urgency != Urgency.urgent) {
          urgency = Urgency.urgent;
          notes.add(
            'Bạn báo khó thở hoặc chảy máu nên mức khẩn cấp được nâng lên "Khẩn cấp".',
          );
        }
      } else if (_skippedMealsOverOneDay(answers) &&
          urgency.index < Urgency.soon.index) {
        urgency = Urgency.soon;
        notes.add(
          'Bạn báo bỏ ăn quá 1 ngày nên mức khẩn cấp được nâng lên "Nên xử lý sớm".',
        );
      }
    }
    if (status != health.status || urgency != health.urgency) {
      health = health.copyWith(status: status, urgency: urgency);
      r = r.copyWith(health: health);
    }
  }

  // 4. An toàn.
  if (identify.possiblyDangerous) {
    final care = r.care ?? const CareModule();
    if (!care.warnings.contains(dangerWarning)) {
      r = r.copyWith(
        care: care.copyWith(warnings: [...care.warnings, dangerWarning]),
      );
      notes.add(
        'Đã thêm cảnh báo nguy hiểm vì AI đánh dấu đối tượng có thể độc hoặc gây hại.',
      );
    }
  }
  r = _filterBanned(r, notes, categoryId);

  // 5. Nhận dạng chưa chắc chắn.
  if (identify.isUncertain) {
    const prefix = 'Nhận dạng chưa chắc chắn.';
    if (!r.summary.startsWith(prefix)) {
      r = r.copyWith(summary: '$prefix ${r.summary}');
    }
    notes.add(
      'Độ chắc chắn khi nhận dạng thấp (${identify.identifyConfidence}) nên kết quả chỉ mang tính gợi ý.',
    );
  }

  return PolicyOutcome(result: r, notes: List.unmodifiable(notes));
}

AnalysisResult _filterBanned(
  AnalysisResult r,
  List<String> notes,
  String categoryId,
) {
  // Mỗi dòng bị ẩn thêm một policyNote.
  bool banned(String line) {
    if (!containsBannedPhrase(line, categoryId: categoryId)) return false;
    notes.add(
      'Đã ẩn một dòng gợi ý có nội dung về ăn/uống, làm thuốc hoặc liều dùng.',
    );
    return true;
  }

  final health = r.health;
  final care = r.care;
  return AnalysisResult(
    summary: r.summary,
    confidence: r.confidence,
    missingInfo: r.missingInfo,
    recommendations: [
      for (final line in r.recommendations)
        if (!banned(line)) line,
    ],
    health: health?.copyWith(
      actions: [
        for (final a in health.actions)
          if (!banned(a.text)) a,
      ],
    ),
    condition: r.condition,
    authenticity: r.authenticity,
    care: care?.copyWith(
      tips: [
        for (final line in care.tips)
          if (!banned(line)) line,
      ],
    ),
    comparison: r.comparison == null
        ? null
        : banned(r.comparison?.notes ?? '')
        ? r.comparison?.copyWith(notes: '')
        : r.comparison,
    photoIds: r.photoIds,
  );
}

String _answerText(Map<String, Object?> answers) => [
  for (final v in answers.values)
    if (v is String) v else if (v is List) ...v.whereType<String>(),
].join(' ');

/// "Bỏ ăn" kèm triệu chứng kéo dài hơn 1 ngày (câu trả lời khác "Dưới 1 ngày").
bool _skippedMealsOverOneDay(Map<String, Object?> answers) {
  final eating = answers[_eatingQuestion];
  final duration = answers[_durationQuestion];
  if (eating is! String || duration is! String) return false;
  return foldVietnamese(eating) == 'bo an' &&
      foldVietnamese(duration) != 'duoi 1 ngay';
}
