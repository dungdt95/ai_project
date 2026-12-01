import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../config/constants.dart';
import '../../models/invoice.dart';
import '../../models/payment.dart';
import '../../models/room.dart';
import '../../models/tenant.dart';
import '../../providers/app_state.dart';
import '../../repositories/checkout_repository.dart';
import '../../utils/checkout_calc.dart';
import '../../utils/format_utils.dart';
import '../../widgets/checkout_receipt.dart';
import '../../widgets/room_assets_section.dart';

/// Quyết toán trả phòng: tính HĐ cuối + nợ cũ + khấu trừ, so với tiền cọc,
/// ghi sổ trong 1 transaction rồi xuất ảnh phiếu quyết toán.
class CheckoutScreen extends StatefulWidget {
  final Room room;
  final Tenant tenant;
  const CheckoutScreen({super.key, required this.room, required this.tenant});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final _shareKey = GlobalKey();
  final _elecOld = TextEditingController();
  final _elecNew = TextEditingController();
  final _waterOld = TextEditingController();
  final _waterNew = TextEditingController();
  final _days = TextEditingController();
  final _rent = TextEditingController();

  late DateTime _moveOut;
  bool _loading = true;
  bool _busy = false;
  bool _sharing = false;
  bool _fullMonthServices = false;
  bool _daysEdited = false;
  bool _rentEdited = false;
  bool _collectNow = false;
  String _collectMethod = Payment.methodCash;

  List<Invoice> _roomInvoices = [];
  Invoice? _existing; // HĐ có sẵn của tháng trả phòng
  int _elecPrice = AppConstants.defaultElecPrice;
  int _waterPrice = AppConstants.defaultWaterPrice;
  String _buildingName = '';
  String? _address;
  final List<DeductionItem> _deductions = [];

  CheckoutReceiptData? _doneReceipt; // != null: đã quyết toán xong

