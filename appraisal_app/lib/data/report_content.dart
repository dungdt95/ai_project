import 'package:intl/intl.dart';

import '../core/ai/disclaimer.dart';
import '../core/utils/money_format.dart';
import '../models/ai_validators.dart';
import '../models/analysis_modules.dart';
import '../models/analysis_result.dart';
import '../models/category.dart';
import '../models/check.dart';
import '../models/check_photo.dart';
import '../models/identify_result.dart';
import '../models/item.dart';
import '../models/json_reader.dart';
import '../models/price_estimate.dart';
import '../models/timeline.dart';
import 'price_service.dart';

/// Nội dung báo cáo PDF đã được chọn/dựng chuỗi, tách khỏi phần vẽ để test
/// (không import Flutter, không đụng file/đường dẫn nội bộ). Chỉ dùng ký tự có trong
/// Noto Sans (không có mũi tên ↑→↓) nên xu hướng chỉ ghi bằng chữ.

const String reportDocTitle = 'Báo cáo Giám Định AI';
const String reportFooterText =
    'Tạo bởi Giám Định AI – kết quả chỉ mang tính tham khảo';

enum ReportLineKind { text, bullet, detail, subheading, emphasis }

class ReportLine {
  const ReportLine(this.kind, this.text);

  final ReportLineKind kind;
  final String text;
}

enum ReportTone { normal, caution, danger }

class ReportSection {
  const ReportSection(this.title, this.lines, {this.tone = ReportTone.normal});

  final String title;
  final List<ReportLine> lines;
  final ReportTone tone;
}

class ReportBanner {
  const ReportBanner(this.title, this.message, {required this.danger});

  final String title;
  final String message;
  final bool danger;
}

/// Ảnh đưa vào báo cáo. [fileName] chỉ dùng để nạp ảnh, không bao giờ in ra PDF.
class ReportPhotoRef {
  const ReportPhotoRef({
    required this.photoId,
    required this.fileName,
    required this.caption,
  });

  final String photoId;
  final String fileName;
  final String caption;
}

class ReportContent {
  const ReportContent({
    required this.itemId,
    required this.title,
    required this.infoLines,
    required this.banners,
    required this.photos,
    required this.sections,
    required this.disclaimer,
    required this.exportedAtText,
  });

  final String itemId;
  final String title;

  /// Dòng "Danh mục: …", "Ngày kiểm tra: …"…
  final List<String> infoLines;
  final List<ReportBanner> banners;
  final List<ReportPhotoRef> photos;
  final List<ReportSection> sections;
  final List<String> disclaimer;
  final String exportedAtText;

  /// Toàn bộ chữ sẽ in ra (trừ chân trang) — dùng để kiểm thử và kiểm tra font.
  String get allText => [
    reportDocTitle,
    title,
    ...infoLines,
    for (final b in banners) ...[b.title, b.message],
    for (final p in photos) p.caption,
    for (final s in sections) ...[s.title, for (final l in s.lines) l.text],
    'Miễn trừ trách nhiệm',
    ...disclaimer,
    reportFooterText,
    exportedAtText,
  ].join('\n');
}

String _dateTime(int ms) =>
    DateFormat('dd/MM/yyyy HH:mm')
        .format(DateTime.fromMillisecondsSinceEpoch(ms));

String _date(int ms) =>
    DateFormat('dd/MM/yyyy').format(DateTime.fromMillisecondsSinceEpoch(ms));

String _answerText(Object? v) {
  if (v is bool) return v ? 'Có' : 'Không';
  if (v is List) return v.whereType<String>().join(', ');
  if (v is String) return v.trim();
  return '';
}

