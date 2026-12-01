import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/constants.dart';
import '../../models/invoice.dart';
import '../../models/room.dart';
import '../../providers/app_state.dart';
import '../../services/ai/ai_feature_flags.dart';
import '../../utils/format_utils.dart';
import '../../widgets/ai_feature_widgets.dart';
import '../../widgets/location_selector.dart';
import '../locations/location_form_screen.dart';
import '../meter/meter_reading_screen.dart';
import 'bank_reconcile_flow.dart';
import 'invoice_create_screen.dart';
import 'invoice_detail_screen.dart';
import 'payment_actions.dart';

class InvoicesScreen extends StatefulWidget {
  const InvoicesScreen({super.key});

  @override
  State<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends State<InvoicesScreen> {
  late int _month;
  late int _year;
  List<Invoice> _invoices = [];
  String? _loadedKey;
  String _filter = 'all'; // all / unpaid / partial / paid / missing
  bool _showReconcile = false; // công tắc "Đối khớp chuyển khoản" + AI sẵn sàng

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = now.month;
    _year = now.year;
  }

  Future<void> _load() async {
    final app = context.read<AppState>();
    _loadedKey = _keyOf(app);
    final flagsFuture = loadAiFlags(context);
    final list = await app.invoicesOfMonth(_month, _year);
    final flags = await flagsFuture;
    if (!mounted) return;
    setState(() {
      _invoices = list;
      _showReconcile = flags.isVisible(AiFeature.bankReconcile);
    });
  }

  Future<void> _changeMonth() async {
    final picked = await showDialog<DateTime>(
      context: context,
      builder: (_) => _MonthYearPicker(initial: DateTime(_year, _month)),
    );
    if (picked != null) {
      setState(() {
        _month = picked.month;
        _year = picked.year;
      });
      await _load();
    }
  }

  Future<void> _quickToggle(Invoice inv) async {
    final app = context.read<AppState>();
    await togglePaidQuick(context, app, inv);
  }

