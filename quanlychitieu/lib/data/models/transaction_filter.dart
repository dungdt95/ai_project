const Object _unset = Object();

/// Bộ lọc giao dịch. Bất biến, có `==`/`hashCode` nên dùng làm key của `.family` được.
class TransactionFilter {
  final String? type;
  final String? startDate;
  final String? endDate;
  final String? keyword;
  final int? categoryId;
  final String? paymentMethod;
  final int? walletId;
  final double? minAmount;
  final double? maxAmount;

  const TransactionFilter({
    this.type,
    this.startDate,
    this.endDate,
    this.keyword,
    this.categoryId,
    this.paymentMethod,
    this.walletId,
    this.minAmount,
    this.maxAmount,
  });

  /// Tham số không truyền = giữ nguyên; truyền `null` = đặt về null.
  TransactionFilter copyWith({
    Object? type = _unset,
    Object? startDate = _unset,
    Object? endDate = _unset,
    Object? keyword = _unset,
    Object? categoryId = _unset,
    Object? paymentMethod = _unset,
    Object? walletId = _unset,
    Object? minAmount = _unset,
    Object? maxAmount = _unset,
  }) =>
      TransactionFilter(
        type: identical(type, _unset) ? this.type : type as String?,
        startDate: identical(startDate, _unset) ? this.startDate : startDate as String?,
        endDate: identical(endDate, _unset) ? this.endDate : endDate as String?,
        keyword: identical(keyword, _unset) ? this.keyword : keyword as String?,
        categoryId: identical(categoryId, _unset) ? this.categoryId : categoryId as int?,
        paymentMethod:
            identical(paymentMethod, _unset) ? this.paymentMethod : paymentMethod as String?,
        walletId: identical(walletId, _unset) ? this.walletId : walletId as int?,
        minAmount: identical(minAmount, _unset) ? this.minAmount : minAmount as double?,
        maxAmount: identical(maxAmount, _unset) ? this.maxAmount : maxAmount as double?,
      );

  @override
  bool operator ==(Object other) =>
      other is TransactionFilter &&
      other.type == type &&
      other.startDate == startDate &&
      other.endDate == endDate &&
      other.keyword == keyword &&
      other.categoryId == categoryId &&
      other.paymentMethod == paymentMethod &&
      other.walletId == walletId &&
      other.minAmount == minAmount &&
      other.maxAmount == maxAmount;

  @override
  int get hashCode => Object.hash(
        type, startDate, endDate, keyword, categoryId, paymentMethod, walletId, minAmount, maxAmount);
}
