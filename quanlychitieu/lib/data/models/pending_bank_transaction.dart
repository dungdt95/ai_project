/// Trạng thái của giao dịch ngân hàng đang chờ duyệt.
class PendingBankStatus {
  static const pending = 'pending';
  static const approved = 'approved';
  static const dismissed = 'dismissed';
}

/// Giao dịch chi tiêu gợi ý từ thông báo ngân hàng/ví, chờ người dùng xác nhận.
class PendingBankTransaction {
  final int? id;
  final String packageName;
  final String? bankCode;
  final String bankName;
  final String? rawTitle;
  final String rawBody;
  final double amount;
  final String type; // mặc định 'expense'
  final int? suggestedCategoryId;
  final int? suggestedWalletId;
  final String? suggestedNote;
  final String txDate; // yyyy-MM-dd
  final String receivedAt; // ISO-8601
  final String dedupeHash;
  final String status; // PendingBankStatus
  final int? createdTxId;

  // Chỉ có khi đọc qua PendingBankTxRepository.getPending() (JOIN).
  final String? categoryName;
  final String? categoryIcon;
  final String? categoryColor;
  final String? walletName;

  const PendingBankTransaction({
    this.id,
    required this.packageName,
    this.bankCode,
    required this.bankName,
    this.rawTitle,
    required this.rawBody,
    required this.amount,
    this.type = 'expense',
    this.suggestedCategoryId,
    this.suggestedWalletId,
    this.suggestedNote,
    required this.txDate,
    required this.receivedAt,
    required this.dedupeHash,
    this.status = PendingBankStatus.pending,
    this.createdTxId,
    this.categoryName,
    this.categoryIcon,
    this.categoryColor,
    this.walletName,
  });

  factory PendingBankTransaction.fromMap(Map<String, dynamic> m) {
    return PendingBankTransaction(
      id: _asInt(m['id']),
      packageName: _asString(m['package_name']) ?? '',
      bankCode: _asString(m['bank_code']),
      bankName: _asString(m['bank_name']) ?? '',
      rawTitle: _asString(m['raw_title']),
      rawBody: _asString(m['raw_body']) ?? '',
      amount: _asDouble(m['amount']) ?? 0,
      type: _asString(m['type']) ?? 'expense',
      suggestedCategoryId: _asInt(m['suggested_category_id']),
      suggestedWalletId: _asInt(m['suggested_wallet_id']),
      suggestedNote: _asString(m['suggested_note']),
      txDate: _asString(m['tx_date']) ?? '',
      receivedAt: _asString(m['received_at']) ?? '',
      dedupeHash: _asString(m['dedupe_hash']) ?? '',
      status: _asString(m['status']) ?? PendingBankStatus.pending,
      createdTxId: _asInt(m['created_tx_id']),
      categoryName: _asString(m['cat_name']) ?? _asString(m['category_name']),
      categoryIcon: _asString(m['cat_icon']) ?? _asString(m['category_icon']),
      categoryColor: _asString(m['cat_color']) ?? _asString(m['category_color']),
      walletName: _asString(m['wallet_name']),
    );
  }

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'package_name': packageName,
        'bank_code': bankCode,
        'bank_name': bankName,
        'raw_title': rawTitle,
        'raw_body': rawBody,
        'amount': amount,
        'type': type,
        'suggested_category_id': suggestedCategoryId,
        'suggested_wallet_id': suggestedWalletId,
        'suggested_note': suggestedNote,
        'tx_date': txDate,
        'received_at': receivedAt,
        'dedupe_hash': dedupeHash,
        'status': status,
        'created_tx_id': createdTxId,
      };

  PendingBankTransaction copyWith({
    int? id,
    String? packageName,
    String? bankCode,
    String? bankName,
    String? rawTitle,
    String? rawBody,
    double? amount,
    String? type,
    int? suggestedCategoryId,
    int? suggestedWalletId,
    String? suggestedNote,
    String? txDate,
    String? receivedAt,
    String? dedupeHash,
    String? status,
    int? createdTxId,
    String? categoryName,
    String? categoryIcon,
    String? categoryColor,
    String? walletName,
  }) {
    return PendingBankTransaction(
      id: id ?? this.id,
      packageName: packageName ?? this.packageName,
      bankCode: bankCode ?? this.bankCode,
      bankName: bankName ?? this.bankName,
      rawTitle: rawTitle ?? this.rawTitle,
      rawBody: rawBody ?? this.rawBody,
      amount: amount ?? this.amount,
      type: type ?? this.type,
      suggestedCategoryId: suggestedCategoryId ?? this.suggestedCategoryId,
      suggestedWalletId: suggestedWalletId ?? this.suggestedWalletId,
      suggestedNote: suggestedNote ?? this.suggestedNote,
      txDate: txDate ?? this.txDate,
      receivedAt: receivedAt ?? this.receivedAt,
      dedupeHash: dedupeHash ?? this.dedupeHash,
      status: status ?? this.status,
      createdTxId: createdTxId ?? this.createdTxId,
      categoryName: categoryName ?? this.categoryName,
      categoryIcon: categoryIcon ?? this.categoryIcon,
      categoryColor: categoryColor ?? this.categoryColor,
      walletName: walletName ?? this.walletName,
    );
  }

  static int? _asInt(Object? v) => v is int ? v : (v is num ? v.toInt() : null);

  static double? _asDouble(Object? v) => v is num ? v.toDouble() : null;

  static String? _asString(Object? v) => v is String ? v : null;
}
