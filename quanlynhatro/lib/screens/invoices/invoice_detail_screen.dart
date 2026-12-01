import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/constants.dart';
import '../../models/invoice.dart';
import '../../models/location.dart';
import '../../models/payment.dart';
import '../../models/room.dart';
import '../../models/tenant.dart';
import '../../providers/app_state.dart';
import '../../utils/format_utils.dart';
import '../../utils/invoice_text_formatter.dart';
import '../../services/ai/ai_feature_flags.dart';
import '../../services/ai/message_composer_service.dart';
import '../../utils/vietqr_utils.dart';
import '../../widgets/ai_feature_widgets.dart';
import '../ai/message_composer_screen.dart';
import 'invoice_create_screen.dart';
import 'payment_actions.dart';

class InvoiceDetailScreen extends StatefulWidget {
  final int invoiceId;
  const InvoiceDetailScreen({super.key, required this.invoiceId});

  @override
  State<InvoiceDetailScreen> createState() => _InvoiceDetailScreenState();
}

class _InvoiceDetailScreenState extends State<InvoiceDetailScreen> {
  Invoice? _invoice;
  Room? _room;
  Tenant? _tenant;
  Location? _location;
  List<Payment> _payments = [];
  Map<String, String> _settings = {};
  final GlobalKey _shareKey = GlobalKey();
  bool _sharing = false;
  bool _useStatic = false;
  bool _showCompose = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final app = context.read<AppState>();
    final flagsFuture = loadAiFlags(context);
    final inv = await app.invoiceRepo.getById(widget.invoiceId);
    if (inv == null) {
      // Hóa đơn không còn tồn tại (đã xóa) -> quay lại
      if (mounted) Navigator.pop(context, true);
      return;
    }
    final room = await app.roomRepo.getById(inv.roomId);
    final tenant = inv.tenantId != null
        ? await app.tenantRepo.getById(inv.tenantId!)
        : await app.tenantRepo.getCurrentByRoom(inv.roomId);
    final location = room != null
        ? await app.locationRepo.getById(room.locationId)
        : null;
    final settings = await app.settingsRepo.getAll();
    final payments = await app.paymentRepo.listByInvoice(inv.id!);
    final flags = await flagsFuture;
    if (mounted) {
      setState(() {
        _showCompose = flags.isVisible(AiFeature.messageComposer);
        _payments = payments;
        _invoice = inv;
        _room = room;
        _tenant = tenant;
        _location = location;
        _settings = settings;
      });
    }
  }

  Future<void> _togglePaid() async {
    final app = context.read<AppState>();
    await togglePaidQuick(context, app, _invoice!);
    if (mounted) await _load();
  }

  Future<void> _recordPayment() async {
    final app = context.read<AppState>();
    final payment = await showRecordPaymentDialog(context, _invoice!);
    if (payment == null || !mounted) return;
    await app.paymentRepo.add(payment);
    app.notifyDataChanged();
    if (mounted) await _load();
  }

  Future<void> _deletePayment(Payment p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa lần thanh toán'),
        content: Text('Xóa lần thu ${FormatUtils.moneyVnd(p.amount)} '
            'ngày ${FormatUtils.date(p.paidAt)}?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Xóa', style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final app = context.read<AppState>();
    await app.paymentRepo.deleteById(p.id!);
    app.notifyDataChanged();
    if (mounted) await _load();
  }

  Future<void> _delete() async {
    final inv = _invoice!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Xóa hóa đơn'),
        content: Text(inv.debtCarriedTo != null
            ? 'Xóa hóa đơn này? Hóa đơn này đã kết chuyển nợ sang tháng sau; '
                'khoản nợ cũ vẫn nằm ở hóa đơn tháng sau.'
            : (_payments.isNotEmpty
                ? 'Xóa hóa đơn này cùng ${_payments.length} lần thanh toán đã ghi?'
                : 'Xóa hóa đơn này?')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Hủy')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Xóa', style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final app = context.read<AppState>();
    await app.invoiceRepo.delete(widget.invoiceId);
    app.notifyDataChanged();
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> _shareAsImage() async {
    if (_invoice == null || _room == null) return;
    setState(() => _sharing = true);
    try {
      await WidgetsBinding.instance.endOfFrame;
      final boundary = _shareKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;
      final bytes = byteData.buffer.asUint8List();
      final dir = await getTemporaryDirectory();
      final fileName =
          'hoadon_${_room!.roomNumber}_${_invoice!.month}_${_invoice!.year}.png';
      final file = File(p.join(dir.path, fileName));
      await file.writeAsBytes(bytes, flush: true);
      if (!mounted) return;
      await Share.shareXFiles(
        [XFile(file.path, mimeType: 'image/png')],
        text:
            'Hóa đơn phòng ${_room!.roomNumber} - ${FormatUtils.monthName(_invoice!.month, _invoice!.year)}',
      );
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_invoice == null || _room == null) {
      return const Scaffold(
          body: Center(child: CircularProgressIndicator()));
    }
    final inv = _invoice!;
    final room = _room!;
    final building = _location?.name ??
        _settings[AppConstants.keyBuildingName] ??
        AppConstants.defaultBuildingName;
    final ownerName = _location?.ownerName ??
        _settings[AppConstants.keyOwnerName] ??
        AppConstants.defaultOwnerName;
    final ownerPhone = _location?.ownerPhone ??
        _settings[AppConstants.keyOwnerPhone] ??
        AppConstants.defaultOwnerPhone;
    final footer = (_location?.invoiceFooter ??
            _settings[AppConstants.keyInvoiceFooter] ??
            '')
        .trim();
    final payment = _paymentInfo();
    final transferContent = _transferContent();
    final qrPayload = _dynamicQrPayload(payment, transferContent);
    final staticQr = _needsPayment ? _staticQrImage() : null;
    final showStatic = staticQr != null && (qrPayload == null || _useStatic);
    final showDynamic = qrPayload != null && !showStatic;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Chi tiết hóa đơn'),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit),
            onPressed: () async {
              await Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => InvoiceCreateScreen(
                    month: inv.month, year: inv.year, roomId: room.id),
              ));
              await _load();
            },
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: _delete,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          RepaintBoundary(
            key: _shareKey,
            child: Container(
              color: AppColors.bgLight,
              padding: const EdgeInsets.all(4),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [AppColors.primary, AppColors.primaryDark],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('HÓA ĐƠN TIỀN NHÀ',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.bold)),
                        Text(
                            FormatUtils.monthName(inv.month, inv.year)
                                .toUpperCase(),
                            style: const TextStyle(color: Colors.white70)),
                        const SizedBox(height: 12),
                        Text(building,
                            style: const TextStyle(color: Colors.white)),
                        Text(
                            'Phòng ${room.roomNumber} - ${_tenant?.fullName ?? '-'}',
                            style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          _itemRow('Tiền phòng', inv.rentFee),
                          if (inv.internetFee > 0)
                            _itemRow('Mạng internet', inv.internetFee),
                          if (inv.elevatorFee > 0)
                            _itemRow('Thang máy, vệ sinh', inv.elevatorFee),
                          if (inv.washingFee > 0)
                            _itemRow('Máy giặt', inv.washingFee),
                          _meterRow(
                            'Điện',
                            inv.elecOld,
                            inv.elecNew,
                            inv.elecUsed,
                            inv.elecUnitPrice,
                            inv.elecFee,
                            'kWh',
                          ),
                          _meterRow(
                            'Nước',
                            inv.waterOld,
                            inv.waterNew,
                            inv.waterUsed,
                            inv.waterUnitPrice,
                            inv.waterFee,
                            'm³',
                          ),
                          if (inv.extraFee != 0)
                            _extraRow(inv),
                          const Divider(height: 24),
                          Row(
                            children: [
                              Text(
                                  inv.prevDebt > 0
                                      ? 'CỘNG THÁNG NÀY'
                                      : 'TỔNG CỘNG',
                                  style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold)),
                              const Spacer(),
                              Text('${FormatUtils.money(inv.total)}đ',
                                  style: TextStyle(
                                      fontSize: inv.prevDebt > 0 ? 16 : 20,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.primary)),
                            ],
                          ),
                          if (inv.prevDebt > 0) ...[
                            _itemRow('Nợ cũ (kết chuyển)', inv.prevDebt),
                            const Divider(height: 16),
                            Row(
                              children: [
                                const Text('CẦN THANH TOÁN',
                                    style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold)),
                                const Spacer(),
                                Text('${FormatUtils.money(inv.amountDue)}đ',
                                    style: const TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.primary)),
                              ],
                            ),
                          ],
                          if ((inv.notes ?? '').trim().isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text('Ghi chú: ${inv.notes!.trim()}',
                                  style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textSecondary)),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Thông tin thanh toán',
                                    style: TextStyle(
                                        fontWeight: FontWeight.bold)),
                                const SizedBox(height: 8),
                                Text('Chủ nhà: $ownerName'),
                                if (payment != null) ...[
                                  if (payment.bankName.isNotEmpty)
                                    Text('Ngân hàng: ${payment.bankName}'),
                                  Text('STK: ${payment.accountNumber}'),
                                  if (payment.holder.isNotEmpty)
                                    Text('Chủ TK: ${payment.holder}'),
                                  if (transferContent.isNotEmpty)
                                    Text('Nội dung CK: "$transferContent"'),
                                ] else
                                  const Text(
                                    'Địa điểm chưa cấu hình tài khoản ngân hàng',
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: AppColors.textSecondary),
                                  ),
                                if (payment != null && !payment.canBuildQr)
                                  const Text(
                                    'Chưa xác định được mã ngân hàng để tạo QR',
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: AppColors.textSecondary),
                                  ),
                                Text('Zalo: $ownerPhone'),
                              ],
                            ),
                          ),
                          if (showDynamic || showStatic) ...[
                            const SizedBox(width: 8),
                            Column(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    border: Border.all(
                                        color: Colors.grey.shade300),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: showDynamic
                                      ? QrImageView(
                                          data: qrPayload,
                                          version: QrVersions.auto,
                                          size: 130,
                                          backgroundColor: Colors.white,
                                        )
                                      : staticQr,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                    showDynamic
                                        ? 'Quét QR (đã gồm số tiền)'
                                        : 'Quét QR thanh toán',
                                    style: const TextStyle(
                                        fontSize: 11,
                                        color: AppColors.textSecondary)),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (footer.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        footer,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.textSecondary),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (qrPayload != null && staticQr != null)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text('Dùng ảnh QR tĩnh'),
              value: _useStatic,
              onChanged: (v) => setState(() => _useStatic = v),
            ),
          const SizedBox(height: 12),
          _paymentCard(inv),
          const SizedBox(height: 8),
          if (inv.paymentStatus != PaymentStatus.carried) ...[
            if (inv.remaining > 0)
              ElevatedButton.icon(
                onPressed: _recordPayment,
                icon: const Icon(Icons.payments_outlined),
                label: const Text('Ghi nhận thanh toán'),
                style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.statusOccupied),
              ),
            if (inv.remaining > 0 || _payments.isNotEmpty)
              OutlinedButton.icon(
                onPressed: _togglePaid,
                icon: Icon(inv.paymentStatus == PaymentStatus.paid
                    ? Icons.undo
                    : Icons.check_circle_outline),
                label: Text(inv.paymentStatus == PaymentStatus.paid
                    ? 'Bỏ đánh dấu đã thu (xóa các lần thu)'
                    : 'Đánh dấu đã thu hết'),
              ),
          ],
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _sharing ? null : _shareAsImage,
            icon: _sharing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.share),
            label: Text(_sharing ? 'Đang tạo ảnh...' : 'Chia sẻ ảnh hóa đơn'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _copyText,
            icon: const Icon(Icons.copy),
            label: const Text('Copy nội dung'),
          ),
          if (inv.remaining > 0 &&
              inv.paymentStatus != PaymentStatus.carried) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _remind,
              icon: const Icon(Icons.notifications_active_outlined),
              label: const Text('Nhắc đóng tiền'),
            ),
            if (_showCompose) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _composeAi,
                icon: const Icon(Icons.auto_awesome),
                label: const Text('Soạn tin AI'),
              ),
            ],
          ],
        ],
      ),
    );
  }

  /// Thông tin thanh toán CHỈ của địa điểm này (không fallback địa điểm khác).
  PaymentInfo? _paymentInfo() => resolvePaymentInfo(_location);

  /// Nội dung CK đã sanitize (dùng thống nhất cho dòng hiển thị, QR, text).
  String _transferContent() {
    final tpl = (_location?.transferTemplate ?? '').trim();
    return sanitizeTransferContent(buildTransferContent(
        tpl.isEmpty ? 'Phòng [PHONG] [THANG]' : tpl,
        _room!.roomNumber,
        _invoice!.month,
        _invoice!.year));
  }

  /// Chỉ hiện QR (động hoặc tĩnh) khi HĐ còn tiền phải thu.
  /// HĐ đã thu đủ / đã kết chuyển nợ sang HĐ sau → KHÔNG hiện QR, tránh khách
  /// quét ảnh hóa đơn cũ và chuyển tiền lần 2.
  bool get _needsPayment => invoiceNeedsPayment(_invoice!);

  String? _dynamicQrPayload(PaymentInfo? payment, String content) {
    if (!_needsPayment) return null;
    if (payment == null || !payment.canBuildQr) return null;
    return buildVietQrPayload(
      bankBin: payment.bankBin!,
      accountNumber: payment.accountNumber,
      // Số cần thu thực tế (đã gồm nợ cũ, trừ phần đã thu).
      amount: _invoice!.remaining,
      description: content,
    );
  }

  /// Ảnh QR tĩnh: ưu tiên ảnh riêng của địa điểm. Ảnh mặc định trong asset
  /// (VietQR tĩnh ACB 970416 / STK 658746 — đã giải mã kiểm tra) CHỈ dùng khi
  /// địa điểm đúng là tài khoản đó. Địa điểm chưa có STK → không hiện QR nào,
  /// tránh khách chuyển nhầm vào tài khoản của nhà khác.
  Widget? _staticQrImage() {
    final path = _location?.qrImagePath;
    if (path != null && path.isNotEmpty && File(path).existsSync()) {
      return Image.file(File(path),
          width: 110, height: 110, fit: BoxFit.contain);
    }
    if (isDefaultStaticQrAccount(_location)) {
      return Image.asset('assets/images/qr.png',
          width: 110, height: 110, fit: BoxFit.contain);
    }
    return null;
  }

  String _plainText({bool reminder = false}) {
    final inv = _invoice!;
    final pay = _paymentInfo();
    final building = _location?.name ??
        _settings[AppConstants.keyBuildingName] ??
        AppConstants.defaultBuildingName;
    if (reminder) {
      return formatReminderText(
        inv: inv,
        roomNumber: _room!.roomNumber,
        buildingName: building,
        tenantName: _tenant?.fullName,
        bankName: pay?.bankName,
        bankAccount: pay?.accountNumber,
        bankHolder: pay?.holder,
        transferContent: _transferContent(),
      );
    }
    return formatInvoiceText(
      inv: inv,
      roomNumber: _room!.roomNumber,
      buildingName: building,
      tenantName: _tenant?.fullName,
      bankName: pay?.bankName,
      bankAccount: pay?.accountNumber,
      bankHolder: pay?.holder,
      transferContent: _transferContent(),
      footer: _location?.invoiceFooter ??
          _settings[AppConstants.keyInvoiceFooter],
    );
  }

  /// Mở màn Soạn tin AI với dữ liệu của hóa đơn này (không gửi SĐT/CCCD).
  Future<void> _composeAi() async {
    final inv = _invoice!;
    final late = invoiceDaysLate(inv.month, inv.year, DateTime.now());
    final building = _location?.name ??
        _settings[AppConstants.keyBuildingName] ??
        AppConstants.defaultBuildingName;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => MessageComposerScreen(
        context: MessageContext(
          buildingName: building,
          roomNumber: _room!.roomNumber,
          tenantName: _tenant?.fullName,
          amount: inv.remaining,
          month: inv.month,
          year: inv.year,
          daysLate: late,
          contractEnd: _tenant?.contractEnd,
        ),
        initialScenario: late > 0
            ? MessageScenario.overdueReminder
            : MessageScenario.firstReminder,
      ),
    ));
  }

  Future<void> _copyText() async {
    await Clipboard.setData(ClipboardData(text: _plainText()));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Đã copy nội dung hóa đơn')));
  }

  Future<void> _remind() async {
    final text = _plainText(reminder: true);
    final phone = _tenant?.phone?.trim() ?? '';
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (phone.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.sms_outlined),
                title: const Text('Gửi SMS'),
                subtitle: Text(phone),
                onTap: () => Navigator.pop(ctx, 'sms'),
              ),
            ListTile(
              leading: const Icon(Icons.share),
              title: const Text('Chia sẻ (Zalo…)'),
              onTap: () => Navigator.pop(ctx, 'share'),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'sms') {
      final uri =
          Uri(scheme: 'sms', path: phone, queryParameters: {'body': text});
      final ok = await launchUrl(uri);
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Không mở được ứng dụng tin nhắn')));
      }
    } else {
      await Share.share(text);
    }
  }

  Widget _paymentCard(Invoice inv) {
    final style = paymentStatusStyle(inv.paymentStatus);
    Widget line(String label, int value, {Color? color, bool bold = false}) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            children: [
              Expanded(child: Text(label)),
              Text('${FormatUtils.money(value)}đ',
                  style: TextStyle(
                      color: color,
                      fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
            ],
          ),
        );
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('Thanh toán',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: style.color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(style.label,
                      style: TextStyle(
                          color: style.color,
                          fontWeight: FontWeight.w600,
                          fontSize: 12)),
                ),
              ],
            ),
            const Divider(),
            line('Tiền tháng này', inv.total),
            if (inv.prevDebt > 0) line('Nợ cũ', inv.prevDebt),
            line('Phải trả', inv.amountDue, bold: true),
            line('Đã trả', inv.paidAmount, color: AppColors.statusOccupied),
            line('Còn thiếu', inv.remaining,
                color: inv.remaining > 0 ? Colors.orange.shade800 : null,
                bold: true),
            if (inv.paymentStatus == PaymentStatus.carried)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                    'Khoản còn thiếu đã được cộng vào hóa đơn tháng sau.',
                    style: TextStyle(
                        fontSize: 12, color: AppColors.textSecondary)),
              ),
            if (_payments.isNotEmpty) ...[
              const Divider(),
              const Text('Các lần thanh toán',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              for (final p in _payments)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(
                      '${FormatUtils.money(p.amount)}đ • ${p.methodLabel}'),
                  subtitle: Text(FormatUtils.date(p.paidAt) +
                      ((p.note ?? '').isEmpty ? '' : ' • ${p.note}')),
                  trailing: IconButton(
                    tooltip: 'Xóa lần thu này',
                    icon: const Icon(Icons.delete_outline, size: 20),
                    onPressed: () => _deletePayment(p),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _extraRow(Invoice inv) {
    final isPlus = inv.extraFee > 0;
    final note = (inv.extraFeeNote ?? '').trim();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
              child: Text(
                  '${isPlus ? 'Phụ phí' : 'Giảm trừ'}${note.isEmpty ? '' : ' ($note)'}')),
          Text('${isPlus ? '' : '-'}${FormatUtils.money(inv.extraFee.abs())}đ',
              style: TextStyle(color: isPlus ? null : Colors.green.shade700)),
        ],
      ),
    );
  }

  Widget _itemRow(String label, int value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Text('${FormatUtils.money(value)}đ'),
        ],
      ),
    );
  }

  Widget _meterRow(String label, int old, int curr, int used, int price,
      int fee, String unit) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                  child: Text('$label sinh hoạt',
                      style: const TextStyle(fontWeight: FontWeight.w500))),
              Text('${FormatUtils.money(fee)}đ'),
            ],
          ),
          Text(
            '   $old → $curr  ($used $unit × ${FormatUtils.money(price)}đ)',
            style: const TextStyle(
                fontSize: 12, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}
