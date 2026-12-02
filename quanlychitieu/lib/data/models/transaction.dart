import '../models/category.dart';

class Transaction {
  final int? id;
  final String type; // 'income' | 'expense' | 'transfer'
  final double amount;
  final int categoryId;
  final String date;
  final String? note;
  final String? paymentMethod;
  final int? walletId;
  final int? targetWalletId; // chỉ dùng cho 'transfer'
  /// Giao dịch sinh ra từ sổ tiết kiệm / khoản vay (xem [TxRef]); null = giao dịch thường.
  final String? refType;
  final int? refId;
  final String createdAt;
  final String updatedAt;
  Category? category;
  // Tên ví, chỉ có khi đọc qua TransactionRepository.getAll (JOIN).
  final String? walletName;
  final String? targetWalletName;

  Transaction({
    this.id,
    required this.type,
    required this.amount,
    required this.categoryId,
    required this.date,
    this.note,
    this.paymentMethod,
    this.walletId,
    this.targetWalletId,
    this.refType,
    this.refId,
    required this.createdAt,
    required this.updatedAt,
    this.category,
    this.walletName,
    this.targetWalletName,
  });

  bool get isTransfer => type == 'transfer';
  bool get isLinked => refType != null;

  /// "Ví nguồn → ví đích"; phía NULL của giao dịch liên kết hiện tên sổ/khoản vay.
  String get transferLabel {
    final ext = TxRef.externalLabel(refType);
    return '${walletId == null ? ext : (walletName ?? '?')} → '
        '${targetWalletId == null ? ext : (targetWalletName ?? '?')}';
  }

  factory Transaction.fromMap(Map<String, dynamic> m) => Transaction(
        id: m['id'] as int?,
        type: m['type'] as String,
        amount: (m['amount'] as num).toDouble(),
        categoryId: m['category_id'] as int,
        date: m['date'] as String,
        note: m['note'] as String?,
        paymentMethod: m['payment_method'] as String?,
        walletId: m['wallet_id'] as int?,
        targetWalletId: m['target_wallet_id'] as int?,
        refType: m['ref_type'] as String?,
        refId: m['ref_id'] as int?,
        createdAt: m['created_at'] as String? ?? DateTime.now().toIso8601String(),
        updatedAt: m['updated_at'] as String? ?? DateTime.now().toIso8601String(),
        walletName: m['wallet_name'] as String?,
        targetWalletName: m['target_wallet_name'] as String?,
      );

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'type': type,
        'amount': amount,
        'category_id': categoryId,
        'date': date,
        'note': note,
        'payment_method': paymentMethod,
        'wallet_id': walletId,
        'target_wallet_id': targetWalletId,
        'ref_type': refType,
        'ref_id': refId,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };
}

/// Giá trị của `transactions.ref_type`: nguồn sinh ra giao dịch liên kết.
class TxRef {
  static const depositOpen = 'deposit_open';
  static const depositClose = 'deposit_close';
  static const depositInterest = 'deposit_interest';
  static const loanOut = 'loan_out';
  static const loanIn = 'loan_in';
  static const loanPayment = 'loan_payment';

  static bool isDeposit(String? ref) => ref != null && ref.startsWith('deposit_');
  static bool isLoan(String? ref) => ref != null && ref.startsWith('loan_');

  /// Tên "phía ngoài ví" của chuyển tiền một phía NULL.
  static String externalLabel(String? ref) => isDeposit(ref) ? 'Sổ tiết kiệm' : 'Khoản vay';
}
