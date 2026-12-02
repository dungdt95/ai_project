import 'bank.dart';

class BankDeposit {
  final int? id;
  final int bankId;
  final double amount;
  final double? interestRate;
  final String startDate;
  final String dueDate;
  final int? termMonths;
  final String status; // 'active' | 'closed'
  final String? note;
  final String? closedDate;
  final double? actualInterest;
  final String createdAt;
  final String updatedAt;
  Bank? bank;

  BankDeposit({
    this.id,
    required this.bankId,
    required this.amount,
    this.interestRate,
    required this.startDate,
    required this.dueDate,
    this.termMonths,
    this.status = 'active',
    this.note,
    this.closedDate,
    this.actualInterest,
    required this.createdAt,
    required this.updatedAt,
    this.bank,
  });

  /// Số ngày từ ngày gửi đến ngày đáo hạn (không âm).
  int get termDays => depositDays(startDate, dueDate);

  /// Lãi dự kiến = gốc × lãi suất/100 × số ngày/365 (lãi đơn, không kỳ hạn gộp).
  double get estimatedInterest =>
      estimateDepositInterest(amount, interestRate, termDays);

  double get estimatedMaturityTotal => amount + estimatedInterest;

  factory BankDeposit.fromMap(Map<String, dynamic> m) => BankDeposit(
        id: m['id'] as int?,
        bankId: m['bank_id'] as int,
        amount: (m['amount'] as num).toDouble(),
        interestRate: m['interest_rate'] != null ? (m['interest_rate'] as num).toDouble() : null,
        startDate: m['start_date'] as String,
        dueDate: m['due_date'] as String,
        termMonths: m['term_months'] as int?,
        status: m['status'] as String? ?? 'active',
        note: m['note'] as String?,
        closedDate: m['closed_date'] as String?,
        actualInterest: (m['actual_interest'] as num?)?.toDouble(),
        createdAt: m['created_at'] as String? ?? DateTime.now().toIso8601String(),
        updatedAt: m['updated_at'] as String? ?? DateTime.now().toIso8601String(),
      );

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'bank_id': bankId,
        'amount': amount,
        'interest_rate': interestRate,
        'start_date': startDate,
        'due_date': dueDate,
        'term_months': termMonths,
        'status': status,
        'note': note,
        'closed_date': closedDate,
        'actual_interest': actualInterest,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };
}

/// Số ngày giữa hai ngày `yyyy-MM-dd` (tính theo UTC để không lệch vì giờ mùa hè).
int depositDays(String startDate, String dueDate) {
  final s = DateTime.parse(startDate);
  final e = DateTime.parse(dueDate);
  final days = DateTime.utc(e.year, e.month, e.day)
      .difference(DateTime.utc(s.year, s.month, s.day))
      .inDays;
  return days < 0 ? 0 : days;
}

/// Lãi đơn: [amount] × [ratePercent]/100 × [days]/365; không có lãi suất → 0.
double estimateDepositInterest(double amount, double? ratePercent, int days) {
  if (ratePercent == null || ratePercent <= 0 || days <= 0) return 0;
  return amount * ratePercent / 100 * days / 365;
}
