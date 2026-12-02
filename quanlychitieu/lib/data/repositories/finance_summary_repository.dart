import '../database/app_database.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/payment_method.dart';
import 'deposit_repository.dart';
import 'loan_repository.dart';

/// Thu/chi của một kỳ. `expense` gồm cả chi bằng thẻ tín dụng (xem §1 của plan).
class PeriodSummary {
  final double income;
  final double expense;
  final double creditExpense;
  const PeriodSummary({this.income = 0, this.expense = 0, this.creditExpense = 0});

  double get balance => income - expense;
}

class NetWorth {
  final double cash;
  final double deposits;
  final double lent;
  final double creditDebt;
  final double borrowed;
  const NetWorth({
    this.cash = 0,
    this.deposits = 0,
    this.lent = 0,
    this.creditDebt = 0,
    this.borrowed = 0,
  });

  double get total => cash + deposits + lent - creditDebt - borrowed;
}

/// Nơi duy nhất tính số liệu tổng hợp để mọi màn hiển thị cùng một con số.
class FinanceSummaryRepository {
  final _db = AppDatabase();
  final _deposits = DepositRepository();
  final _loans = LoanRepository();

  /// Chỉ lấy `income`/`expense` nên `transfer` không bao giờ lọt vào.
  Future<PeriodSummary> periodSummary(String startDate, String endDate) async {
    final db = await _db.database;
    final rows = await db.rawQuery('''
      SELECT
        COALESCE(SUM(CASE WHEN type = 'income' THEN amount ELSE 0 END), 0) AS income,
        COALESCE(SUM(CASE WHEN type = 'expense' THEN amount ELSE 0 END), 0) AS expense,
        COALESCE(SUM(CASE WHEN type = 'expense' AND payment_method = ? THEN amount ELSE 0 END), 0) AS credit
      FROM transactions
      WHERE date >= ? AND date <= ?
    ''', [PaymentMethods.credit, startDate, endDate]);
    final r = rows.first;
    return PeriodSummary(
      income: (r['income'] as num).toDouble(),
      expense: (r['expense'] as num).toDouble(),
      creditExpense: (r['credit'] as num).toDouble(),
    );
  }

  /// Giao dịch tính đến hết [today] (mặc định hôm nay, dạng yyyy-MM-dd).
  Future<NetWorth> netWorth({String? today}) async {
    final db = await _db.database;
    final until = today ?? toIso(DateTime.now());
    final rows = await db.rawQuery('''
      SELECT
        COALESCE(SUM(CASE WHEN type = 'income' THEN amount ELSE 0 END), 0) AS income,
        COALESCE(SUM(CASE WHEN type = 'expense' AND COALESCE(payment_method, '') != ? THEN amount ELSE 0 END), 0) AS cash_expense,
        COALESCE(SUM(CASE WHEN type = 'expense' AND payment_method = ? THEN amount ELSE 0 END), 0) AS credit
      FROM transactions
      WHERE date <= ?
    ''', [PaymentMethods.credit, PaymentMethods.credit, until]);
    final r = rows.first;
    final deposits = await _deposits.getTotalActive();
    final lent = await _loans.getTotalOutstanding();
    return NetWorth(
      cash: (r['income'] as num).toDouble() - (r['cash_expense'] as num).toDouble(),
      deposits: deposits,
      lent: lent,
      creditDebt: (r['credit'] as num).toDouble(),
    );
  }
}
