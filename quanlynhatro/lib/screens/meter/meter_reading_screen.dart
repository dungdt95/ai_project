import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../config/constants.dart';
import '../../models/invoice.dart';
import '../../models/room.dart';
import '../../providers/app_state.dart';
import '../../services/ai/ai_feature_flags.dart';
import '../../services/ai/gemini_client.dart';
import '../../services/ai/meter_ocr_service.dart';
import '../../services/ai/meter_scan_coordinator.dart';
import '../../utils/meter_label.dart';
import '../../widgets/ai_feature_widgets.dart';
import '../../widgets/meter_photo_widgets.dart';
import '../../utils/format_utils.dart';

class MeterReadingScreen extends StatefulWidget {
  final int month;
  final int year;
  const MeterReadingScreen({
    super.key,
    required this.month,
    required this.year,
  });

  @override
  State<MeterReadingScreen> createState() => _MeterReadingScreenState();
}

class _RoomMeter {
  final Room room;
  final Invoice? existing;
  final TextEditingController elecOld;
  final TextEditingController elecNew;
  final TextEditingController waterOld;
  final TextEditingController waterNew;

  // Ảnh công tơ + kết quả AI (chỉ điền sẵn)
  String? elecImage;
  String? waterImage;
  List<String> elecWarn = [];
  List<String> waterWarn = [];
  String? elecNote;
  String? waterNote;
  String? elecAi; // giá trị ô khi AI điền, để biết người dùng đã sửa chưa
  String? waterAi;
  double? elecAvg;
  double? waterAvg;

  _RoomMeter({
    required this.room,
    required this.existing,
    required int prevElec,
    required int prevWater,
  })  : elecOld = TextEditingController(
            text: (existing?.elecOld ?? prevElec).toString()),
        elecNew = TextEditingController(
            text: existing?.elecNew.toString() ?? ''),
        waterOld = TextEditingController(
            text: (existing?.waterOld ?? prevWater).toString()),
        waterNew = TextEditingController(
            text: existing?.waterNew.toString() ?? '') {
    elecImage = existing?.elecImagePath;
    waterImage = existing?.waterImagePath;
  }

  void dispose() {
    elecOld.dispose();
    elecNew.dispose();
    waterOld.dispose();
    waterNew.dispose();
  }
}

class _MeterReadingScreenState extends State<MeterReadingScreen> {
  late int _month;
  late int _year;
  List<_RoomMeter> _items = [];
  int _elecPrice = AppConstants.defaultElecPrice;
  int _waterPrice = AppConstants.defaultWaterPrice;
  bool _loading = true;
  bool _scanning = false;
  String _scanStatus = '';
  int _pendingCount = 0;
  bool _meterAi = false; // công tắc "Đọc số điện/nước qua ảnh" + AI sẵn sàng
  MeterScanCoordinator? _coord;

