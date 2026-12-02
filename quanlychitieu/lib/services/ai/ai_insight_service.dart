import 'dart:convert';
import '../../core/utils/formatters.dart';
import '../../data/repositories/budget_repository.dart';
import '../../data/repositories/finance_summary_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../../data/repositories/transaction_repository.dart';
import 'ai_client.dart';

const Map<String, dynamic> kInsightSchema = {
  'type': 'OBJECT',
  'properties': {
    'insights': {
      'type': 'ARRAY',
      'items': {'type': 'STRING'},
      'description': '3 đến 5 nhận xét ngắn bằng tiếng Việt',
    },
  },
  'required': ['insights'],
};

class AiInsight {
  final List<String> bullets;
  final DateTime createdAt;
  const AiInsight(this.bullets, this.createdAt);
}

/// Phân tích chi tiêu bằng AI. Chỉ gửi số liệu tổng hợp (tổng thu/chi, chi theo tên danh mục,
/// trạng thái ngân sách); không gửi ghi chú, tên người vay hay SĐT.
class AiInsightService {
  final FinanceSummaryRepository _summary;
  final TransactionRepository _tx;
  final BudgetRepository _budgets;
  final SettingsRepository _settings;

  AiInsightService({
    FinanceSummaryRepository? summary,
    TransactionRepository? tx,
    BudgetRepository? budgets,
    SettingsRepository? settings,
  })  : _summary = summary ?? FinanceSummaryRepository(),
        _tx = tx ?? TransactionRepository(),
        _budgets = budgets ?? BudgetRepository(),
        _settings = settings ?? SettingsRepository();

  static String cacheKey(DateTime now) => 'ai_insight_${toIso(now).substring(0, 7)}';

  /// Nhận xét đã lưu cho tháng của [now]; null nếu chưa có hoặc dữ liệu cache hỏng.
  Future<AiInsight?> cached(DateTime now) async {
    final raw = await _settings.get(cacheKey(now));
    if (raw == null) return null;
    try {
      final j = jsonDecode(raw);
      if (j is! Map) return null;
      final bullets = (j['bullets'] as List).whereType<String>().toList();
      final at = DateTime.tryParse(j['at'] as String? ?? '');
      if (bullets.isEmpty || at == null) return null;
      return AiInsight(bullets, at);
    } catch (_) {
      return null;
    }
  }

  /// Dữ liệu sẽ gửi đi: 3 tháng gần nhất (gồm tháng hiện tại) + ngân sách tháng này.
  Future<Map<String, dynamic>> buildPayload(DateTime now) async {
    final months = <Map<String, dynamic>>[];
    for (var i = 2; i >= 0; i--) {
      final first = DateTime(now.year, now.month - i, 1);
      final start = toIso(first);
      final end = toIso(DateTime(first.year, first.month + 1, 0));
      final s = await _summary.periodSummary(start, end);
      final cats = await _tx.getCategoryTotals('expense', start, end);
      months.add({
        'month': start.substring(0, 7),
        'income': s.income,
        'expense': s.expense,
        'expenseByCategory': {
          for (final c in cats) c['name'] as String: (c['total'] as num).toDouble(),
        },
      });
    }
    final budgets = await _budgets.statusForMonth(now.year, now.month);
    return {
      'currency': 'VND',
      'months': months,
      'budgetsThisMonth': [
        for (final b in budgets)
          {'name': b.title, 'limit': b.budget.amount, 'spent': b.spent},
      ],
    };
  }

  /// Gọi AI, lưu cache rồi trả kết quả.
  Future<AiInsight> generate(AiClient client, DateTime now) async {
    final payload = await buildPayload(now);
    final prompt = 'Dưới đây là số liệu thu chi tổng hợp của một người dùng (đơn vị đồng). '
        'Hãy đưa ra 3 đến 5 nhận xét/gợi ý ngắn gọn, cụ thể bằng tiếng Việt về xu hướng chi tiêu, '
        'danh mục tăng bất thường và tình hình ngân sách. Không bịa số ngoài dữ liệu.\n'
        '${jsonEncode(payload)}';
    final json = await client.generateJson(prompt, kInsightSchema);
    final raw = json['insights'];
    final bullets = raw is List
        ? [for (final b in raw) if (b is String && b.trim().isNotEmpty) b.trim()].take(5).toList()
        : <String>[];
    if (bullets.isEmpty) {
      throw const AiException(AiErrorCode.badResponse, 'AI trả về kết quả không hợp lệ. Hãy thử lại.');
    }
    final insight = AiInsight(bullets, now);
    await _settings.set(
        cacheKey(now), jsonEncode({'bullets': bullets, 'at': now.toIso8601String()}));
    return insight;
  }
}
