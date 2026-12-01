import 'package:flutter/material.dart';

import '../config/constants.dart';
import '../utils/checkout_calc.dart';
import '../utils/format_utils.dart';

/// Dữ liệu để vẽ "Phiếu quyết toán trả phòng".
class CheckoutReceiptData {
  final String buildingName;
  final String? address;
  final String roomNumber;
  final String tenantName;
  final DateTime? moveIn;
  final DateTime moveOut;
  final List<ReceiptLine> lines;
  final int totalOwed;
  final int deposit;
  final int depositUsed;
  final int refund;
  final int extraToPay;

  /// Số tiền khách đã đóng thêm ngay khi quyết toán (0 = chưa thu).
  final int collectedNow;
  final String? collectMethodLabel;

  const CheckoutReceiptData({
    required this.buildingName,
    this.address,
    required this.roomNumber,
    required this.tenantName,
    this.moveIn,
    required this.moveOut,
    required this.lines,
    required this.totalOwed,
    required this.deposit,
    required this.depositUsed,
    required this.refund,
    required this.extraToPay,
    this.collectedNow = 0,
    this.collectMethodLabel,
  });
}

/// Phiếu quyết toán trả phòng (bọc RepaintBoundary ở nơi gọi để xuất ảnh).
/// Chỉ ghi số tiền, không hiển thị số tài khoản.
class CheckoutReceipt extends StatelessWidget {
  final CheckoutReceiptData data;
  const CheckoutReceipt({super.key, required this.data});

  Widget _kv(String k, String v, {bool bold = false, Color? color}) {
    final style = TextStyle(
        fontSize: 14,
        fontWeight: bold ? FontWeight.bold : FontWeight.normal,
        color: color ?? Colors.black87);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(k, style: style)),
          const SizedBox(width: 8),
          Text(v, style: style),
        ],
      ),
    );
  }

  Widget _sign(String title) => Expanded(
        child: Column(
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
            const Text('(ký, ghi rõ họ tên)',
                style: TextStyle(fontSize: 11, color: Colors.black54)),
            const SizedBox(height: 56),
            Container(height: 1, color: Colors.black38),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final d = data;
    final hasRefund = d.refund > 0;
    final needPay = d.extraToPay > 0;
    final Color resultColor = needPay ? Colors.orange.shade800 : Colors.green.shade700;
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('PHIẾU QUYẾT TOÁN TRẢ PHÒNG',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primaryDark)),
          const SizedBox(height: 8),
          Text(d.buildingName,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w600)),
          if ((d.address ?? '').isNotEmpty)
            Text(d.address!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: Colors.black54)),
          const Divider(height: 24),
          _kv('Phòng', d.roomNumber, bold: true),
          _kv('Khách thuê', d.tenantName, bold: true),
          if (d.moveIn != null) _kv('Ngày vào ở', FormatUtils.date(d.moveIn)),
          _kv('Ngày trả phòng', FormatUtils.date(d.moveOut)),
          const Divider(height: 24),
          const Text('Chi tiết các khoản',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          for (final l in d.lines)
            _kv(l.label,
                '${l.isCredit ? '−' : ''}${FormatUtils.money(l.amount)}đ'),
          const Divider(height: 24),
          _kv('Tổng khách phải trả', '${FormatUtils.money(d.totalOwed)}đ',
              bold: true),
          _kv('Tiền cọc đã nhận', '${FormatUtils.money(d.deposit)}đ'),
          if (d.depositUsed > 0)
            _kv('Trừ tiền cọc vào các khoản trên',
                '−${FormatUtils.money(d.depositUsed)}đ'),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: resultColor.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: resultColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (hasRefund)
                  _kv('HOÀN LẠI KHÁCH', '${FormatUtils.money(d.refund)}đ',
                      bold: true, color: resultColor)
                else if (needPay)
                  _kv('KHÁCH CẦN ĐÓNG THÊM',
                      '${FormatUtils.money(d.extraToPay)}đ',
                      bold: true, color: resultColor)
                else
                  _kv('Tiền cọc vừa đủ, hai bên không phải thanh toán thêm',
                      '0đ',
                      bold: true, color: resultColor),
                if (needPay && d.collectedNow > 0)
                  Text(
                      'Đã thu ${FormatUtils.money(d.collectedNow)}đ'
                      '${d.collectMethodLabel == null ? '' : ' (${d.collectMethodLabel})'}',
                      style: const TextStyle(fontSize: 12)),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _sign('Chủ nhà'),
              const SizedBox(width: 24),
              _sign('Khách thuê'),
            ],
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}