  @override
  void initState() {
    super.initState();
    _month = widget.month;
    _year = widget.year;
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    for (final i in _items) {
      i.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final app = context.read<AppState>();
    final flagsFuture = loadAiFlags(context);
    final loc = app.currentLocation;
    _elecPrice = loc?.elecPrice ?? AppConstants.defaultElecPrice;
    _waterPrice = loc?.waterPrice ?? AppConstants.defaultWaterPrice;

    final items = <_RoomMeter>[];
    for (final room in app.rooms) {
      if (!room.isOccupied) continue;
      final existing = await app.invoiceRepo
          .getByRoomAndMonth(room.id!, _month, _year);
      final prev = await app.invoiceRepo
          .getPreviousInvoice(room.id!, _month, _year);
      final history = (await app.invoiceRepo.getByRoom(room.id!))
          .where((i) =>
              i.year < _year || (i.year == _year && i.month < _month))
          .take(3)
          .toList();
      final meter = _RoomMeter(
        room: room,
        existing: existing,
        prevElec: prev?.elecNew ?? 0,
        prevWater: prev?.waterNew ?? 0,
      )
        ..elecAvg =
            MeterScanCoordinator.averageUsage(history.map((i) => i.elecUsed))
        ..waterAvg =
            MeterScanCoordinator.averageUsage(history.map((i) => i.waterUsed));
      items.add(meter);
    }
    final flags = await flagsFuture;
    final pending = await _c.queue.forMonth(_month, _year);
    if (mounted) {
      setState(() {
        _items = items;
        _meterAi = flags.isVisible(AiFeature.meterOcr);
        _loading = false;
        _pendingCount = pending.length;
      });
    }
  }

  Future<void> _changeMonth() async {
    final picked = await showDialog<DateTime>(
      context: context,
      builder: (_) => _MonthPicker(initial: DateTime(_year, _month)),
    );
    if (picked != null) {
      for (final i in _items) {
        i.dispose();
      }
      setState(() {
        _month = picked.month;
        _year = picked.year;
        _loading = true;
        _items = [];
      });
      await _load();
    }
  }

  int _elecOld(_RoomMeter m) => FormatUtils.parseInt(m.elecOld.text);
  int _elecNew(_RoomMeter m) => FormatUtils.parseInt(m.elecNew.text);
  int _waterOld(_RoomMeter m) => FormatUtils.parseInt(m.waterOld.text);
  int _waterNew(_RoomMeter m) => FormatUtils.parseInt(m.waterNew.text);

  int _elecUsed(_RoomMeter m) {
    final v = _elecNew(m) - _elecOld(m);
    return v < 0 ? 0 : v;
  }

  int _waterUsed(_RoomMeter m) {
    final v = _waterNew(m) - _waterOld(m);
    return v < 0 ? 0 : v;
  }

  int _elecFee(_RoomMeter m) => _elecUsed(m) * _elecPrice;
  int _waterFee(_RoomMeter m) => _waterUsed(m) * _waterPrice;

  int _itemTotal(_RoomMeter m) {
    return m.room.baseRent +
        m.room.internetFee +
        m.room.elevatorFee +
        m.room.washingFee +
        _elecFee(m) +
        _waterFee(m);
  }

  bool _hasInput(_RoomMeter m) => m.elecNew.text.trim().isNotEmpty ||
      m.waterNew.text.trim().isNotEmpty;

  MeterScanCoordinator get _c => _coord ??=
      MeterScanCoordinator(context.read<AppState>().settingsRepo);

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  /// Điền sẵn số AI đọc được vào ô "Số mới" + gắn ảnh + cảnh báo. KHÔNG lưu.
  void _setResult(_RoomMeter m, MeterType type, int? reading,
      List<String> warns, String? note, String imagePath) {
    final isElec = type == MeterType.electric;
    final ctrl = isElec ? m.elecNew : m.waterNew;
    setState(() {
      if (reading != null) ctrl.text = reading.toString();
      if (isElec) {
        m.elecImage = imagePath;
        m.elecWarn = warns;
        m.elecNote = note;
        m.elecAi = ctrl.text;
      } else {
        m.waterImage = imagePath;
        m.waterWarn = warns;
        m.waterNote = note;
        m.waterAi = ctrl.text;
      }
    });
  }

  void _applyCapture(_RoomMeter m, MeterType type, MeterCaptureResult r) {
    final read = r.read;
    if (read == null) {
      setState(() {
        if (type == MeterType.electric) {
          m.elecImage = r.imagePath;
        } else {
          m.waterImage = r.imagePath;
        }
        if (r.queued) _pendingCount++;
      });
      return;
    }
    _setResult(m, type, read.reading, read.warnings, read.note, r.imagePath);
  }

  /// Người dùng sửa tay số do AI điền -> bỏ cảnh báo (họ đã tự kiểm tra).
  void _clearIfEdited(_RoomMeter m) {
    if (m.elecAi != null && m.elecNew.text != m.elecAi) {
      m.elecWarn = [];
      m.elecNote = null;
      m.elecAi = null;
    }
    if (m.waterAi != null && m.waterNew.text != m.waterAi) {
      m.waterWarn = [];
      m.waterNote = null;
      m.waterAi = null;
    }
  }

  /// Hỏi người dùng ảnh này thuộc phòng nào (khi nhãn không khớp). null = bỏ qua.
  Future<_RoomMeter?> _pickRoom(String? label, Uint8List? preview) {
    return showDialog<_RoomMeter?>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(label == null
            ? 'Không đọc được nhãn. Ảnh này của phòng nào?'
            : 'Nhãn "$label" chưa gắn với phòng nào. Ảnh này của phòng nào?'),
        children: [
          if (preview != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
              child: Image.memory(preview, height: 140, fit: BoxFit.contain),
            ),
          for (final it in _items)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, it),
              child: Text(_roomOptionText(it),
                  style: const TextStyle(fontSize: 15)),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, null),
            child: const Text('Bỏ qua ảnh này',
                style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  String _roomOptionText(_RoomMeter it) {
    final label = it.room.meterLabel;
    return label == null
        ? 'Phòng ${it.room.roomNumber}'
        : 'Phòng ${it.room.roomNumber}  (nhãn $label)';
  }

  /// Chọn nhiều ảnh công tơ điện -> AI đọc từng ảnh -> khớp phòng theo nhãn.
  Future<void> _batchScan() async {
    if (!await _c.aiReady()) {
      _snack('Hãy bật Trợ lý AI và nhập API key trong Cài đặt trước.');
      return;
    }
    if (!mounted) return;
    if (!await _c.ensureConsent(() => askPrivacyConsent(context))) return;
    final files = await ImagePicker().pickMultiImage();
    if (files.isEmpty || !mounted) return;

    setState(() => _scanning = true);
    var ok = 0, skipped = 0, queued = 0;
    try {
      for (var i = 0; i < files.length; i++) {
        if (!mounted) return;
        setState(
            () => _scanStatus = 'Đang đọc ảnh ${i + 1}/${files.length}...');
        Uint8List bytes;
        try {
          bytes = await compressMeterImage(await files[i].readAsBytes());
        } on GeminiException {
          skipped++;
          continue;
        }
        MeterReadResult r;
        try {
          r = await _c.read(bytes, MeterType.electric);
        } on GeminiException catch (e) {
          if (e.isTemporary) {
            // AI đang bận: lưu ảnh này và các ảnh còn lại vào hàng chờ.
            for (var j = i; j < files.length; j++) {
              final b = j == i
                  ? bytes
                  : await compressMeterImage(await files[j].readAsBytes());
              await _c.queueImage(b, null, MeterType.electric, _month, _year);
              queued++;
            }
          } else {
            _snack(e.message);
          }
          break;
        }
        if (!mounted) return;
        var m = matchRoomByLabel<_RoomMeter>(
            r.roomLabel, _items, (x) => x.room.meterLabel);
        m ??= await _pickRoom(r.roomLabel, bytes);
        if (m == null) {
          skipped++;
          continue;
        }
        final path = await _c.saveMeterImage(
            bytes, m.room.id!, MeterType.electric, _month, _year);
        _setResult(
            m,
            MeterType.electric,
            r.reading,
            checkMeterReading(
                reading: r.reading,
                prevReading: _elecOld(m),
                avgUsage: m.elecAvg,
                confidence: r.confidence),
            r.note,
            path);
        ok++;
      }
    } finally {
      final pending = await _c.queue.forMonth(_month, _year);
      if (mounted) {
        setState(() {
          _scanning = false;
          _scanStatus = '';
          _pendingCount = pending.length;
        });
      }
    }
    var msg = 'Đã điền sẵn $ok phòng. Hãy kiểm tra các ô rồi bấm Lưu.';
    if (skipped > 0) msg += ' Bỏ qua $skipped ảnh.';
    if (queued > 0) {
      msg += ' AI đang bận, $queued ảnh đã vào hàng chờ để quét sau.';
    }
    _snack(msg);
  }

  /// Quét AI tất cả ảnh đang chờ của tháng này.
  Future<void> _scanPending() async {
    if (!await _c.aiReady()) {
      _snack('Hãy bật Trợ lý AI và nhập API key trong Cài đặt trước.');
      return;
    }
    if (!mounted) return;
    if (!await _c.ensureConsent(() => askPrivacyConsent(context))) return;
    final list = await _c.queue.forMonth(_month, _year);
    if (list.isEmpty || !mounted) return;

    setState(() => _scanning = true);
    var ok = 0;
    String? stopMsg;
    try {
      for (var i = 0; i < list.length; i++) {
        if (!mounted) return;
        final item = list[i];
        setState(() =>
            _scanStatus = 'Đang quét ảnh chờ ${i + 1}/${list.length}...');
        Uint8List bytes;
        try {
          bytes = await (await _c.media.resolve(item.imagePath)).readAsBytes();
        } catch (_) {
          await _c.queue.remove(item.id); // file mất -> bỏ khỏi hàng chờ
          continue;
        }
        final isElec = item.meterType == MeterType.electric;
        _RoomMeter? m = item.roomId == null
            ? null
            : _items.where((x) => x.room.id == item.roomId).firstOrNull;
        MeterReadResult r;
        try {
          r = await _c.read(bytes, item.meterType);
        } on GeminiException catch (e) {
          stopMsg = e.isTemporary
              ? 'AI vẫn đang bận, các ảnh còn lại giữ trong hàng chờ.'
              : e.message;
          break;
        }
        if (!mounted) return;
        m ??= matchRoomByLabel<_RoomMeter>(
            r.roomLabel, _items, (x) => x.room.meterLabel);
        m ??= await _pickRoom(r.roomLabel, bytes);
        if (m == null) continue; // giữ trong hàng chờ
        _setResult(
            m,
            item.meterType,
            r.reading,
            checkMeterReading(
                reading: r.reading,
                prevReading: isElec ? _elecOld(m) : _waterOld(m),
                avgUsage: isElec ? m.elecAvg : m.waterAvg,
                confidence: r.confidence),
            r.note,
            item.imagePath);
        await _c.queue.remove(item.id);
        ok++;
      }
    } finally {
      final pending = await _c.queue.forMonth(_month, _year);
      if (mounted) {
        setState(() {
          _scanning = false;
          _scanStatus = '';
          _pendingCount = pending.length;
        });
      }
    }
    _snack(stopMsg ??
        'Đã quét xong $ok ảnh chờ. Hãy kiểm tra các ô rồi bấm Lưu.');
  }

  Future<void> _saveAll() async {
    final app = context.read<AppState>();
    int saved = 0;
    final invalidRooms = <String>[];
    // Các HĐ đã hợp lệ, chờ ghi (để hỏi kết chuyển nợ 1 lần cho cả đợt)
    final pending = <(_RoomMeter, Invoice)>[];

    for (final m in _items) {
      if (!_hasInput(m)) continue;
      final eOld = _elecOld(m);
      final eNew = _elecNew(m);
      final wOld = _waterOld(m);
      final wNew = _waterNew(m);
      if (eNew < eOld || wNew < wOld) {
        invalidRooms.add(m.room.roomNumber);
        continue;
      }

      final tenant = await app.tenantRepo.getCurrentByRoom(m.room.id!);
      final invoice = Invoice(
        id: m.existing?.id,
        roomId: m.room.id!,
        tenantId: tenant?.id,
        month: _month,
        year: _year,
        rentFee: m.existing?.rentFee ?? m.room.baseRent,
        internetFee: m.existing?.internetFee ?? m.room.internetFee,
        elevatorFee: m.existing?.elevatorFee ?? m.room.elevatorFee,
        washingFee: m.existing?.washingFee ?? m.room.washingFee,
        elecOld: eOld,
        elecNew: eNew,
        elecUnitPrice: _elecPrice,
        waterOld: wOld,
        waterNew: wNew,
        waterUnitPrice: _waterPrice,
        isPaid: m.existing?.isPaid ?? false,
        paidDate: m.existing?.paidDate,
        createdAt: m.existing?.createdAt ?? DateTime.now(),
        extraFee: m.existing?.extraFee ?? 0,
        extraFeeNote: m.existing?.extraFeeNote,
        notes: m.existing?.notes,
        elecImagePath: m.elecImage,
        waterImagePath: m.waterImage,
        // Giữ nguyên nợ cũ / kết chuyển khi sửa HĐ đã có
        prevDebt: m.existing?.prevDebt ?? 0,
        debtCarriedTo: m.existing?.debtCarriedTo,
      );
      pending.add((m, invoice));
    }

    // Phòng tạo HĐ mới mà HĐ trước còn nợ -> hỏi 1 lần cho tất cả.
    final carryFrom = <int, Invoice>{}; // roomId -> HĐ cũ còn nợ
    for (final (m, inv) in pending) {
      if (inv.id != null) continue;
      final c = await app.invoiceRepo
          .getCarryCandidate(m.room.id!, _month, _year);
      if (c != null) carryFrom[m.room.id!] = c;
    }
    var doCarry = false;
    if (carryFrom.isNotEmpty) {
      if (!mounted) return;
      final roomNames = {for (final m in _items) m.room.id!: m.room.roomNumber};
      final ans = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Cộng nợ cũ vào hóa đơn mới?'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Các phòng sau còn nợ từ hóa đơn tháng trước:'),
                const SizedBox(height: 8),
                for (final e in carryFrom.entries)
                  Text('• Phòng ${roomNames[e.key] ?? '?'}: '
                      '${FormatUtils.money(e.value.remaining)}đ '
                      '(${FormatUtils.monthYear(e.value.month, e.value.year)})'),
                const SizedBox(height: 8),
                const Text('Nếu đồng ý, hóa đơn cũ được đánh dấu "Đã kết chuyển" '
                    'và khoản nợ chỉ tính ở hóa đơn mới.'),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Không cộng')),
            ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Cộng nợ cũ')),
          ],
        ),
      );
      doCarry = ans == true;
    }

    for (final (m, invoice) in pending) {
      if (invoice.id == null) {
        await app.invoiceRepo.insertWithCarry(
            invoice, doCarry ? carryFrom[m.room.id!]?.id : null);
      } else {
        await app.invoiceRepo.update(invoice);
      }
      saved++;
    }
    if (saved > 0) app.notifyDataChanged();

    if (!mounted) return;
    final msg = invalidRooms.isNotEmpty
        ? 'Đã lưu $saved phòng. Lỗi (số mới < số cũ): ${invalidRooms.join(', ')}'
        : 'Đã lưu $saved phòng';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    if (invalidRooms.isEmpty && saved > 0) {
      Navigator.of(context).pop(true);
    } else {
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final filledCount = _items.where(_hasInput).length;
    final monthTotal =
        _items.where(_hasInput).fold<int>(0, (s, m) => s + _itemTotal(m));

    return Scaffold(
      appBar: AppBar(
        title: GestureDetector(
          onTap: _changeMonth,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Ghi số ${FormatUtils.monthYear(_month, _year)}'),
              const Icon(Icons.arrow_drop_down),
            ],
          ),
        ),
        actions: [
          if (_meterAi)
            IconButton(
              tooltip: 'Quét ảnh hàng loạt (công tơ điện)',
              icon: const Icon(Icons.collections_outlined),
              onPressed: (_loading || _scanning) ? null : _batchScan,
            ),
          if (_meterAi && _pendingCount > 0)
            IconButton(
              tooltip: 'Quét AI tất cả ảnh chờ ($_pendingCount)',
              icon: Badge(
                label: Text('$_pendingCount'),
                child: const Icon(Icons.hourglass_top),
              ),
              onPressed: (_loading || _scanning) ? null : _scanPending,
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                _buildPriceBar(filledCount),
                if (_scanning)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const LinearProgressIndicator(),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
                        child: Text(_scanStatus,
                            style: const TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                    itemCount: _items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (_, idx) => _buildRoomCard(_items[idx]),
                  ),
                ),
              ],
            ),
      bottomNavigationBar: _buildBottomBar(filledCount, monthTotal),
    );
  }

  Widget _buildPriceBar(int filledCount) {
    return Container(
      color: AppColors.primary.withOpacity(0.05),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          const Icon(Icons.electric_bolt, color: Colors.orange, size: 18),
          const SizedBox(width: 4),
          Text('${FormatUtils.money(_elecPrice)}đ/kWh',
              style: const TextStyle(fontSize: 13)),
          const SizedBox(width: 16),
          const Icon(Icons.water_drop, color: Colors.blue, size: 18),
          const SizedBox(width: 4),
          Text('${FormatUtils.money(_waterPrice)}đ/m³',
              style: const TextStyle(fontSize: 13)),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: filledCount > 0 ? AppColors.primary : Colors.grey.shade300,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text('$filledCount/${_items.length}',
                style: TextStyle(
                  fontSize: 12,
                  color: filledCount > 0 ? Colors.white : Colors.grey,
                  fontWeight: FontWeight.bold,
                )),
          ),
        ],
      ),
    );
  }

  Widget _buildRoomCard(_RoomMeter m) {
    final tenant = context.read<AppState>().tenantOf(m.room);
    final hasInput = _hasInput(m);
    return Card(
      margin: EdgeInsets.zero,
      elevation: hasInput ? 2 : 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: hasInput
              ? AppColors.primary.withOpacity(0.4)
              : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(m.room.roomNumber,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.bold)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(tenant?.fullName ?? 'Trống',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 15)),
                ),
                if (m.existing != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.orange.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text('Đã có HĐ',
                        style: TextStyle(
                            fontSize: 11,
                            color: Colors.orange,
                            fontWeight: FontWeight.w600)),
                  ),
              ],
            ),
            const SizedBox(height: 12),

            // Điện
            _buildMeterSection(
              icon: Icons.electric_bolt,
              iconColor: Colors.orange,
              label: 'Điện',
              oldCtrl: m.elecOld,
              newCtrl: m.elecNew,
              used: _elecUsed(m),
              fee: _elecFee(m),
              unit: 'kWh',
              unitPrice: _elecPrice,
              m: m,
              type: MeterType.electric,
            ),
            const SizedBox(height: 10),

            // Nước
            _buildMeterSection(
              icon: Icons.water_drop,
              iconColor: Colors.blue,
              label: 'Nước',
              oldCtrl: m.waterOld,
              newCtrl: m.waterNew,
              used: _waterUsed(m),
              fee: _waterFee(m),
              unit: 'm³',
              unitPrice: _waterPrice,
              m: m,
              type: MeterType.water,
            ),

            // Breakdown chi tiết khi có input
            if (hasInput) ...[
              const SizedBox(height: 12),
              _buildBreakdown(m),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMeterSection({
    required IconData icon,
    required Color iconColor,
    required String label,
    required TextEditingController oldCtrl,
    required TextEditingController newCtrl,
    required int used,
    required int fee,
    required String unit,
    required int unitPrice,
    required _RoomMeter m,
    required MeterType type,
  }) {
    final isElec = type == MeterType.electric;
    final image = isElec ? m.elecImage : m.waterImage;
    final warns = isElec ? m.elecWarn : m.waterWarn;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: iconColor.withOpacity(0.05),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: iconColor.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: iconColor),
              const SizedBox(width: 4),
              Text(label,
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: iconColor.withOpacity(0.9))),
              const Spacer(),
              Text('${FormatUtils.money(unitPrice)}đ/$unit',
                  style: const TextStyle(
                      fontSize: 11, color: AppColors.textSecondary)),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _meterInput(oldCtrl, 'Số cũ', iconColor),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6),
                child: Icon(Icons.arrow_forward, size: 16, color: Colors.grey),
              ),
              Expanded(
                child: _meterInput(newCtrl, 'Số mới', iconColor,
                    m: m, warn: warns.isNotEmpty),
              ),
            ],
          ),
          Row(
            children: [
              if (_meterAi)
                MeterPhotoButtons(
                  type: type,
                  roomId: m.room.id!,
                  month: _month,
                  year: _year,
                  prevReading: () => isElec ? _elecOld(m) : _waterOld(m),
                  avgUsage: () => isElec ? m.elecAvg : m.waterAvg,
                  onResult: (r) => _applyCapture(m, type, r),
                ),
              const Spacer(),
              if (image != null) MeterThumb(relPath: image, size: 40),
            ],
          ),
          MeterWarningBox(
              warnings: warns, note: isElec ? m.elecNote : m.waterNote),
          const SizedBox(height: 8),
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: iconColor.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text('$used $unit',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: iconColor)),
              ),
              const Spacer(),
              Text('${FormatUtils.money(fee)}đ',
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: iconColor)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _meterInput(TextEditingController c, String hint, Color color,
      {_RoomMeter? m, bool warn = false}) {
    final border = warn ? Colors.amber.shade700 : color;
    return TextField(
      controller: c,
      decoration: InputDecoration(
        hintText: hint,
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide(
              color: border.withValues(alpha: warn ? 1 : 0.3),
              width: warn ? 2 : 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide(
              color: border.withValues(alpha: warn ? 1 : 0.3),
              width: warn ? 2 : 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide(color: border, width: 1.5),
        ),
        filled: true,
        fillColor: Colors.white,
      ),
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
      onChanged: (_) => setState(() {
        if (m != null) _clearIfEdited(m);
      }),
    );
  }

  Widget _buildBreakdown(_RoomMeter m) {
    final r = m.room;
    final items = <(String, int, IconData?, Color?)>[
      ('Tiền phòng', r.baseRent, Icons.home, Colors.blue),
      if (r.internetFee > 0)
        ('Mạng internet', r.internetFee, Icons.wifi, Colors.purple),
      if (r.elevatorFee > 0)
        ('Thang máy, vệ sinh', r.elevatorFee, Icons.elevator, Colors.teal),
      if (r.washingFee > 0)
        ('Máy giặt', r.washingFee, Icons.local_laundry_service, Colors.indigo),
      ('Tiền điện (${_elecUsed(m)} kWh)', _elecFee(m), Icons.electric_bolt,
          Colors.orange),
      ('Tiền nước (${_waterUsed(m)} m³)', _waterFee(m), Icons.water_drop,
          Colors.blue),
    ];
    final total = _itemTotal(m);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.primary.withOpacity(0.04),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.primary.withOpacity(0.15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.receipt_long, size: 14, color: AppColors.primary),
              SizedBox(width: 4),
              Text('Tổng kết hóa đơn',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary)),
            ],
          ),
          const SizedBox(height: 8),
          ...items.map((it) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    if (it.$3 != null)
                      Icon(it.$3!, size: 13, color: it.$4 ?? Colors.grey),
                    const SizedBox(width: 6),
                    Expanded(
                        child: Text(it.$1,
                            style: const TextStyle(fontSize: 13))),
                    Text('${FormatUtils.money(it.$2)}đ',
                        style: const TextStyle(fontSize: 13)),
                  ],
                ),
              )),
          const Divider(height: 16),
          Row(
            children: [
              const Text('TỔNG CỘNG',
                  style:
                      TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
              const Spacer(),
              Text('${FormatUtils.money(total)}đ',
                  style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBar(int filledCount, int monthTotal) {
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 8,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Tổng tạm tính',
                      style: TextStyle(
                          fontSize: 12, color: AppColors.textSecondary)),
                  Text('${FormatUtils.money(monthTotal)}đ',
                      style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary)),
                ],
              ),
            ),
            ElevatedButton.icon(
              onPressed: filledCount == 0 ? null : _saveAll,
              icon: const Icon(Icons.save),
              label: Text('Lưu $filledCount HĐ'),
              style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 20, vertical: 14)),
            ),
          ],
        ),
      ),
    );
  }
}

class _MonthPicker extends StatefulWidget {
  final DateTime initial;
  const _MonthPicker({required this.initial});
  @override
  State<_MonthPicker> createState() => _MonthPickerState();
}

class _MonthPickerState extends State<_MonthPicker> {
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
                    onPressed: () => setState(() => _year--),
                    icon: const Icon(Icons.chevron_left)),
                Text('Năm $_year',
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold)),
                IconButton(
                    onPressed: () => setState(() => _year++),
                    icon: const Icon(Icons.chevron_right)),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: List.generate(
                  12,
                  (i) => ChoiceChip(
                        label: Text('Th ${i + 1}'),
                        selected: _month == i + 1,
                        onSelected: (_) => setState(() => _month = i + 1),
                      )),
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
            child: const Text('Chọn')),
      ],
    );
  }
}
