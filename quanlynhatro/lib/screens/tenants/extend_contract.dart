import 'package:flutter/material.dart';

import '../../models/tenant.dart';
import '../../providers/app_state.dart';
import '../../utils/date_math.dart';
import '../../utils/format_utils.dart';

/// Gia hạn hợp đồng nhanh: +6 tháng / +12 tháng / chọn ngày.
/// +6/+12 tính từ max(ngày hết hạn hiện tại, hôm nay).
/// Trả true nếu đã gia hạn (đã lưu DB và gọi reloadRooms).
Future<bool> showExtendContractDialog(
    BuildContext context, AppState app, Tenant tenant) async {
  final today = DateTime.now();
  final end6 = extendedContractEnd(tenant.contractEnd, 6, today);
  final end12 = extendedContractEnd(tenant.contractEnd, 12, today);

  final choice = await showDialog<String>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: Text('Gia hạn HĐ - ${tenant.fullName}'),
      children: [
        if (tenant.contractEnd != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(
                'Hết hạn hiện tại: ${FormatUtils.date(tenant.contractEnd)}',
                style: const TextStyle(fontSize: 13)),
          ),
        SimpleDialogOption(
          onPressed: () => Navigator.pop(ctx, '6'),
          child: Text('Gia hạn thêm 6 tháng (đến ${FormatUtils.date(end6)})'),
        ),
        SimpleDialogOption(
          onPressed: () => Navigator.pop(ctx, '12'),
          child:
              Text('Gia hạn thêm 12 tháng (đến ${FormatUtils.date(end12)})'),
        ),
        SimpleDialogOption(
          onPressed: () => Navigator.pop(ctx, 'pick'),
          child: const Text('Chọn ngày hết hạn mới...'),
        ),
      ],
    ),
  );
  if (choice == null || !context.mounted) return false;

  DateTime? newEnd;
  if (choice == '6') {
    newEnd = end6;
  } else if (choice == '12') {
    newEnd = end12;
  } else {
    final base = tenant.contractEnd ?? today;
    newEnd = await showDatePicker(
      context: context,
      initialDate: base.isBefore(today) ? today : base,
      firstDate: DateTime(today.year - 1),
      lastDate: DateTime(today.year + 20),
      helpText: 'Ngày hết hạn mới',
    );
  }
  if (newEnd == null) return false;

  await app.tenantRepo.update(tenant.copyWith(contractEnd: newEnd));
  await app.reloadRooms();
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
            'Đã gia hạn HĐ đến ${FormatUtils.date(newEnd)}')));
  }
  return true;
}
