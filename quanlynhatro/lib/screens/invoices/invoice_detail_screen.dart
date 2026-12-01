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
import '../../models/room.dart';
import '../../models/tenant.dart';
import '../../providers/app_state.dart';
import '../../utils/format_utils.dart';
import '../../utils/invoice_text_formatter.dart';
import '../../utils/vietqr_utils.dart';
import 'invoice_create_screen.dart';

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
  Map<String, String> _settings = {};
  final GlobalKey _shareKey = GlobalKey();
  bool _sharing = false;
  bool _useStatic = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final app = context.read<AppState>();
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
    if (mounted) {
      setState(() {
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
    final updated = _invoice!.copyWith(
      isPaid: !_invoice!.isPaid,
      paidDate: !_invoice!.isPaid ? DateTime.now() : null,
      clearPaidDate: _invoice!.isPaid,
    );
    await app.invoiceRepo.update(updated);
    app.notifyDataChanged();
    if (mounted) setState(() => _invoice = updated);
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Xóa hóa đơn'),
        content: const Text('Xóa hóa đơn này?'),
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
    final staticQr = _staticQrImage();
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
                              const Text('TỔNG CỘNG',
                                  style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold)),
                              const Spacer(),
                              Text('${FormatUtils.money(inv.total)}đ',
                                  style: const TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.primary)),
                            ],
                          ),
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
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _togglePaid,
                  icon: Icon(inv.isPaid
                      ? Icons.undo
                      : Icons.check_circle_outline),
                  label: Text(inv.isPaid
                      ? 'Đánh dấu chưa thu'
                      : 'Đánh dấu đã thu'),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: inv.isPaid
                          ? Colors.grey
                          : AppColors.statusOccupied),
                ),
              ),
            ],
          ),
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
          if (!inv.isPaid) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _remind,
              icon: const Icon(Icons.notifications_active_outlined),
              label: const Text('Nhắc đóng tiền'),
            ),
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

  String? _dynamicQrPayload(PaymentInfo? payment, String content) {
    if (payment == null || !payment.canBuildQr) return null;
    return buildVietQrPayload(
      bankBin: payment.bankBin!,
      accountNumber: payment.accountNumber,
      amount: _invoice!.total,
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
