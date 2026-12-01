import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/constants.dart';
import '../models/maintenance_log.dart';
import '../models/room.dart';
import '../providers/app_state.dart';
import '../utils/format_utils.dart';

/// "Bảo trì / sự cố" của phòng: thêm / sửa / xóa. Khi chuyển sang "Xong" có
/// chi phí thì hỏi tạo khoản chi Sửa chữa (lưu `expense_id` để đồng bộ về sau).
class RoomMaintenanceSection extends StatefulWidget {
  final Room room;
  const RoomMaintenanceSection({super.key, required this.room});

  @override
  State<RoomMaintenanceSection> createState() =>
      _RoomMaintenanceSectionState();
}

class _RoomMaintenanceSectionState extends State<RoomMaintenanceSection> {
  List<MaintenanceLog> _logs = [];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final list = await context
        .read<AppState>()
        .maintenanceRepo
        .listByRoom(widget.room.id!);
    if (mounted) {
      setState(() {
        _logs = list;
        _loaded = true;
      });
    }
  }

  Future<void> _edit([MaintenanceLog? log]) async {
    final result = await showDialog<MaintenanceLog>(
      context: context,
      builder: (_) => _MaintenanceDialog(roomId: widget.room.id!, log: log),
    );
    if (result == null || !mounted) return;
    final app = context.read<AppState>();
    final repo = app.maintenanceRepo;
    var saved = result;
    var financeChanged = false;
    if (result.id == null) {
      final id = await repo.insert(result);
      saved = result.copyWith(id: id);
    } else {
      await repo.update(result, widget.room);
      financeChanged = result.expenseId != null;
    }
    if (!mounted) return;

    // Xong + có chi phí + chưa có khoản chi -> hỏi tạo khoản chi Sửa chữa.
    if (saved.isDone && saved.cost > 0 && saved.expenseId == null) {
      final when = saved.resolvedAt ?? DateTime.now();
      final loc = app.locations
          .where((l) => l.id == widget.room.locationId)
          .map((l) => l.name)
          .firstOrNull;
      final create = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Tạo khoản chi Sửa chữa?'),
          content: Text(
              'Ghi ${FormatUtils.money(saved.cost)}đ vào Chi phí '
              'tháng ${FormatUtils.monthYear(when.month, when.year)}'
              '${loc == null ? '' : ' của $loc'}?\n\n'
              'Khoản chi sẽ được tính vào lợi nhuận trong Báo cáo.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Không')),
            ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Tạo khoản chi')),
          ],
        ),
      );
      if (create == true) {
        await repo.createExpenseFor(saved, widget.room);
        financeChanged = true;
      }
    }
    if (financeChanged) app.notifyDataChanged();
    if (mounted) await _load();
  }

  Future<void> _delete(MaintenanceLog l) async {
    final app = context.read<AppState>();
    final hasExpense = l.expenseId != null &&
        await app.expenseRepo.getById(l.expenseId!) != null;
    if (!mounted) return;
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa sự cố?'),
        content: Text(hasExpense
            ? 'Xóa "${l.title}". Sự cố này đã tạo khoản chi Sửa chữa '
                '${FormatUtils.money(l.cost)}đ. Có xóa luôn khoản chi không?'
            : 'Xóa "${l.title}" khỏi nhật ký bảo trì?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          if (hasExpense) ...[
            TextButton(
                onPressed: () => Navigator.pop(ctx, 'keep'),
                child: const Text('Xóa, giữ khoản chi')),
            TextButton(
                onPressed: () => Navigator.pop(ctx, 'both'),
                child: const Text('Xóa cả khoản chi')),
          ] else
            TextButton(
                onPressed: () => Navigator.pop(ctx, 'keep'),
                child: const Text('Xóa')),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    await app.maintenanceRepo.delete(l.id!, deleteExpense: choice == 'both');
    if (choice == 'both') app.notifyDataChanged();
    if (mounted) await _load();
  }

  Color _statusColor(String s) {
    switch (s) {
      case MaintenanceStatus.done:
        return AppColors.statusOccupied;
      case MaintenanceStatus.inProgress:
        return Colors.orange.shade800;
      default:
        return AppColors.statusVacant;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text('Bảo trì / sự cố',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ),
            TextButton.icon(
              onPressed: () => _edit(),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Thêm'),
            ),
          ],
        ),
        if (_loaded && _logs.isEmpty)
          const Text('Chưa có sự cố nào.',
              style: TextStyle(color: AppColors.textSecondary)),
        for (final l in _logs)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            isThreeLine: true,
            title: Text(l.title),
            subtitle: Text([
              if ((l.description ?? '').isNotEmpty) l.description!,
              'Báo: ${FormatUtils.date(l.reportedAt)}'
                  '${l.resolvedAt != null ? ' • Xong: ${FormatUtils.date(l.resolvedAt)}' : ''}',
              if (l.cost > 0)
                'Chi phí: ${FormatUtils.money(l.cost)}đ'
                    '${l.expenseId != null ? ' (đã ghi vào Chi phí)' : ''}',
            ].join('\n')),
            onTap: () => _edit(l),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(l.statusLabel,
                    style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: _statusColor(l.status))),
                IconButton(
                  tooltip: 'Xóa',
                  icon: const Icon(Icons.delete_outline, size: 20),
                  onPressed: () => _delete(l),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _MaintenanceDialog extends StatefulWidget {
  final int roomId;
  final MaintenanceLog? log;
  const _MaintenanceDialog({required this.roomId, this.log});

  @override
  State<_MaintenanceDialog> createState() => _MaintenanceDialogState();
}

class _MaintenanceDialogState extends State<_MaintenanceDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _desc;
  late final TextEditingController _cost;
  late String _status;
  late DateTime _reportedAt;
  DateTime? _resolvedAt;

  @override
  void initState() {
    super.initState();
    final l = widget.log;
    _title = TextEditingController(text: l?.title ?? '');
    _desc = TextEditingController(text: l?.description ?? '');
    _cost = TextEditingController(
        text: (l?.cost ?? 0) > 0 ? FormatUtils.money(l!.cost) : '');
    _status = l?.status ?? MaintenanceStatus.open;
    _reportedAt = l?.reportedAt ?? DateTime.now();
    _resolvedAt = l?.resolvedAt;
  }

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _cost.dispose();
    super.dispose();
  }

  Future<void> _pick(bool resolved) async {
    final initial = (resolved ? _resolvedAt : _reportedAt) ?? DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d == null || !mounted) return;
    setState(() => resolved ? _resolvedAt = d : _reportedAt = d);
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final desc = _desc.text.trim();
    final done = _status == MaintenanceStatus.done;
    final base = widget.log;
    final log = MaintenanceLog(
      id: base?.id,
      roomId: widget.roomId,
      title: _title.text.trim(),
      description: desc.isEmpty ? null : desc,
      status: _status,
      cost: FormatUtils.parseInt(_cost.text),
      reportedAt: _reportedAt,
      // Chỉ lưu ngày xong khi đã xong; mặc định là hôm nay.
      resolvedAt: done ? (_resolvedAt ?? DateTime.now()) : null,
      expenseId: base?.expenseId,
    );
    Navigator.pop(context, log);
  }

  @override
  Widget build(BuildContext context) {
    final done = _status == MaintenanceStatus.done;
    return AlertDialog(
      title: Text(widget.log == null ? 'Thêm sự cố' : 'Sửa sự cố'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _title,
                decoration: const InputDecoration(
                    labelText: 'Tiêu đề (vd: Hỏng vòi nước)'),
                textCapitalization: TextCapitalization.sentences,
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Nhập tiêu đề sự cố'
                    : null,
              ),
              TextFormField(
                controller: _desc,
                decoration: const InputDecoration(labelText: 'Mô tả'),
                maxLines: 2,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _status,
                decoration: const InputDecoration(labelText: 'Trạng thái'),
                items: [
                  for (final s in MaintenanceStatus.all)
                    DropdownMenuItem(
                        value: s, child: Text(MaintenanceStatus.label(s))),
                ],
                onChanged: (v) => setState(() {
                  _status = v ?? MaintenanceStatus.open;
                  if (_status == MaintenanceStatus.done) {
                    _resolvedAt ??= DateTime.now();
                  }
                }),
              ),
              TextFormField(
                controller: _cost,
                decoration: const InputDecoration(
                    labelText: 'Chi phí', suffixText: 'đ'),
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text('Ngày báo: ${FormatUtils.date(_reportedAt)}'),
                trailing: const Icon(Icons.calendar_today, size: 18),
                onTap: () => _pick(false),
              ),
              if (done)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(
                      'Ngày xong: ${FormatUtils.date(_resolvedAt ?? DateTime.now())}'),
                  trailing: const Icon(Icons.calendar_today, size: 18),
                  onTap: () => _pick(true),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Hủy')),
        ElevatedButton(onPressed: _save, child: const Text('Lưu')),
      ],
    );
  }
}