/// Dựng nội dung báo cáo cho [check] của [item]. [photos] là ảnh của đúng lượt này,
/// [allChecks] là mọi lượt của hồ sơ (để dựng dòng thời gian).
ReportContent composeReport({
  required Item item,
  required Category? category,
  required Check check,
  required List<CheckPhoto> photos,
  required List<Check> allChecks,
  required DateTime exportedAt,
}) {
  IdentifyResult? identify;
  AnalysisResult? result;
  var unreadable = false;
  try {
    final j = check.identifyJson;
    if (check.state == CheckState.done && j != null) {
      identify = parseIdentify(j, fallbackCategoryId: item.categoryId);
    }
    final r = check.resultJson;
    if (check.state == CheckState.done && r != null) {
      result = parseAnalysis(r);
    }
  } on FormatException {
    unreadable = true;
    identify = null;
    result = null;
  } on DataFormatException {
    unreadable = true;
    identify = null;
    result = null;
  }

  PriceEstimate? price;
  final priceJson = check.priceJson;
  if (priceJson != null) {
    try {
      price = PriceEstimate.fromJson(priceJson);
    } on DataFormatException {
      price = null;
    }
  }
  final wantsPrice =
      category != null &&
      check.state == CheckState.done &&
      PriceService.appliesTo(category, check.contextAnswers);

  final itemTitle = item.title.trim().isNotEmpty
      ? item.title.trim()
      : (identify?.name.trim().isNotEmpty ?? false)
      ? identify?.name.trim() ?? ''
      : 'Hồ sơ chưa đặt tên';

  final ordered = _orderPhotos(photos, result);
  final photoRefs = [
    for (final e in ordered)
      ReportPhotoRef(
        photoId: e.photo.id,
        fileName: e.photo.fileName,
        caption: 'Ảnh ${e.number}: ${_slotTitle(e.photo, category, identify)}',
      ),
  ];
  final numbers = {for (final e in ordered) e.number};
  final sentCount = result?.photoIds.length ?? 0;
  String ref(int? n) =>
      n != null && n <= sentCount && numbers.contains(n) ? ' (Ảnh $n)' : '';

  final infoLines = <String>[
    'Danh mục: ${category?.name ?? item.categoryId}',
    'Ngày kiểm tra: ${_dateTime(check.createdAt)}',
    if (item.purchasePrice != null)
      'Giá mua: ${formatMoney(item.purchasePrice ?? 0, item.purchaseCurrency ?? defaultCurrency)}',
    if (item.notes.trim().isNotEmpty) 'Ghi chú: ${item.notes.trim()}',
  ];

  final sections = <ReportSection>[];
  final contextLines = <ReportLine>[];
  if (category != null) {
    for (final q in category.questions) {
      final a = _answerText(check.contextAnswers[q.id]);
      if (a.isNotEmpty) {
        final sep = q.label.endsWith('?') || q.label.endsWith(':') ? ' ' : ': ';
        contextLines.add(ReportLine(ReportLineKind.bullet, '${q.label}$sep$a'));
      }
    }
  }
  if (contextLines.isNotEmpty) {
    sections.add(ReportSection('Thông tin bạn cung cấp', contextLines));
  }

  final banners = <ReportBanner>[];
  if (unreadable) {
    sections.add(
      const ReportSection('Kết quả', [
        ReportLine(
          ReportLineKind.text,
          'Kết quả đã lưu của lượt kiểm tra này không đọc được.',
        ),
      ]),
    );
  } else if (result == null) {
    sections.add(
      const ReportSection('Kết quả', [
        ReportLine(
          ReportLineKind.text,
          'Lượt kiểm tra này chưa có kết quả phân tích.',
        ),
      ]),
    );
  } else {
    final health = result.health;
    if (health != null &&
        (health.urgency == Urgency.urgent ||
            health.status == HealthStatus.critical)) {
      banners.add(
        const ReportBanner(
          urgentBannerTitle,
          urgentBannerMessage,
          danger: true,
        ),
      );
    }
    if (identify != null && identify.possiblyDangerous) {
      banners.add(
        const ReportBanner(
          dangerousBannerTitle,
          dangerousBannerMessage,
          danger: false,
        ),
      );
    }
    sections.addAll(_resultSections(result, identify, check, ref));
    if (wantsPrice) sections.add(_priceSection(price));
    sections.addAll(_tail(result, check));
  }

  final timeline = buildTimeline(allChecks);
  if (timeline.length > 1) {
    sections.add(_timelineSection(timeline, check.id));
  }

  return ReportContent(
    itemId: item.id,
    title: itemTitle,
    infoLines: [for (final l in infoLines) ...splitLongText(l)],
    banners: banners,
    photos: photoRefs,
    sections: [for (final s in sections) _splitSection(s)],
    disclaimer: disclaimerLines(item.categoryId),
    exportedAtText: 'Xuất ngày ${_dateTime(exportedAt.millisecondsSinceEpoch)}',
  );
}