  Room get _room => widget.room;
  Tenant get _tenant => widget.tenant;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _moveOut = DateTime(now.year, now.month, now.day);
    WidgetsBinding.instance.addPostFrameCallback((_) => _init());
  }

  @override
  void dispose() {
    for (final c in [_elecOld, _elecNew, _waterOld, _waterNew, _days, _rent]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _init() async {
    final app = context.read<AppState>();
    final loc =
        app.locations.where((l) => l.id == _room.locationId).firstOrNull;
    final invoices = await app.invoiceRepo.getByRoom(_room.id!);
    if (!mounted) return;
    setState(() {
      _roomInvoices = invoices;
      _elecPrice = loc?.elecPrice ?? _elecPrice;
      _waterPrice = loc?.waterPrice ?? _waterPrice;
      _buildingName = loc?.name ?? 'Nhà trọ';
      _address = loc?.address;
      _loading = false;
    });
    await _onDateChanged(resetDays: true);
  }

  /// Ngày trả đổi (hoặc mở màn hình): nạp lại HĐ của tháng đó, chỉ số cũ,
  /// gợi ý số ngày và tiền phòng.
  Future<void> _onDateChanged({bool resetDays = false}) async {
    final app = context.read<AppState>();
    final existing = await app.invoiceRepo
        .getByRoomAndMonth(_room.id!, _moveOut.month, _moveOut.year);
    Invoice? prev;
    if (existing == null) {
      prev = await app.invoiceRepo
          .getPreviousInvoice(_room.id!, _moveOut.month, _moveOut.year);
    }
    if (!mounted) return;
    setState(() {
      _existing = existing;
      if (existing != null) {
        _elecOld.text = '${existing.elecOld}';
        _elecNew.text = '${existing.elecNew}';
        _waterOld.text = '${existing.waterOld}';
        _waterNew.text = '${existing.waterNew}';
        _elecPrice = existing.elecUnitPrice;
        _waterPrice = existing.waterUnitPrice;
      } else {
        final eo = prev?.elecNew ?? 0;
        final wo = prev?.waterNew ?? 0;
        _elecOld.text = '$eo';
        _waterOld.text = '$wo';
        if (_elecNew.text.isEmpty || resetDays) _elecNew.text = '$eo';
        if (_waterNew.text.isEmpty || resetDays) _waterNew.text = '$wo';
      }
      if (!_daysEdited || resetDays) {
        _days.text = '${suggestStayDays(_moveOut, _tenant.contractStart)}';
        _daysEdited = false;
      }
      _recomputeRent();
    });
  }

  void _recomputeRent() {
    if (_rentEdited) return;
    _rent.text = '${prorateByDays(_room.baseRent, _daysValue, _dim)}';
  }

  int get _dim => daysInMonthOf(_moveOut);
  int get _daysValue => FormatUtils.parseInt(_days.text);
  int _svc(int fee) =>
      _fullMonthServices ? fee : prorateByDays(fee, _daysValue, _dim);

  FinalInvoiceInput get _input => FinalInvoiceInput(
        roomId: _room.id!,
        tenantId: _tenant.id!,
        moveOut: _moveOut,
        rentFee: FormatUtils.parseInt(_rent.text),
        internetFee: _svc(_room.internetFee),
        elevatorFee: _svc(_room.elevatorFee),
        washingFee: _svc(_room.washingFee),
        elecOld: FormatUtils.parseInt(_elecOld.text),
        elecNew: FormatUtils.parseInt(_elecNew.text),
        elecUnitPrice: _elecPrice,
        waterOld: FormatUtils.parseInt(_waterOld.text),
        waterNew: FormatUtils.parseInt(_waterNew.text),
        waterUnitPrice: _waterPrice,
        deductions: List.unmodifiable(_deductions),
        existing: _existing,
      );

  List<Invoice> get _oldDebts => oldDebtInvoices(_roomInvoices,
      tenantId: _tenant.id!,
      finalMonth: _moveOut.month,
      finalYear: _moveOut.year);

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _moveOut,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      locale: const Locale('vi', 'VN'),
    );
    if (picked == null || !mounted) return;
    setState(() => _moveOut = DateTime(picked.year, picked.month, picked.day));
    await _onDateChanged();
  }

  Future<void> _addDeduction() async {
    final reason = TextEditingController();
    final amount = TextEditingController();
    final item = await showDialog<DeductionItem>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Khấu trừ hư hỏng / vệ sinh'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: reason,
              decoration: const InputDecoration(
                  labelText: 'Lý do', hintText: 'Vd: Vỡ cửa kính'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: amount,
              decoration:
                  const InputDecoration(labelText: 'Số tiền (VNĐ)', suffixText: 'đ'),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          TextButton(
            onPressed: () {
              final a = FormatUtils.parseInt(amount.text);
              if (a <= 0) return;
              Navigator.pop(ctx, DeductionItem(reason.text.trim(), a));
            },
            child: const Text('Thêm'),
          ),
        ],
      ),
    );
    reason.dispose();
    amount.dispose();
    if (item != null && mounted) setState(() => _deductions.add(item));
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  String? _validate() {
    final i = _input;
    if (i.elecNew < i.elecOld) return 'Chỉ số điện cuối phải lớn hơn hoặc bằng chỉ số cũ.';
    if (i.waterNew < i.waterOld) return 'Chỉ số nước cuối phải lớn hơn hoặc bằng chỉ số cũ.';
    if (_daysValue < 1 || _daysValue > _dim) {
      return 'Số ngày ở phải từ 1 đến $_dim.';
    }
    if (i.rentFee < 0) return 'Tiền phòng không hợp lệ.';
    return null;
  }

  Future<void> _confirm() async {
    final err = _validate();
    if (err != null) {
      _snack(err);
      return;
    }
    final inv = buildFinalInvoice(_input);
    final olds = _oldDebts;
    final st =
        calcSettlement(finalInvoice: inv, oldDebt: sumRemaining(olds), deposit: _tenant.deposit);
    final result = st.refund > 0
        ? 'Hoàn lại khách ${FormatUtils.money(st.refund)}đ'
        : st.extraToPay > 0
            ? 'Khách cần đóng thêm ${FormatUtils.money(st.extraToPay)}đ'
            : 'Tiền cọc vừa đủ';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xác nhận quyết toán'),
        content: Text('Quyết toán và cho khách ${_tenant.fullName} trả phòng '
            '${_room.roomNumber} ngày ${FormatUtils.date(_moveOut)}?\n\n'
            '${_existing != null ? 'Hóa đơn tháng ${_moveOut.month}/${_moveOut.year} đã có và sẽ được cập nhật theo quyết toán.\n' : 'Sẽ tạo hóa đơn tháng ${_moveOut.month}/${_moveOut.year}.\n'}'
            'Kết quả: $result.\n\n'
            'Phòng sẽ chuyển sang Trống. Không hoàn tác được.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Xác nhận')),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _busy = true);
    final app = context.read<AppState>();
    try {
      final collect = (st.extraToPay > 0 && _collectNow) ? _collectMethod : null;
      final outcome = await app.checkoutRepo.settle(
        tenantId: _tenant.id!,
        moveOutDate: _moveOut,
        finalInvoice: inv,
        collectMethod: collect,
      );
      await app.reloadRooms();
      if (!mounted) return;
      final extraDue = st.extraToPay;
      setState(() {
        _doneReceipt = CheckoutReceiptData(
          buildingName: _buildingName,
          address: _address,
          roomNumber: _room.roomNumber,
          tenantName: _tenant.fullName,
          moveIn: _tenant.contractStart,
          moveOut: _moveOut,
          lines: buildReceiptLines(inv, _deductions, sumRemaining(olds)),
          totalOwed: st.totalOwed,
          deposit: st.deposit,
          depositUsed: outcome.depositUsed,
          refund: outcome.refund,
          extraToPay: extraDue,
          collectedNow: outcome.collectedNow,
          collectMethodLabel: collect == null
              ? null
              : Payment(invoiceId: 0, amount: 0, method: collect).methodLabel,
        );
      });
    } on CheckoutException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('Không ghi được quyết toán. Dữ liệu chưa bị thay đổi, hãy thử lại.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shareReceipt() async {
    setState(() => _sharing = true);
    try {
      await WidgetsBinding.instance.endOfFrame;
      final boundary = _shareKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) return;
      final dir = await getTemporaryDirectory();
      final d = _moveOut;
      final name =
          'quyettoan_${_room.roomNumber}_${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}.png';
      final file = File(p.join(dir.path, name));
      await file.writeAsBytes(data.buffer.asUint8List(), flush: true);
      if (!mounted) return;
      await Share.shareXFiles(
        [XFile(file.path, mimeType: 'image/png')],
        text: 'Phiếu quyết toán trả phòng ${_room.roomNumber}',
      );
    } catch (_) {
      _snack('Không xuất được ảnh phiếu. Hãy thử lại.');
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  // ───────────────────────── UI ─────────────────────────

  Widget _numField(String label, TextEditingController c,
      {String? suffix, VoidCallback? onEdited, bool enabled = true}) {
    return TextField(
      controller: c,
      enabled: enabled,
      decoration: InputDecoration(labelText: label, suffixText: suffix),
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      onChanged: (_) => setState(() => onEdited?.call()),
    );
  }

  Widget _row(String k, String v, {bool bold = false, Color? color}) {
    final style = TextStyle(
        fontWeight: bold ? FontWeight.bold : FontWeight.normal, color: color);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(k, style: style)),
          Text(v, style: style),
        ],
      ),
    );
  }

  Widget _card(String title, List<Widget> children) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 8),
              ...children,
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (_doneReceipt != null) return _buildDone(_doneReceipt!);
    return Scaffold(
      appBar: AppBar(title: Text('Quyết toán phòng ${_room.roomNumber}')),
      body: _loading ? const Center(child: CircularProgressIndicator()) : _buildForm(),
    );
  }

  Widget _buildDone(CheckoutReceiptData d) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Đã quyết toán'),
        leading: IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.of(context).pop(true)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.green.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Text(
                'Đã ghi quyết toán, khách đã chuyển vào Lịch sử và phòng đã Trống. '
                'Hãy xuất ảnh phiếu để gửi/lưu cho khách.',
                style: TextStyle(fontSize: 13)),
          ),
          const SizedBox(height: 12),
          RepaintBoundary(key: _shareKey, child: CheckoutReceipt(data: d)),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: _sharing ? null : _shareReceipt,
            icon: _sharing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.share),
            label: const Text('Chia sẻ ảnh phiếu'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Xong')),
        ],
      ),
    );
  }

  Widget _buildForm() {
    final inv = buildFinalInvoice(_input);
    final olds = _oldDebts;
    final oldDebt = sumRemaining(olds);
    final st = calcSettlement(
        finalInvoice: inv, oldDebt: oldDebt, deposit: _tenant.deposit);
    final dedTotal = sumDeductions(_deductions);
    final svcFull =
        _room.internetFee + _room.elevatorFee + _room.washingFee;
    final svcNow = inv.internetFee + inv.elevatorFee + inv.washingFee;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        _card('Khách thuê', [
          _row('Khách', _tenant.fullName, bold: true),
          _row('Tiền cọc', '${FormatUtils.money(_tenant.deposit)}đ'),
          if (_tenant.contractStart != null)
            _row('Ngày vào ở', FormatUtils.date(_tenant.contractStart)),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Ngày trả phòng: ${FormatUtils.date(_moveOut)}'),
            trailing: const Icon(Icons.calendar_today),
            onTap: _pickDate,
          ),
        ]),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RoomAssetsSection(
                    key: ValueKey('assets_${_room.id}'),
                    roomId: _room.id!,
                    readOnly: true),
                const SizedBox(height: 4),
                const Text(
                    'Đối chiếu tài sản với lúc bàn giao; nếu hỏng/mất hãy '
                    'thêm khoản khấu trừ bên dưới.',
                    style: TextStyle(
                        fontSize: 11, color: AppColors.textSecondary)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (_existing != null)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.amber.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.amber.shade700),
            ),
            child: Text(
                'Tháng ${_moveOut.month}/${_moveOut.year} đã có hóa đơn '
                '(đã thu ${FormatUtils.money(_existing!.paidAmount)}đ). '
                'Bấm xác nhận sẽ CẬP NHẬT hóa đơn đó theo quyết toán này.',
                style: const TextStyle(fontSize: 13)),
          ),
        _card('Chỉ số điện / nước cuối', [
          Row(children: [
            Expanded(
                child: _numField('Điện cũ', _elecOld,
                    suffix: 'kWh', enabled: _existing == null)),
            const SizedBox(width: 12),
            Expanded(child: _numField('Điện cuối', _elecNew, suffix: 'kWh')),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
                child: _numField('Nước cũ', _waterOld,
                    suffix: 'm³', enabled: _existing == null)),
            const SizedBox(width: 12),
            Expanded(child: _numField('Nước cuối', _waterNew, suffix: 'm³')),
          ]),
          const SizedBox(height: 4),
          Text(
              'Điện ${inv.elecUsed} kWh = ${FormatUtils.money(inv.elecFee)}đ • '
              'Nước ${inv.waterUsed} m³ = ${FormatUtils.money(inv.waterFee)}đ',
              style: const TextStyle(
                  fontSize: 12, color: AppColors.textSecondary)),
        ]),
        const SizedBox(height: 12),
        _card('Tiền phòng & dịch vụ tháng cuối', [
          Row(children: [
            Expanded(
                child: _numField('Số ngày ở trong tháng', _days,
                    suffix: '/ $_dim ngày', onEdited: () {
              _daysEdited = true;
              _recomputeRent();
            })),
            const SizedBox(width: 12),
            Expanded(
                child: _numField('Tiền phòng lẻ ngày', _rent,
                    suffix: 'đ', onEdited: () => _rentEdited = true)),
          ]),
          Text(
              'Gợi ý: ${FormatUtils.money(_room.baseRent)}đ × $_daysValue / $_dim ngày, làm tròn nghìn. Bạn có thể sửa tay.',
              style: const TextStyle(
                  fontSize: 12, color: AppColors.textSecondary)),
          if (_rentEdited || _daysEdited)
            TextButton(
              onPressed: () => setState(() {
                _rentEdited = false;
                _daysEdited = false;
                _days.text =
                    '${suggestStayDays(_moveOut, _tenant.contractStart)}';
                _recomputeRent();
              }),
              child: const Text('Dùng lại gợi ý'),
            ),
          if (svcFull > 0) ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Tính đủ tháng phí dịch vụ'),
              subtitle: Text(_fullMonthServices
                  ? 'Internet, thang máy, máy giặt: đủ ${FormatUtils.money(svcFull)}đ'
                  : 'Internet, thang máy, máy giặt tính theo ngày: ${FormatUtils.money(svcNow)}đ'),
              value: _fullMonthServices,
              onChanged: (v) => setState(() => _fullMonthServices = v),
            ),
          ],
        ]),
        const SizedBox(height: 12),
        _card('Khấu trừ hư hỏng / vệ sinh', [
          if (_deductions.isEmpty)
            const Text('Không có khoản khấu trừ.',
                style: TextStyle(color: AppColors.textSecondary)),
          for (var i = 0; i < _deductions.length; i++)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(_deductions[i].reason.isEmpty
                  ? 'Khấu trừ'
                  : _deductions[i].reason),
              subtitle: Text('${FormatUtils.money(_deductions[i].amount)}đ'),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline),
                onPressed: () => setState(() => _deductions.removeAt(i)),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _addDeduction,
              icon: const Icon(Icons.add),
              label: const Text('Thêm khoản khấu trừ'),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        _card('Nợ cũ', [
          if (olds.isEmpty)
            const Text('Không còn nợ các tháng trước.',
                style: TextStyle(color: AppColors.textSecondary)),
          for (final o in olds)
            _row('Tháng ${o.month}/${o.year} (${paymentStatusLabel(o)})',
                '${FormatUtils.money(o.remaining)}đ'),
        ]),
        const SizedBox(height: 12),
        _card('Kết quả quyết toán', [
          _row('Hóa đơn cuối tháng (chưa gồm khấu trừ)',
              '${FormatUtils.money(inv.total - dedTotal)}đ'),
          if (dedTotal > 0)
            _row('Khấu trừ hư hỏng/vệ sinh', '${FormatUtils.money(dedTotal)}đ'),
          if (inv.prevDebt > 0)
            _row('Nợ đã kết chuyển vào HĐ này', '${FormatUtils.money(inv.prevDebt)}đ'),
          if (inv.paidAmount > 0)
            _row('Đã thu trước trên HĐ này', '−${FormatUtils.money(inv.paidAmount)}đ'),
          if (oldDebt > 0)
            _row('Nợ các tháng trước', '${FormatUtils.money(oldDebt)}đ'),
          const Divider(),
          _row('Tổng khách phải trả', '${FormatUtils.money(st.totalOwed)}đ',
              bold: true),
          _row('Tiền cọc', '${FormatUtils.money(st.deposit)}đ'),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: (st.extraToPay > 0 ? Colors.orange : Colors.green)
                  .withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              st.refund > 0
                  ? 'Hoàn lại khách ${FormatUtils.money(st.refund)}đ'
                  : st.extraToPay > 0
                      ? 'Khách cần đóng thêm ${FormatUtils.money(st.extraToPay)}đ'
                      : 'Tiền cọc vừa đủ, không phải thanh toán thêm',
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: st.extraToPay > 0
                      ? Colors.orange.shade900
                      : Colors.green.shade800),
            ),
          ),
          const SizedBox(height: 4),
          const Text(
              'Tiền cọc là khoản giữ hộ, không tính là doanh thu. Phần trừ vào '
              'nợ được ghi là một lần thu "Trừ tiền cọc" vào hóa đơn.',
              style:
                  TextStyle(fontSize: 11, color: AppColors.textSecondary)),
          if (st.extraToPay > 0) ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Khách đã đóng khoản này ngay'),
              subtitle: const Text('Ghi một lần thu bằng đúng số còn thiếu.'),
              value: _collectNow,
              onChanged: (v) => setState(() => _collectNow = v),
            ),
            if (_collectNow)
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                      value: Payment.methodCash, label: Text('Tiền mặt')),
                  ButtonSegment(
                      value: Payment.methodTransfer,
                      label: Text('Chuyển khoản')),
                ],
                selected: {_collectMethod},
                onSelectionChanged: (s) =>
                    setState(() => _collectMethod = s.first),
              ),
          ],
        ]),
        const SizedBox(height: 16),
        ElevatedButton.icon(
          onPressed: _busy ? null : _confirm,
          icon: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.check_circle_outline),
          label: const Text('Xác nhận quyết toán & trả phòng'),
        ),
      ],
    );
  }
}

/// Nhãn trạng thái ngắn cho dòng nợ cũ.
String paymentStatusLabel(Invoice i) {
  switch (i.paymentStatus) {
    case PaymentStatus.partial:
      return 'thu 1 phần';
    case PaymentStatus.unpaid:
      return 'chưa thu';
    case PaymentStatus.paid:
      return 'đã thu';
    case PaymentStatus.carried:
      return 'đã kết chuyển';
  }
}
