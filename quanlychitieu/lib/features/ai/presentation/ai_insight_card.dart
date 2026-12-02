import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/utils/formatters.dart';
import '../../../services/ai/ai_client.dart';
import '../../../services/ai/ai_insight_service.dart';
import '../../../services/ai/ai_providers.dart';

/// Card "Phân tích AI" ở Báo cáo. Ẩn khi AI tắt hoặc chưa có khóa.
class AiInsightCard extends ConsumerStatefulWidget {
  const AiInsightCard({super.key});

  @override
  ConsumerState<AiInsightCard> createState() => _AiInsightCardState();
}

class _AiInsightCardState extends ConsumerState<AiInsightCard> {
  final _service = AiInsightService();
  AiInsight? _insight;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadCached();
  }

  Future<void> _loadCached() async {
    final c = await _service.cached(DateTime.now());
    if (mounted) setState(() => _insight = c);
  }

  Future<void> _run() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final client = await ref.read(aiConfigServiceProvider).createClient();
      final result = await _service.generate(client, DateTime.now());
      if (mounted) setState(() => _insight = result);
    } on AiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      debugPrint('Phân tích AI lỗi: ${e.runtimeType}');
      if (mounted) setState(() => _error = 'Không phân tích được. Vui lòng thử lại.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!(ref.watch(aiReadyProvider).valueOrNull ?? false)) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final insight = _insight;
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.auto_awesome, size: 20),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('Phân tích AI', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
                if (_busy)
                  const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                else
                  TextButton(onPressed: _run, child: Text(insight == null ? 'Phân tích' : 'Làm mới')),
              ],
            ),
            if (insight == null && _error == null)
              Text(
                'Nhận xét về 3 tháng gần nhất. Chỉ gửi số liệu tổng hợp, không gửi ghi chú hay thông tin người vay.',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            if (_error != null)
              Text(_error!, style: TextStyle(color: scheme.error)),
            if (insight != null) ...[
              for (final b in insight.bullets)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('• '),
                      Expanded(child: Text(b)),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              Text(
                'Cập nhật ${formatDate(insight.createdAt)} '
                '${insight.createdAt.hour.toString().padLeft(2, '0')}:${insight.createdAt.minute.toString().padLeft(2, '0')}',
                style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
              ),
            ],
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => Navigator.pushNamed(context, '/ai-assistant'),
                icon: const Icon(Icons.chat_outlined, size: 18),
                label: const Text('Hỏi trợ lý AI'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