typedef _Ref = String Function(int? photoNumber);

List<ReportSection> _resultSections(
  AnalysisResult result,
  IdentifyResult? identify,
  Check check,
  _Ref ref,
) {
  final band = ConfidenceBand.of(result.confidence);
  final out = <ReportSection>[
    ReportSection('Tóm tắt', [
      ReportLine(ReportLineKind.text, result.summary),
      ReportLine(
        ReportLineKind.emphasis,
        'Độ tin cậy: ${band.label} (${result.confidence}/100)',
      ),
    ]),
  ];
  if (identify != null) {
    final idBand = ConfidenceBand.of(identify.identifyConfidence);
    out.add(
      ReportSection('Nhận dạng', [
        ReportLine(ReportLineKind.emphasis, identify.name),
        if (identify.scientificName != null)
          ReportLine(
            ReportLineKind.text,
            'Tên khoa học: ${identify.scientificName}',
          ),
        if (identify.variety != null)
          ReportLine(ReportLineKind.text, 'Giống/dòng: ${identify.variety}'),
        if (identify.brand != null)
          ReportLine(ReportLineKind.text, 'Hãng: ${identify.brand}'),
        if (identify.model != null)
          ReportLine(ReportLineKind.text, 'Mẫu: ${identify.model}'),
        if (identify.keyFeatures.isNotEmpty)
          ReportLine(
            ReportLineKind.text,
            'Đặc điểm: ${identify.keyFeatures.join('; ')}',
          ),
        ReportLine(ReportLineKind.text, 'Chắc chắn: ${idBand.label}'),
      ]),
    );
  }
  final health = result.health;
  if (health != null) {
    final urgent =
        health.urgency == Urgency.urgent ||
        health.status == HealthStatus.critical;
    out.add(
      ReportSection(
        'Sức khoẻ',
        [
          ReportLine(
            ReportLineKind.emphasis,
            '${health.status.label} · ${health.urgency.label}',
          ),
          if (health.issues.isNotEmpty)
            const ReportLine(ReportLineKind.subheading, 'Vấn đề quan sát được'),
          for (final i in health.issues) ...[
            ReportLine(
              ReportLineKind.bullet,
              '${i.name} – mức ${i.severity.label.toLowerCase()}${ref(i.photoIndex)}',
            ),
            if (i.evidence.isNotEmpty)
              ReportLine(ReportLineKind.detail, 'Căn cứ: ${i.evidence}'),
            if (i.likelyCauses.isNotEmpty)
              ReportLine(
                ReportLineKind.detail,
                'Nguyên nhân có thể: ${i.likelyCauses.join('; ')}',
              ),
          ],
          if (health.actions.isNotEmpty)
            const ReportLine(ReportLineKind.subheading, 'Việc nên làm'),
          for (final a in health.actions)
            ReportLine(ReportLineKind.bullet, '${a.priority.label}: ${a.text}'),
        ],
        tone: urgent
            ? ReportTone.danger
            : health.status == HealthStatus.healthy
            ? ReportTone.normal
            : ReportTone.caution,
      ),
    );
  }
  final condition = result.condition;
  if (condition != null) {
    final g = condition.grade;
    out.add(
      ReportSection('Tình trạng', [
        ReportLine(
          ReportLineKind.emphasis,
          g == null ? 'Chưa xác định hạng' : 'Hạng ${g.letter} – ${g.label}',
        ),
        if (condition.description.isNotEmpty)
          ReportLine(ReportLineKind.text, condition.description),
        if (condition.defects.isNotEmpty)
          const ReportLine(ReportLineKind.subheading, 'Lỗi quan sát được'),
        for (final d in condition.defects)
          ReportLine(ReportLineKind.bullet, '${d.text}${ref(d.photoIndex)}'),
      ]),
    );
  }
  final auth = result.authenticity;
  if (auth != null) {
    out.add(
      ReportSection(
        'Xác thực',
        [
          ReportLine(ReportLineKind.emphasis, auth.verdict.label),
          if (auth.checkpoints.isNotEmpty)
            const ReportLine(ReportLineKind.subheading, 'Điểm kiểm tra'),
          for (final c in auth.checkpoints) ...[
            ReportLine(
              ReportLineKind.bullet,
              '${c.name}: ${c.result.label}${ref(c.photoIndex)}',
            ),
            if (c.observation.isNotEmpty)
              ReportLine(ReportLineKind.detail, c.observation),
          ],
          if (auth.redFlags.isNotEmpty)
            const ReportLine(ReportLineKind.subheading, 'Dấu hiệu đáng ngờ'),
          for (final f in auth.redFlags) ReportLine(ReportLineKind.bullet, f),
        ],
        tone:
            auth.verdict == AuthVerdict.likelyFake ||
                auth.verdict == AuthVerdict.suspicious
            ? ReportTone.caution
            : ReportTone.normal,
      ),
    );
  }
  final care = result.care;
  if (care != null) {
    out.add(
      ReportSection('Chăm sóc & cảnh báo', [
        if (care.warnings.isNotEmpty)
          const ReportLine(ReportLineKind.subheading, 'Cảnh báo'),
        for (final w in care.warnings) ReportLine(ReportLineKind.bullet, w),
        if (care.tips.isNotEmpty)
          const ReportLine(ReportLineKind.subheading, 'Gợi ý chăm sóc'),
        for (final t in care.tips) ReportLine(ReportLineKind.bullet, t),
        if (care.warnings.isEmpty && care.tips.isEmpty)
          const ReportLine(ReportLineKind.text, 'Chưa có gợi ý chăm sóc.'),
      ]),
    );
  }
  final cmp = result.comparison;
  if (cmp != null) {
    out.add(
      ReportSection('So sánh lần trước', [
        ReportLine(ReportLineKind.emphasis, cmp.trend.label),
        if (cmp.notes.isNotEmpty) ReportLine(ReportLineKind.text, cmp.notes),
      ]),
    );
  }
  return out;
}

