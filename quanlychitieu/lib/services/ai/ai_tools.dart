import '../../core/utils/formatters.dart';
import '../../data/models/loan.dart' show LoanDirection;
import '../../data/repositories/budget_repository.dart';
import '../../data/repositories/deposit_repository.dart';
import '../../data/repositories/finance_summary_repository.dart';
import '../../data/repositories/loan_repository.dart';
import '../../data/repositories/transaction_repository.dart';
import 'ai_client.dart';

/// Tham số sai; thông điệp được trả lại cho AI để nó tự sửa lời gọi.
class AiToolArgException implements Exception {
  final String message;
  const AiToolArgException(this.message);
  @override
  String toString() => message;
}

/// Các hàm chỉ đọc mà trợ lý AI được gọi. Kết quả gọn, không có ghi chú, tên người vay hay SĐT.
class AiTools {
  final FinanceSummaryRepository _summary;
  final TransactionRepository _tx;
  final BudgetRepository _budgets;
  final DepositRepository _deposits;
  final LoanRepository _loans;
  final DateTime Function() _now;

  AiTools({
    FinanceSummaryRepository? summary,
    TransactionRepository? tx,
    BudgetRepository? budgets,
    DepositRepository? deposits,
    LoanRepository? loans,
    DateTime Function()? now,
  })  : _summary = summary ?? FinanceSummaryRepository(),
        _tx = tx ?? TransactionRepository(),
        _budgets = budgets ?? BudgetRepository(),
        _deposits = deposits ?? DepositRepository(),
        _loans = loans ?? LoanRepository(),
        _now = now ?? DateTime.now;

  static const _dateRange = {
    'start': {'type': 'STRING', 'description': 'Ngày bắt đầu yyyy-MM-dd'},
    'end': {'type': 'STRING', 'description': 'Ngày kết thúc yyyy-MM-dd'},
  };

  static const declarations = <AiToolDeclaration>[
    AiToolDeclaration('getSummary', 'Tổng thu nhập, chi tiêu và chênh lệch trong một khoảng ngày.', {
      'type': 'OBJECT',
      'properties': _dateRange,
      'required': ['start', 'end'],
    }),
    AiToolDeclaration('getCategoryTotals', 'Tổng tiền theo từng danh mục (thu hoặc chi) trong một khoảng ngày.', {
      'type': 'OBJECT',
      'properties': {
        'type': {'type': 'STRING', 'enum': ['expense', 'income']},
        ..._dateRange,
      },
      'required': ['type', 'start', 'end'],
    }),
    AiToolDeclaration('getBudgetsStatus', 'Tình hình các ngân sách của tháng hiện tại.', {
      'type': 'OBJECT',
      'properties': <String, dynamic>{},
    }),
    AiToolDeclaration('getUpcomingDeposits', 'Các sổ tiết kiệm sắp đến hạn trong số ngày tới.', {
      'type': 'OBJECT',
      'properties': {
        'days': {'type': 'INTEGER', 'description': 'Số ngày tới, 1 đến 365'},
      },
      'required': ['days'],
    }),
    AiToolDeclaration('getLoansSummary', 'Tổng quan khoản cho vay hoặc đi vay (không có tên người).', {
      'type': 'OBJECT',
      'properties': {
        'direction': {'type': 'STRING', 'enum': ['lend', 'borrow']},
      },
      'required': ['direction'],
    }),
  ];

  /// Chạy hàm [name] với [args]. Tên lạ hoặc tham số sai → [AiToolArgException].
  Future<Map<String, dynamic>> call(String name, Map<String, dynamic> args) async {
    switch (name) {
      case 'getSummary':
        final (start, end) = _range(args);
        final s = await _summary.periodSummary(start, end);
        return {
          'start': start,
          'end': end,
          'income': s.income,
          'expense': s.expense,
          'creditExpense': s.creditExpense,
          'balance': s.balance,
        };
      case 'getCategoryTotals':
        final type = args['type'];
        if (type != 'expense' && type != 'income') {
          throw const AiToolArgException('type phải là "expense" hoặc "income"');
        }
        final (start, end) = _range(args);
        final rows = await _tx.getCategoryTotals(type as String, start, end);
        return {
          'type': type,
          'start': start,
          'end': end,
          'categories': [
            for (final r in rows.take(20)) {'name': r['name'], 'total': (r['total'] as num).toDouble()},
          ],
        };
      case 'getBudgetsStatus':
        final now = _now();
        final list = await _budgets.statusForMonth(now.year, now.month);
        return {
          'month': toIso(now).substring(0, 7),
          'budgets': [
            for (final b in list)
              {
                'name': b.title,
                'limit': b.budget.amount,
                'spent': b.spent,
                'percent': (b.ratio * 100).round(),
              },
          ],
        };
      case 'getUpcomingDeposits':
        final days = args['days'];
        if (days is! num || days != days.roundToDouble() || days < 1 || days > 365) {
          throw const AiToolArgException('days phải là số nguyên từ 1 đến 365');
        }
        final list = await _deposits.getUpcoming(days.toInt(), now: _now());
        return {
          'days': days.toInt(),
          'deposits': [
            for (final d in list)
              {
                'bank': d.bank?.name,
                'amount': d.amount,
                'dueDate': d.dueDate,
                'interestRate': d.interestRate,
              },
          ],
        };
      case 'getLoansSummary':
        final direction = args['direction'];
        if (direction != LoanDirection.lend && direction != LoanDirection.borrow) {
          throw const AiToolArgException('direction phải là "lend" hoặc "borrow"');
        }
        final dir = direction as String;
        final loans = await _loans.getAll(direction: dir);
        final open = loans.where((l) => l.status != 'paid').toList();
        final today = toIso(_now());
        final dueDates = open.map((l) => l.expectedReturnDate).toList()..sort();
        return {
          'direction': dir,
          'outstanding': await _loans.getTotalOutstanding(dir),
          'openLoans': open.length,
          'overdueLoans': open.where((l) => l.expectedReturnDate.compareTo(today) < 0).length,
          'nextDueDate': dueDates.isEmpty ? null : dueDates.first,
        };
      default:
        throw AiToolArgException('Không có hàm "$name"');
    }
  }

  static (String, String) _range(Map<String, dynamic> args) {
    final start = _date(args['start'], 'start');
    final end = _date(args['end'], 'end');
    if (start.compareTo(end) > 0) throw const AiToolArgException('start phải trước hoặc bằng end');
    final s = DateTime.parse(start);
    if (DateTime.parse(end).difference(s).inDays > 366 * 5) {
      throw const AiToolArgException('Khoảng ngày tối đa 5 năm');
    }
    return (start, end);
  }

  static String _date(Object? v, String field) {
    final err = AiToolArgException('$field phải là ngày hợp lệ dạng yyyy-MM-dd');
    if (v is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(v)) throw err;
    final d = DateTime.tryParse(v);
    if (d == null || toIso(d) != v) throw err;
    return v;
  }
}
