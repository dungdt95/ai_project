import '../../../data/models/loan.dart';

/// Chữ hiển thị theo chiều khoản vay (cho vay / đi vay).
class LoanLabels {
  final bool borrow;
  const LoanLabels(this.borrow);
  factory LoanLabels.of(String direction) => LoanLabels(direction == LoanDirection.borrow);

  String get tab => borrow ? 'Đi vay' : 'Cho vay';
  String get person => borrow ? 'Người cho vay' : 'Người vay';
  String get newPerson => borrow ? 'Thêm người cho vay mới' : 'Thêm người vay mới';
  String get amountField => borrow ? 'Số tiền đi vay' : 'Số tiền cho vay';
  String get dateField => borrow ? 'Ngày đi vay' : 'Ngày cho vay';
  String get returnDateField => 'Ngày dự kiến trả *';
  String get cardTitle => borrow ? 'Đi vay' : 'Cho vay';
  String get totalLoaned => borrow ? 'Đã vay' : 'Đã cho vay';
  String get totalRepaid => borrow ? 'Đã trả' : 'Đã thu hồi';
  String get paidShort => borrow ? 'Đã trả' : 'Đã thu';
  String get outstanding => borrow ? 'Còn phải trả' : 'Còn nợ';
  String get paymentTitle => borrow ? 'Ghi nhận trả nợ' : 'Ghi nhận thu nợ';
  String get paymentButton => borrow ? 'Ghi nhận trả' : 'Ghi nhận thu';
  String get paymentHistory => borrow ? 'Lịch sử trả nợ' : 'Lịch sử thu nợ';
  String get walletOnCreate => borrow ? 'Nhận tiền vào ví' : 'Trích tiền từ ví';
  String get walletOnCreateLabel => borrow ? 'Nhận vào ví' : 'Trích từ ví';
  String get walletOnPayment => borrow ? 'Trừ tiền từ ví' : 'Cộng tiền vào ví';
  String get empty => borrow ? 'Chưa có khoản đi vay nào' : 'Chưa có khoản cho vay nào';
  String get emptyForPerson => borrow ? 'Chưa có khoản đi vay' : 'Chưa có khoản cho vay';
}
