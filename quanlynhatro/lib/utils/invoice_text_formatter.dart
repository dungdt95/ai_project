// Định dạng hóa đơn / nhắc nợ thành văn bản (thuần Dart, không import Flutter).

import '../models/invoice.dart';
import 'format_utils.dart';

String _vnd(int v) => FormatUtils.moneyVnd(v);

/// Các dòng thông tin thanh toán; chỉ in khi địa điểm có STK.
List<String> _paymentLines({
  String? bankName,
  String? bankAccount,
  String? bankHolder,
  String? transferContent,
}) {
  final acc = bankAccount?.trim() ?? '';
  if (acc.isEmpty) return const [];
  final bank = bankName?.trim() ?? '';
  final holder = bankHolder?.trim() ?? '';
  final content = transferContent?.trim() ?? '';
  return [
    'THÔNG TIN THANH TOÁN',
    if (bank.isNotEmpty) 'Ngân hàng: $bank',
    'STK: $acc',
    if (holder.isNotEmpty) 'Chủ TK: $holder',
    if (content.isNotEmpty) 'Nội dung CK: $content',
  ];
}

String formatInvoiceText({
  required Invoice inv,
  required String roomNumber,
  required String buildingName,
  String? tenantName,
  String? bankName,
  String? bankAccount,
  String? bankHolder,
  String? transferContent,
  String? footer,
}) {
  final lines = <String>[
    'HÓA ĐƠN TIỀN NHÀ - ${FormatUtils.monthName(inv.month, inv.year).toUpperCase()}',
    buildingName,
    'Phòng $roomNumber${(tenantName ?? '').trim().isEmpty ? '' : ' - ${tenantName!.trim()}'}',
    '',
    'Tiền phòng: ${_vnd(inv.rentFee)}',
    if (inv.internetFee > 0) 'Mạng internet: ${_vnd(inv.internetFee)}',
    if (inv.elevatorFee > 0) 'Thang máy, vệ sinh: ${_vnd(inv.elevatorFee)}',
    if (inv.washingFee > 0) 'Máy giặt: ${_vnd(inv.washingFee)}',
    'Điện: ${inv.elecOld} → ${inv.elecNew} (${inv.elecUsed} kWh × '
        '${_vnd(inv.elecUnitPrice)}) = ${_vnd(inv.elecFee)}',
    'Nước: ${inv.waterOld} → ${inv.waterNew} (${inv.waterUsed} m³ × '
        '${_vnd(inv.waterUnitPrice)}) = ${_vnd(inv.waterFee)}',
    if (inv.extraFee != 0)
      '${inv.extraFee > 0 ? 'Phụ phí' : 'Giảm trừ'}'
          '${(inv.extraFeeNote ?? '').trim().isEmpty ? '' : ' (${inv.extraFeeNote!.trim()})'}'
          ': ${inv.extraFee > 0 ? '' : '-'}${_vnd(inv.extraFee.abs())}',
    '',
    if (inv.prevDebt == 0 && inv.paidAmount == 0)
      'TỔNG CỘNG: ${_vnd(inv.total)}'
    else ...[
      'Cộng tháng này: ${_vnd(inv.total)}',
      if (inv.prevDebt > 0) 'Nợ cũ: ${_vnd(inv.prevDebt)}',
      if (inv.paidAmount > 0) 'Đã thu: ${_vnd(inv.paidAmount)}',
      'CÒN PHẢI TRẢ: ${_vnd(inv.remaining)}',
    ],
    if ((inv.notes ?? '').trim().isNotEmpty) 'Ghi chú: ${inv.notes!.trim()}',
  ];
  final pay = _paymentLines(
    bankName: bankName,
    bankAccount: bankAccount,
    bankHolder: bankHolder,
    transferContent: transferContent,
  );
  if (pay.isNotEmpty) lines..add('')..addAll(pay);
  if ((footer ?? '').trim().isNotEmpty) lines..add('')..add(footer!.trim());
  return lines.join('\n');
}

String formatReminderText({
  required Invoice inv,
  required String roomNumber,
  required String buildingName,
  String? tenantName,
  String? bankName,
  String? bankAccount,
  String? bankHolder,
  String? transferContent,
}) {
  final name = (tenantName ?? '').trim();
  final lines = <String>[
    'Chào${name.isEmpty ? '' : ' $name'}, $buildingName xin nhắc phòng $roomNumber '
        'đóng tiền nhà ${FormatUtils.monthName(inv.month, inv.year).toLowerCase()}.',
    'Số tiền: ${_vnd(inv.remaining)}'
        '${inv.prevDebt > 0 ? ' (gồm nợ cũ ${_vnd(inv.prevDebt)})' : ''}',
    ..._paymentLines(
      bankName: bankName,
      bankAccount: bankAccount,
      bankHolder: bankHolder,
      transferContent: transferContent,
    ),
    'Cảm ơn bạn!',
  ];
  return lines.join('\n');
}
