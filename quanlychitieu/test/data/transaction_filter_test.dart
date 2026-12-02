import 'package:flutter_test/flutter_test.dart';
import 'package:quanlychitieu/data/models/transaction_filter.dart';

void main() {
  test('hai bộ lọc cùng giá trị bằng nhau và cùng hashCode', () {
    const a = TransactionFilter(type: 'expense', keyword: 'a|b', minAmount: 1);
    const b = TransactionFilter(type: 'expense', keyword: 'a|b', minAmount: 1);
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect({a: 1}[b], 1);
  });

  test('khác ở bất kỳ trường nào thì không bằng nhau', () {
    const base = TransactionFilter();
    expect(base == const TransactionFilter(type: 'income'), isFalse);
    expect(base == const TransactionFilter(startDate: '2026-01-01'), isFalse);
    expect(base == const TransactionFilter(endDate: '2026-01-01'), isFalse);
    expect(base == const TransactionFilter(keyword: 'x'), isFalse);
    expect(base == const TransactionFilter(categoryId: 1), isFalse);
    expect(base == const TransactionFilter(paymentMethod: 'cash'), isFalse);
    expect(base == const TransactionFilter(walletId: 1), isFalse);
    expect(base == const TransactionFilter(minAmount: 0), isFalse);
    expect(base == const TransactionFilter(maxAmount: 0), isFalse);
  });

  test('từ khóa chứa "|" không bị nhầm với bộ lọc khác', () {
    expect(const TransactionFilter(keyword: 'a|b') == const TransactionFilter(keyword: 'a'),
        isFalse);
  });

  test('copyWith giữ nguyên khi không truyền và đặt về null khi truyền null', () {
    const f = TransactionFilter(
        type: 'expense', keyword: 'x', categoryId: 3, walletId: 2, maxAmount: 9);
    expect(f.copyWith(), f);
    final changed = f.copyWith(keyword: 'y');
    expect(changed.keyword, 'y');
    expect(changed.type, 'expense');
    final cleared = f.copyWith(keyword: null, categoryId: null, walletId: null, maxAmount: null);
    expect(cleared.keyword, isNull);
    expect(cleared.categoryId, isNull);
    expect(cleared.walletId, isNull);
    expect(cleared.maxAmount, isNull);
    expect(cleared.type, 'expense');
    expect(cleared, const TransactionFilter(type: 'expense'));
  });
}
