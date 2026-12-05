import 'package:flutter/material.dart';

import '../../core/ai/disclaimer.dart';
import '../../models/analysis_modules.dart';
import '../../models/analysis_result.dart';
import '../shared/safety_banner.dart';
import '../shared/status_tone.dart';
import 'extra_cards.dart';
import 'item_providers.dart';
import 'result_cards.dart';

/// Nội dung kết quả theo thứ tự PLAN §5: banner → tóm tắt → nhận dạng → module → thiếu/khuyến nghị → miễn trừ.
class ResultView extends StatelessWidget {
  const ResultView({
    super.key,
    required this.detail,
    required this.result,
    required this.onViewPhoto,
  });

  final ItemDetail detail;
  final AnalysisResult result;

  /// `photoIndex` bắt đầu từ 1 (số i trong "Ảnh i").
  final ViewPhoto onViewPhoto;

  bool _canView(int? photoIndex) =>
      detail.photoById(result.photoIdAt(photoIndex)) != null;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final identify = detail.identify;
    final health = result.health;
    final band = ConfidenceBand.of(result.confidence);
    final urgent =
        health != null &&
        (health.urgency == Urgency.urgent ||
            health.status == HealthStatus.critical);
    final categoryId = detail.item.categoryId;
    final gap = const SizedBox(height: 12);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (urgent) ...[
          const SafetyBanner(
            title: 'Cần xử lý khẩn cấp',
            message:
                'Có dấu hiệu nghiêm trọng. Hãy liên hệ chuyên gia hoặc bác sĩ '
                'thú y ngay thay vì chờ theo dõi thêm.',
          ),
          gap,
        ],
        if (identify != null && identify.possiblyDangerous) ...[
          const SafetyBanner(
            title: 'Có thể nguy hiểm',
            message:
                'Đối tượng này có thể độc hoặc gây hại. Tránh chạm, nhai hay ăn; '
                'giữ xa trẻ em và vật nuôi.',
            tone: StatusTone.caution,
          ),
          gap,
        ],
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('Tóm tắt', style: theme.textTheme.titleMedium),
                    ToneChip(
                      label: 'Độ tin cậy: ${band.label} (${result.confidence})',
                      tone: bandTone(band),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(result.summary),
                if (detail.policyNotes.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Điều chỉnh của ứng dụng',
                    style: theme.textTheme.titleSmall,
                  ),
                  for (final n in detail.policyNotes)
                    BulletText(n, icon: Icons.info_outline),
                ],
              ],
            ),
          ),
        ),
        if (identify != null) ...[gap, IdentifyCard(identify: identify)],
        if (health != null) ...[
          gap,
          HealthCard(
            health: health,
            canView: _canView,
            onViewPhoto: onViewPhoto,
          ),
        ],
        if (result.condition case final c?) ...[
          gap,
          ConditionCard(
            condition: c,
            canView: _canView,
            onViewPhoto: onViewPhoto,
          ),
        ],
        if (result.authenticity case final a?) ...[
          gap,
          AuthenticityCard(
            authenticity: a,
            canView: _canView,
            onViewPhoto: onViewPhoto,
          ),
        ],
        if (result.care case final c?) ...[gap, CareCard(care: c)],
        if (result.comparison case final c?) ...[
          gap,
          ComparisonCard(comparison: c),
        ],
        if (detail.wantsPrice && detail.check != null) ...[
          gap,
          PriceSection(
            key: ValueKey('price_${detail.check?.id}'),
            itemId: detail.item.id,
            checkId: detail.check?.id ?? '',
            price: detail.price,
          ),
        ],
        if (result.missingInfo.isNotEmpty) ...[
          gap,
          ResultCard(
            icon: Icons.help_outline,
            title: 'Thông tin còn thiếu',
            children: [for (final m in result.missingInfo) BulletText(m)],
          ),
        ],
        if (result.recommendations.isNotEmpty) ...[
          gap,
          ResultCard(
            icon: Icons.lightbulb_outline,
            title: 'Khuyến nghị',
            children: [for (final r in result.recommendations) BulletText(r)],
          ),
        ],
        gap,
        _Disclaimer(lines: disclaimerLines(categoryId)),
      ],
    );
  }
}

class _Disclaimer extends StatelessWidget {
  const _Disclaimer({required this.lines});

  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.gavel_outlined,
                size: 18,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Miễn trừ trách nhiệm',
                  style: theme.textTheme.titleSmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final l in lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                l,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
