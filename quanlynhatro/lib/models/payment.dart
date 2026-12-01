/// Một lần thu tiền của hóa đơn. Bảng `payments` là nguồn sự thật về số đã thu.
class Payment {
  static const String methodTransfer = 'transfer';
  static const String methodCash = 'cash';

  /// Trừ vào tiền cọc khi quyết toán trả phòng. Tính vào Thực thu của báo cáo.
  static const String methodDeposit = 'deposit';

  final int? id;
  final int invoiceId;
  final int amount;
  final DateTime paidAt;
  final String method; // transfer | cash | deposit
  final String? note;

  Payment({
    this.id,
    required this.invoiceId,
    required this.amount,
    DateTime? paidAt,
    this.method = methodTransfer,
    this.note,
  }) : paidAt = paidAt ?? DateTime.now();

  String get methodLabel {
    switch (method) {
      case methodCash:
        return 'Tiền mặt';
      case methodDeposit:
        return 'Trừ tiền cọc';
      default:
        return 'Chuyển khoản';
    }
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'invoice_id': invoiceId,
        'amount': amount,
        'paid_at': paidAt.toIso8601String(),
        'method': method,
        'note': note,
      };

  factory Payment.fromMap(Map<String, dynamic> map) => Payment(
        id: map['id'] as int?,
        invoiceId: map['invoice_id'] as int,
        amount: (map['amount'] as num?)?.toInt() ?? 0,
        paidAt: DateTime.tryParse((map['paid_at'] as String?) ?? '') ??
            DateTime.now(),
        method: (map['method'] as String?) ?? methodTransfer,
        note: map['note'] as String?,
      );
}
