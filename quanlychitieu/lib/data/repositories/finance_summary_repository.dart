import '../database/app_database.dart';
import '../models/loan.dart' show LoanDirection;
import '../models/wallet.dart';
import '../../core/utils/formatters.dart';
import 'deposit_repository.dart';
import 'loan_repository.dart';
import 'wallet_repository.dart';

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
  /// Số dư từng ví (kể cả ví đã lưu trữ), để thẻ tài sản liệt kê.
  final List<WalletBalance> wallets;
  const NetWorth({
    this.cash = 0,
    this.deposits = 0,
    this.lent = 0,
    this.creditDebt = 0,
    this.borrowed = 0,
    this.wallets = const [],
  });

  double get total => cash + deposits + lent - creditDebt - borrowed;
}

/// Nơi duy nhất tính số liệu tổng hợp để mọi màn hiển thị cùng một con số.
class FinanceSummaryRepository {
  final _db = AppDatabase();
  final _deposits = DepositRepository();
  final _loans = LoanRepository();
  final _wallets = WalletRepository();

  /// Chỉ lấy `income`/`expense` nên `transfer` không bao giờ lọt vào.
  /// "Chi bằng tín dụng" = chi từ ví loại credit.
  Future<PeriodSummary> periodSummary(String startDate, String endDate) async {
    final db = await _db.database;
    final rows = await db.rawQuery('''
      SELECT
        COALESCE(SUM(CASE WHEN t.type = 'income' THEN t.amount ELSE 0 END), 0) AS income,
        COALESCE(SUM(CASE WHEN t.type = 'expense' THEN t.amount ELSE 0 END), 0) AS expense,
        COALESCE(SUM(CASE WHEN t.type = 'expense' AND w.type = 'credit' THEN t.amount ELSE 0 END), 0) AS credit
      FROM transactions t
      LEFT JOIN wallets w ON t.wallet_id = w.id
      WHERE t.type IN ('income', 'expense') AND t.date >= ? AND t.date <= ?
    ''', [startDate, endDate]);
    final r = rows.first;
    return PeriodSummary(
      income: (r['income'] as num).toDouble(),
      expense: (r['expense'] as num).toDouble(),
      creditExpense: (r['credit'] as num).toDouble(),
    );
  }

  /// Giao dịch tính đến hết [today] (mặc định hôm nay, dạng yyyy-MM-dd).
  /// Tiền mặt/TK = Σ số dư ví không phải credit; dư nợ tín dụng = −Σ số dư ví credit
  /// (âm nếu trả dư thẻ, không kẹp về 0).
  Future<NetWorth> netWorth({String? today}) async {
    final until = today ?? toIso(DateTime.now());
    final balances = await _wallets.balances(upTo: until);
    var cash = 0.0;
    var creditBalance = 0.0;
    for (final b in balances) {
      if (b.wallet.isCredit) {
        creditBalance += b.balance;
      } else {
        cash += b.balance;
      }
    }
    // Cùng mốc ngày với số dư ví: sổ/khoản vay ghi ngày tương lai chưa trích ví nên chưa tính.
    final deposits = await _deposits.getTotalActive(asOf: until);
    final lent = await _loans.getTotalOutstanding(LoanDirection.lend, until);
    final borrowed = await _loans.getTotalOutstanding(LoanDirection.borrow, until);
    return NetWorth(
      cash: cash,
      deposits: deposits,
      lent: lent,
      creditDebt: -creditBalance,
      borrowed: borrowed,
      wallets: balances,
    );
  }
}
