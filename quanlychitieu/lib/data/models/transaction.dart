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
    required this.createdAt,
    required this.updatedAt,
    this.category,
    this.walletName,
    this.targetWalletName,
  });

  bool get isTransfer => type == 'transfer';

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
        'created_at': createdAt,
        'updated_at': updatedAt,
      };
}
