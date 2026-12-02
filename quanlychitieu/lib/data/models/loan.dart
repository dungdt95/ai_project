import 'borrower.dart';
import 'loan_payment.dart';

class Loan {
  final int? id;
  final int borrowerId;
  final double amount;
  final String loanDate;
  final String expectedReturnDate;
  final double interestRate;
  final String status; // 'unpaid'|'partial'|'paid'|'overdue'
  final String? note;
  final String direction; // LoanDirection.lend | borrow
  final String createdAt;
  final String updatedAt;
  Borrower? borrower;
  List<LoanPayment> payments;

  Loan({
    this.id,
    required this.borrowerId,
    required this.amount,
    required this.loanDate,
    required this.expectedReturnDate,
    this.interestRate = 0,
    this.status = 'unpaid',
    this.note,
    this.direction = LoanDirection.lend,
    required this.createdAt,
    required this.updatedAt,
    this.borrower,
    this.payments = const [],
  });

  double get totalPaid => payments.fold(0, (s, p) => s + p.amount);
  double get remaining => amount - totalPaid;
  bool get isBorrow => direction == LoanDirection.borrow;

  /// Lãi đơn ước tính (%/năm) trên số gốc còn lại từ [from] đến [to] (mặc định: ngày vay →
  /// ngày dự kiến trả). Chỉ để hiển thị, không ghi vào số liệu.
  double estimatedInterest({DateTime? from, DateTime? to}) {
    if (interestRate <= 0 || remaining <= 0) return 0;
    final start = from ?? DateTime.parse(loanDate);
    final end = to ?? DateTime.parse(expectedReturnDate);
    final days = DateTime.utc(end.year, end.month, end.day)
        .difference(DateTime.utc(start.year, start.month, start.day))
        .inDays;
    return days <= 0 ? 0 : remaining * interestRate / 100 * days / 365;
  }

  factory Loan.fromMap(Map<String, dynamic> m) => Loan(
        id: m['id'] as int?,
        borrowerId: m['borrower_id'] as int,
        amount: (m['amount'] as num).toDouble(),
        loanDate: m['loan_date'] as String,
        expectedReturnDate: m['expected_return_date'] as String,
        interestRate: (m['interest_rate'] as num? ?? 0).toDouble(),
        status: m['status'] as String? ?? 'unpaid',
        note: m['note'] as String?,
        direction: m['direction'] as String? ?? LoanDirection.lend,
        createdAt: m['created_at'] as String? ?? DateTime.now().toIso8601String(),
        updatedAt: m['updated_at'] as String? ?? DateTime.now().toIso8601String(),
      );

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'borrower_id': borrowerId,
        'amount': amount,
        'loan_date': loanDate,
        'expected_return_date': expectedReturnDate,
        'interest_rate': interestRate,
        'status': status,
        'note': note,
        'direction': direction,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };
}

/// Chiều khoản vay: `lend` = mình cho người khác vay, `borrow` = mình đi vay.
class LoanDirection {
  static const lend = 'lend';
  static const borrow = 'borrow';
}