ReportSection _priceSection(PriceEstimate? price) {
  if (price == null) {
    return const ReportSection('Giá bán lại', [
      ReportLine(ReportLineKind.text, 'Chưa có ước giá cho lượt kiểm tra này.'),
    ]);
  }
  final reason = price.skipReason;
  if (reason != null) {
    return ReportSection('Giá bán lại', [
      ReportLine(
        ReportLineKind.text,
        'Chưa đủ cơ sở ước giá: ${reason.label.toLowerCase()}.',
      ),
    ]);
  }
  final range = price.low == price.high
      ? formatMoney(price.low, price.currency)
      : '${formatMoney(price.low, price.currency)} – '
            '${formatMoney(price.high, price.currency)}';
  return ReportSection('Giá bán lại', [
    ReportLine(ReportLineKind.emphasis, range),
    if (price.basis.isNotEmpty)
      ReportLine(ReportLineKind.text, 'Căn cứ: ${price.basis}'),
    if (price.grounded && price.sources.isNotEmpty) ...[
      const ReportLine(ReportLineKind.subheading, 'Nguồn tham khảo'),
      for (final s in price.sources)
        ReportLine(
          ReportLineKind.bullet,
          s.title.isEmpty ? s.uri : '${s.title} – ${s.uri}',
        ),
    ] else
      const ReportLine(
        ReportLineKind.text,
        'AI ước lượng, không có nguồn tham khảo.',
      ),
    const ReportLine(
      ReportLineKind.text,
      'Chỉ là ước tính để tham khảo, giá thực tế có thể khác.',
    ),
  ]);
}

List<ReportSection> _tail(AnalysisResult result, Check check) => [
  if (result.missingInfo.isNotEmpty)
    ReportSection('Thông tin còn thiếu', [
      for (final m in result.missingInfo) ReportLine(ReportLineKind.bullet, m),
    ]),
  if (result.recommendations.isNotEmpty)
    ReportSection('Khuyến nghị', [
      for (final r in result.recommendations)
        ReportLine(ReportLineKind.bullet, r),
    ]),
  if (check.policyNotes != null && (check.policyNotes?.isNotEmpty ?? false))
    ReportSection('Điều chỉnh của ứng dụng', [
      for (final n in check.policyNotes ?? const <String>[])
        ReportLine(ReportLineKind.bullet, n),
    ]),
];

ReportSection _timelineSection(List<TimelineEntry> timeline, String checkId) {
  final newestFirst = timeline.reversed;
  return ReportSection('Dòng thời gian (${timeline.length} lần)', [
    for (final e in newestFirst)
      ReportLine(ReportLineKind.bullet, _timelineText(e, checkId)),
  ]);
}

