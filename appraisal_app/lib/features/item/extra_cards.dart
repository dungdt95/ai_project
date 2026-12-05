import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/gemini_client.dart';
import '../../core/utils/money_format.dart';
import '../../data/providers.dart';
import '../../models/analysis_modules.dart';
import '../../models/price_estimate.dart';
import '../home/home_providers.dart';
import '../shared/ai_gate.dart';
import '../shared/status_tone.dart';
import 'item_providers.dart';
import 'result_cards.dart';

StatusTone trendTone(ComparisonTrend t) => switch (t) {
  ComparisonTrend.improved => StatusTone.good,
  ComparisonTrend.same => StatusTone.neutral,
  ComparisonTrend.worse => StatusTone.danger,
  ComparisonTrend.unknown => StatusTone.neutral,
};

/// Chữ + mũi tên xu hướng, ví dụ "↑ Tốt lên".
String trendText(ComparisonTrend t) => '${t.arrow} ${t.label}';

/// Thẻ So sánh với lần kiểm tra trước (PLAN §4.8).
class ComparisonCard extends StatelessWidget {
  const ComparisonCard({super.key, required this.comparison});

  final ComparisonModule comparison;

  @override
  Widget build(BuildContext context) {
    return ResultCard(
      icon: Icons.compare_arrows,
      title: 'So sánh lần trước',
      children: [
        ToneChip(
          label: trendText(comparison.trend),
          tone: trendTone(comparison.trend),
        ),
        if (comparison.notes.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(comparison.notes),
        ],
      ],
    );
  }
}

/// Thẻ Giá bán lại (PLAN §4.7): khoảng giá + căn cứ + nguồn, hoặc "không có nguồn",
/// "chưa đủ cơ sở", "không ước giá được" kèm nút thử lại.
class PriceSection extends ConsumerStatefulWidget {
  const PriceSection({
    super.key,
    required this.itemId,
    required this.checkId,
    required this.price,
  });

  final String itemId;
  final String checkId;
  final PriceEstimate? price;

  @override
  ConsumerState<PriceSection> createState() => _PriceSectionState();
}

class _PriceSectionState extends ConsumerState<PriceSection> {
  bool _busy = false;
  String? _error;

  Future<void> _retry() async {
    if (_busy) return;
    if (!await ensureAiReady(context, ref) || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(priceServiceProvider).estimate(widget.checkId);
      if (!mounted) return;
      ref.invalidate(itemDetailProvider(widget.itemId));
      ref.invalidate(itemListProvider);
    } on AiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on Object catch (e) {
      debugPrint('Lỗi ước giá: ${e.runtimeType}');
      if (mounted) setState(() => _error = 'Không ước giá được. Hãy thử lại.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(PriceSource source) async {
    final ok = await ref.read(linkOpenerProvider).open(source.uri);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không mở được liên kết này.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final price = widget.price;
    if (price == null) {
      return ResultCard(
        icon: Icons.sell_outlined,
        title: 'Giá bán lại',
        children: [
          const ToneChip(label: 'Không ước giá được', tone: StatusTone.caution),
          const SizedBox(height: 8),
          Text(
            _error ??
                'Chưa lấy được ước giá (có thể do mạng hoặc hết hạn mức). '
                    'Kết quả phân tích ở trên vẫn được giữ nguyên.',
          ),
          const SizedBox(height: 8),
          if (_busy)
            const LinearProgressIndicator()
          else
            OutlinedButton.icon(
              onPressed: _retry,
              icon: const Icon(Icons.refresh),
              label: const Text('Thử lại'),
            ),
        ],
      );
    }
    final reason = price.skipReason;
    if (reason != null) {
      return ResultCard(
        icon: Icons.sell_outlined,
        title: 'Giá bán lại',
        children: [
          const ToneChip(
            label: 'Chưa đủ cơ sở ước giá',
            tone: StatusTone.neutral,
          ),
          const SizedBox(height: 8),
          Text('${reason.label} nên ứng dụng không ước giá.'),
        ],
      );
    }
    final range = price.low == price.high
        ? formatMoney(price.low, price.currency)
        : '${formatMoney(price.low, price.currency)} – '
              '${formatMoney(price.high, price.currency)}';
    return ResultCard(
      icon: Icons.sell_outlined,
      title: 'Giá bán lại',
      children: [
        Text(range, style: theme.textTheme.titleLarge),
        if (price.basis.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text('Căn cứ: ${price.basis}'),
        ],
        const SizedBox(height: 8),
        if (price.grounded && price.sources.isNotEmpty) ...[
          Text('Nguồn tham khảo', style: theme.textTheme.titleSmall),
          for (final s in price.sources)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: Key('price_source_${s.uri}'),
                onPressed: () => _open(s),
                icon: const Icon(Icons.open_in_new, size: 18),
                label: Text(
                  s.title.isEmpty ? s.uri : s.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
        ] else
          const ToneChip(
            label: 'AI ước lượng, không có nguồn tham khảo',
            tone: StatusTone.neutral,
          ),
        const SizedBox(height: 4),
        Text(
          'Chỉ là ước tính để tham khảo, giá thực tế có thể khác.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
