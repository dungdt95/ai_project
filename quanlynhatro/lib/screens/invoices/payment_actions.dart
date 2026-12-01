import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../config/constants.dart';
import '../../models/invoice.dart';
import '../../models/payment.dart';
import '../../providers/app_state.dart';
import '../../utils/format_utils.dart';

/// Màu + nhãn hiển thị cho trạng thái thanh toán (dùng chung các màn hình).
({String label, Color color}) paymentStatusStyle(PaymentStatus s) {
  switch (s) {
    case PaymentStatus.paid:
      return (label: 'Đã thu', color: AppColors.statusOccupied);
    case PaymentStatus.partial:
      return (label: 'Thu 1 phần', color: Colors.blue.shade700);
    case PaymentStatus.carried:
      return (label: 'Đã kết chuyển', color: Colors.grey.shade600);
    case PaymentStatus.unpaid:
      return (label: 'Chưa thu', color: Colors.orange);
  }
}

/// Tick nhanh "đã thu" / bỏ tick (dùng ở danh sách HĐ và chi tiết HĐ).
/// - Chưa đủ: ghi 1 payment bằng số còn thiếu.
/// - Đã đủ: xóa toàn bộ payments (xác nhận nếu có hơn 1 lần thu).
/// Hiện SnackBar "Hoàn tác" khôi phục đúng danh sách payments trước đó.
/// Trả true nếu dữ liệu đã đổi.
Future<bool> togglePaidQuick(
  BuildContext context,
  AppState app,
  Invoice inv,
) async {
  final messenger = ScaffoldMessenger.of(context);
  if (inv.paymentStatus == PaymentStatus.carried) {
    messenger.showSnackBar(const SnackBar(
        content: Text('Hóa đơn này đã kết chuyển nợ sang tháng sau, '
            'không thu tiền ở đây nữa')));
    return false;
  }
  final id = inv.id!;
  final before = await app.paymentRepo.listByInvoice(id);
  final clearing = inv.paymentStatus == PaymentStatus.paid;

  if (clearing && before.length > 1) {
    if (!context.mounted) return false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Bỏ đánh dấu đã thu'),
        content: Text('Hóa đơn này có ${before.length} lần thu. '
            'Bỏ đánh dấu sẽ XÓA TOÀN BỘ các lần thu. Tiếp tục?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Xóa hết', style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (ok != true) return false;
  }

  if (clearing) {
    await app.paymentRepo.deleteByInvoice(id);
  } else {
    if (inv.remaining <= 0) return false;
    await app.paymentRepo.markPaidQuick(id);
  }
  app.notifyDataChanged();

  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(
    content: Text(clearing ? 'Đã bỏ đánh dấu đã thu' : 'Đã đánh dấu đã thu'),
    action: SnackBarAction(
      label: 'Hoàn tác',
      onPressed: () async {
        await app.paymentRepo.replaceAll(id, before);
        app.notifyDataChanged();
      },
    ),
  ));
  return true;
}

/// Hộp thoại ghi nhận 1 lần thanh toán. Trả Payment (chưa lưu) hoặc null.
Future<Payment?> showRecordPaymentDialog(
    BuildContext context, Invoice inv) {
  return showDialog<Payment>(
    context: context,
    builder: (_) => _RecordPaymentDialog(invoice: inv),
  );
}

class _RecordPaymentDialog extends StatefulWidget {
  final Invoice invoice;
  const _RecordPaymentDialog({required this.invoice});

  @override
  State<_RecordPaymentDialog> createState() => _RecordPaymentDialogState();
}

class _RecordPaymentDialogState extends State<_RecordPaymentDialog> {
  late final TextEditingController _amount;
  final TextEditingController _note = TextEditingController();
  String _method = Payment.methodTransfer;
  String? _error;

  @override
  void initState() {
    super.initState();
    _amount =
        TextEditingController(text: widget.invoice.remaining.toString());
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final value = FormatUtils.parseInt(_amount.text);
    final remaining = widget.invoice.remaining;
    if (value <= 0) {
      setState(() => _error = 'Nhập số tiền lớn hơn 0');
      return;
    }
    if (value > remaining) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Số tiền lớn hơn còn thiếu'),
          content: Text('Còn thiếu ${FormatUtils.moneyVnd(remaining)} nhưng '
              'bạn nhập ${FormatUtils.moneyVnd(value)}. Vẫn ghi nhận?'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Nhập lại')),
            TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Vẫn ghi nhận')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    Navigator.pop(
      context,
      Payment(
        invoiceId: widget.invoice.id!,
        amount: value,
        method: _method,
        note: _note.text.trim().isEmpty ? null : _note.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final inv = widget.invoice;
    return AlertDialog(
      title: const Text('Ghi nhận thanh toán'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Còn thiếu: ${FormatUtils.moneyVnd(inv.remaining)}',
                style: const TextStyle(color: AppColors.textSecondary)),
            const SizedBox(height: 12),
            TextField(
              controller: _amount,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: 'Số tiền thu (đ)',
                errorText: _error,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                    value: Payment.methodTransfer, label: Text('Chuyển khoản')),
                ButtonSegment(
                    value: Payment.methodCash, label: Text('Tiền mặt')),
              ],
              selected: {_method},
              onSelectionChanged: (s) => setState(() => _method = s.first),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              decoration: const InputDecoration(
                labelText: 'Ghi chú (không bắt buộc)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Hủy')),
        ElevatedButton(onPressed: _submit, child: const Text('Ghi nhận')),
      ],
    );
  }
}