String _timelineText(TimelineEntry e, String checkId) {
  final parts = <String>[
    if (!e.isReadable)
      'kết quả không đọc được'
    else
      e.statusLabel ?? 'Chưa đủ dữ liệu',
    if (e.trend != null) e.trend?.label ?? '',
  ];
  final mark = e.checkId == checkId ? ' (lượt trong báo cáo này)' : '';
  return '${_date(e.createdAt)} – ${parts.join(' · ')}$mark';
}

class _Numbered {
  const _Numbered(this.photo, this.number);

  final CheckPhoto photo;
  final int number;
}

/// Đánh số ảnh theo đúng thứ tự "Ảnh i" đã gửi AI (`result.photoIds`) để
/// "Ảnh N" trong kết quả khớp chú thích; ảnh còn lại nối tiếp theo `sortOrder`.
List<_Numbered> _orderPhotos(List<CheckPhoto> photos, AnalysisResult? result) {
  final ids = result?.photoIds ?? const <String>[];
  final byId = {for (final p in photos) p.id: p};
  final out = <_Numbered>[];
  final used = <String>{};
  for (var i = 0; i < ids.length; i++) {
    final p = byId[ids[i]];
    if (p != null && used.add(p.id)) out.add(_Numbered(p, i + 1));
  }
  final rest = [
    for (final p in photos)
      if (!used.contains(p.id)) p,
  ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
  var n = ids.length;
  for (final p in rest) {
    n++;
    out.add(_Numbered(p, n));
  }
  return out;
}

String _slotTitle(CheckPhoto p, Category? category, IdentifyResult? identify) {
  final slotId = p.slotId;
  if (slotId == null) return 'Ảnh bổ sung';
  final slot = category?.slotById(slotId);
  if (slot != null) return slot.title;
  if (slotId.startsWith('sug_')) {
    final i = int.tryParse(slotId.substring(4));
    final shots = identify?.suggestedShots ?? const <SuggestedShot>[];
    if (i != null && i >= 0 && i < shots.length) return shots[i].title;
  }
  return 'Ảnh bổ sung';
}

/// Độ dài tối đa một khối văn bản trong PDF: khối cao hơn một trang không chia
/// trang được (MultiPage báo "Widget won't fit"), nên văn bản dài phải tách nhỏ.
const int reportMaxChunk = 1500;

/// Tách [text] thành các khối ≤ [max] ký tự mà không bỏ chữ nào: theo xuống
/// dòng, rồi theo câu, cuối cùng cắt cứng.
List<String> splitLongText(String text, {int max = reportMaxChunk}) {
  if (text.length <= max && !text.contains('\n')) return [text];
  final out = <String>[];
  for (final para in text.split('\n')) {
    if (para.trim().isEmpty) continue;
    if (para.length <= max) {
      out.add(para);
      continue;
    }
    final sentences = para.split(RegExp(r'(?<=[.!?…;])\s+'));
    var buf = '';
    void flush() {
      if (buf.isNotEmpty) out.add(buf);
      buf = '';
    }

    for (final sentence in sentences) {
      if (sentence.length > max) {
        flush();
        for (var i = 0; i < sentence.length; i += max) {
          final end = i + max < sentence.length ? i + max : sentence.length;
          out.add(sentence.substring(i, end));
        }
      } else if (buf.isEmpty) {
        buf = sentence;
      } else if (buf.length + 1 + sentence.length <= max) {
        buf = '$buf $sentence';
      } else {
        flush();
        buf = sentence;
      }
    }
    flush();
  }
  return out.isEmpty ? [''] : out;
}

ReportSection _splitSection(ReportSection s) => ReportSection(s.title, [
  for (final l in s.lines)
    ...() {
      final parts = splitLongText(l.text);
      return [
        ReportLine(l.kind, parts.first),
        // Phần nối tiếp của gạch đầu dòng thụt vào như dòng chi tiết.
        for (final rest in parts.skip(1))
          ReportLine(
            l.kind == ReportLineKind.bullet ? ReportLineKind.detail : l.kind,
            rest,
          ),
      ];
    }(),
], tone: s.tone);