  String _keyOf(AppState app) => '${app.currentLocationId}_${app.dataVersion}';

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (_loadedKey != _keyOf(app)) {
      // Gán key trước khi tải để không lặp vô hạn; tải sau frame hiện tại.
      _loadedKey = _keyOf(app);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load();
      });
    }
    final shownInvoices = _invoices.where((i) {
      final st = i.paymentStatus;
      if (_filter == 'unpaid') {
        return st == PaymentStatus.unpaid || st == PaymentStatus.partial;
      }
      if (_filter == 'partial') return st == PaymentStatus.partial;
      if (_filter == 'paid') return st == PaymentStatus.paid;
      if (_filter == 'missing') return false;
      return true;
    }).toList();
    final showMissing = _filter == 'all' || _filter == 'missing';
    final total = _invoices.fold<int>(0, (s, i) => s + i.total);
    final roomMap = {for (final r in app.rooms) r.id!: r};
    final roomsWithoutInvoice = app.rooms
        .where((r) => !_invoices.any((i) => i.roomId == r.id))
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: GestureDetector(
          onTap: _changeMonth,
          child: Row(
            children: [
              Text('Hóa đơn ${FormatUtils.monthYear(_month, _year)}'),
              const Icon(Icons.arrow_drop_down),
            ],
          ),
        ),
        actions: [
          LocationSelector(
            locations: app.locations,
            currentLocationId: app.currentLocationId,
            onChanged: (id) async {
              await context.read<AppState>().switchLocation(id);
              await _load();
            },
            onAddNew: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const LocationFormScreen(),
            )),
          ),
          if (_showReconcile)
            IconButton(
              tooltip: 'Đối khớp CK (AI)',
              icon: const Icon(Icons.account_balance_outlined),
              onPressed: () => startBankReconcile(context,
                  month: _month, year: _year),
            ),
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await Navigator.of(context).push(MaterialPageRoute(
            builder: (_) =>
                MeterReadingScreen(month: _month, year: _year),
          ));
          await _load();
        },
        icon: const Icon(Icons.electric_meter),
        label: const Text('Ghi số điện/nước'),
      ),
      body: Column(
        children: [
          Container(
            color: AppColors.primary.withOpacity(0.06),
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Tổng thu tháng',
                          style: TextStyle(color: AppColors.textSecondary)),
                      Text('${FormatUtils.money(total)}đ',
                          style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primary)),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('${_invoices.length}/${app.rooms.length} HĐ',
                        style: const TextStyle(fontSize: 13)),
                    Text(
                        'Còn ${roomsWithoutInvoice.length} phòng chưa nhập',
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.textSecondary)),
                  ],
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                for (final c in const [
                  ('all', 'Tất cả'),
                  ('unpaid', 'Chưa thu'),
                  ('partial', 'Thu 1 phần'),
                  ('paid', 'Đã thu'),
                  ('missing', 'Chưa tạo'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(c.$2),
                      selected: _filter == c.$1,
                      onSelected: (_) => setState(() => _filter = c.$1),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: shownInvoices.isEmpty &&
                    (!showMissing || roomsWithoutInvoice.isEmpty)
                ? const Center(child: Text('Không có dữ liệu'))
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      children: [
                        if (shownInvoices.isNotEmpty) ...[
                          const _SectionHeader('Đã có hóa đơn'),
                          ...shownInvoices.map((inv) {
                            final room = roomMap[inv.roomId];
                            return _invoiceTile(inv, room);
                          }),
                        ],
                        if (showMissing && roomsWithoutInvoice.isNotEmpty) ...[
                          const _SectionHeader('Chưa nhập hóa đơn'),
                          ...roomsWithoutInvoice.map((r) => ListTile(
                                leading: CircleAvatar(
                                  backgroundColor:
                                      Colors.orange.withOpacity(0.15),
                                  child: Text(r.roomNumber,
                                      style: const TextStyle(fontSize: 12)),
                                ),
                                title:
                                    Text('Phòng ${r.roomNumber}'),
                                subtitle: Text(app
                                        .currentTenantByRoom[r.id]
                                        ?.fullName ??
                                    'Trống'),
                                trailing: const Icon(Icons.add_circle_outline),
                                onTap: () async {
                                  await Navigator.of(context).push(
                                      MaterialPageRoute(
                                          builder: (_) => InvoiceCreateScreen(
                                                month: _month,
                                                year: _year,
                                                roomId: r.id,
                                              )));
                                  await _load();
                                },
                              )),
                        ],
                        const SizedBox(height: 80),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _invoiceTile(Invoice inv, Room? room) {
    final st = inv.paymentStatus;
    final style = paymentStatusStyle(st);
    final isPaid = st == PaymentStatus.paid;
    return ListTile(
      leading: IconButton(
        tooltip: isPaid ? 'Bỏ đánh dấu đã thu' : 'Đánh dấu đã thu',
        onPressed: () => _quickToggle(inv),
        icon: Icon(
          isPaid
              ? Icons.check_circle
              : (st == PaymentStatus.partial
                  ? Icons.timelapse
                  : (st == PaymentStatus.carried
                      ? Icons.redo
                      : Icons.radio_button_unchecked)),
          color: style.color,
          size: 30,
        ),
      ),
      title: Text('Phòng ${room?.roomNumber ?? '?'}'),
      subtitle: Text(
          'Điện ${inv.elecUsed}kWh • Nước ${inv.waterUsed}m³'
          '${inv.prevDebt > 0 ? ' • Nợ cũ ${FormatUtils.money(inv.prevDebt)}đ' : ''}'),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text('${FormatUtils.money(inv.amountDue)}đ',
              style: const TextStyle(fontWeight: FontWeight.bold)),
          Text(
              st == PaymentStatus.partial
                  ? 'Thu 1 phần • còn ${FormatUtils.money(inv.remaining)}đ'
                  : style.label,
              style: TextStyle(fontSize: 11, color: style.color)),
        ],
      ),
      onTap: () async {
        await Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => InvoiceDetailScreen(invoiceId: inv.id!),
        ));
        await _load();
      },
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader(this.title);
  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: Colors.grey.shade100,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Text(title,
          style: const TextStyle(
              fontWeight: FontWeight.bold,
              color: AppColors.textSecondary,
              fontSize: 12)),
    );
  }
}

class _MonthYearPicker extends StatefulWidget {
  final DateTime initial;
  const _MonthYearPicker({required this.initial});
  @override
  State<_MonthYearPicker> createState() => _MonthYearPickerState();
}

class _MonthYearPickerState extends State<_MonthYearPicker> {
  late int _month;
  late int _year;

  @override
  void initState() {
    super.initState();
    _month = widget.initial.month;
    _year = widget.initial.year;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Chọn tháng'),
      content: SizedBox(
        width: 280,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => setState(() => _year--),
                ),
                Text('Năm $_year',
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold)),
                IconButton(
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => setState(() => _year++),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: List.generate(12, (i) {
                final m = i + 1;
                final selected = m == _month;
                return ChoiceChip(
                  label: Text('Th $m'),
                  selected: selected,
                  onSelected: (_) => setState(() => _month = m),
                );
              }),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Hủy')),
        ElevatedButton(
          onPressed: () =>
              Navigator.pop(context, DateTime(_year, _month)),
          child: const Text('Chọn'),
        ),
      ],
    );
  }
}
