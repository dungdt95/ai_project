import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../models/tenant.dart';
import '../../providers/app_state.dart';
import '../../services/ai/ai_config_service.dart';
import '../../services/ai/ai_feature_flags.dart';
import '../../services/ai/gemini_client.dart';
import '../../services/ai/id_card_ocr_service.dart';
import '../../utils/format_utils.dart';
import '../../widgets/ai_feature_widgets.dart';
import '../../widgets/doc_photo_widgets.dart';
import '../../widgets/meter_photo_widgets.dart';
import '../../widgets/room_members_section.dart';

class TenantFormScreen extends StatefulWidget {
  final int roomId;
  final Tenant? tenant;
  const TenantFormScreen({super.key, required this.roomId, this.tenant});

  @override
  State<TenantFormScreen> createState() => _TenantFormScreenState();
}

class _TenantFormScreenState extends State<TenantFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _name;
  late TextEditingController _phone;
  late TextEditingController _idCard;
  late TextEditingController _deposit;
  late TextEditingController _notes;
  late TextEditingController _birth;
  late TextEditingController _address;
  bool _showScanIdCard = false;
  bool _scanning = false;
  List<String> _scanWarnings = [];
  DateTime? _start;
  DateTime? _end;

  @override
  void initState() {
    super.initState();
    final t = widget.tenant;
    _name = TextEditingController(text: t?.fullName ?? '');
    _phone = TextEditingController(text: t?.phone ?? '');
    _idCard = TextEditingController(text: t?.idCard ?? '');
    _deposit = TextEditingController(text: t?.deposit.toString() ?? '0');
    _notes = TextEditingController(text: t?.notes ?? '');
    _birth = TextEditingController(text: FormatUtils.date(t?.birthDate));
    _address = TextEditingController(text: t?.permanentAddress ?? '');
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadFlags());
    _start = t?.contractStart;
    _end = t?.contractEnd;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _idCard.dispose();
    _deposit.dispose();
    _notes.dispose();
    _birth.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _loadFlags() async {
    final flags = await loadAiFlags(context);
    if (!mounted) return;
    setState(() => _showScanIdCard = flags.isVisible(AiFeature.idCardOcr));
  }

  /// Quét CCCD: đồng ý của khách -> chụp/chọn ảnh -> AI -> ĐIỀN SẴN vào form.
  /// Không tự lưu; ảnh chỉ nằm trong bộ nhớ để gửi rồi bỏ.
  Future<void> _scanIdCard() async {
    final source = await askIdCardConsent(context);
    if (source == null || !mounted) return;
    final cfg = AiConfigService(context.read<AppState>().settingsRepo);
    final key = await cfg.getApiKey();
    final models = await cfg.getModels();
    if (!mounted) return;
    if (key == null) {
      _snack('Chưa có API key. Vào Cài đặt > Trợ lý AI để nhập.');
      return;
    }
    // Khách đã đồng ý trong hộp thoại -> ghi nhận đồng ý quyền riêng tư chung.
    if (!await cfg.hasConsent()) await cfg.recordConsent();
    if (!mounted) return;

    setState(() => _scanning = true);
    final client = GeminiClient();
    try {
      final bytes = await pickAndCompress(context, source, maxSide: 1600);
      if (bytes == null || !mounted) return;
      final r = await IdCardOcrService(
              client: client, apiKey: key, models: models)
          .readIdCard(bytes);
      if (!mounted) return;
      setState(() {
        if (r.fullName != null) _name.text = r.fullName!;
        if (r.idNumber != null) _idCard.text = r.idNumber!;
        if (r.birthDate != null) _birth.text = FormatUtils.date(r.birthDate);
        if (r.permanentAddress != null) _address.text = r.permanentAddress!;
        _scanWarnings = r.warnings;
      });
      _snack(r.hasWarnings
          ? 'Đã điền sẵn, có mục cần kiểm tra lại. Bấm Lưu khi đã đúng.'
          : 'Đã điền sẵn thông tin. Hãy kiểm tra rồi bấm Lưu.');
    } on GeminiException catch (e) {
      _snack(e.isTemporary
          ? 'AI tạm thời chưa phản hồi. Hãy thử lại sau ít phút hoặc nhập tay.'
          : e.message);
    } catch (_) {
      _snack('Không xử lý được ảnh. Hãy thử lại hoặc nhập tay.');
    } finally {
      client.close();
      if (mounted) setState(() => _scanning = false);
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _pickDate(bool isStart) async {
    final initial = (isStart ? _start : _end) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      locale: const Locale('vi', 'VN'),
    );
    if (picked != null) {
      setState(() {
        if (isStart) {
          _start = picked;
        } else {
          _end = picked;
        }
      });
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final app = context.read<AppState>();
    // Ảnh giấy tờ được lưu ngay khi chụp/xóa -> lấy đường dẫn mới nhất từ DB
    // để Lưu không ghi đè bằng đường dẫn cũ.
    final cur = widget.tenant?.id == null
        ? null
        : await app.tenantRepo.getById(widget.tenant!.id!);
    if (!mounted) return;
    final docSrc = cur ?? widget.tenant;
    final tenant = Tenant(
      id: widget.tenant?.id,
      roomId: widget.roomId,
      fullName: _name.text.trim(),
      phone: _phone.text.trim().isEmpty ? null : _phone.text.trim(),
      idCard: _idCard.text.trim().isEmpty ? null : _idCard.text.trim(),
      contractStart: _start,
      contractEnd: _end,
      deposit: FormatUtils.parseInt(_deposit.text),
      isCurrent: widget.tenant?.isCurrent ?? true,
      notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
      idFrontPath: docSrc?.idFrontPath,
      idBackPath: docSrc?.idBackPath,
      contractImagePath: docSrc?.contractImagePath,
      moveOutDate: widget.tenant?.moveOutDate,
      birthDate: parseVnDate(_birth.text),
      permanentAddress:
          _address.text.trim().isEmpty ? null : _address.text.trim(),
    );
    if (tenant.id == null) {
      await app.checkInTenant(tenant);
    } else {
      await app.tenantRepo.update(tenant);
      await app.reloadRooms();
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _markLeft() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Đánh dấu đã trả phòng'),
        content: Text(
            'Đánh dấu khách ${widget.tenant!.fullName} đã trả phòng? Phòng sẽ trống.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Hủy')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Xác nhận')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final app = context.read<AppState>();
    await app.markTenantLeft(widget.tenant!);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.tenant == null ? 'Thêm khách thuê' : 'Sửa khách'),
        actions: [
          if (widget.tenant != null)
            IconButton(
              icon: const Icon(Icons.exit_to_app),
              tooltip: 'Đã trả phòng',
              onPressed: _markLeft,
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_showScanIdCard) ...[
              OutlinedButton.icon(
                onPressed: _scanning ? null : _scanIdCard,
                icon: _scanning
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.badge_outlined),
                label: Text(_scanning ? 'Đang đọc CCCD...' : 'Quét CCCD'),
              ),
              MeterWarningBox(warnings: _scanWarnings),
              const SizedBox(height: 12),
            ],
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Họ tên *'),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Bắt buộc' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              decoration: const InputDecoration(labelText: 'Số điện thoại'),
              keyboardType: TextInputType.phone,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9 +\-]'))
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _idCard,
              decoration: const InputDecoration(labelText: 'CCCD/CMND'),
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _birth,
              decoration: const InputDecoration(
                  labelText: 'Ngày sinh (dd/MM/yyyy)',
                  hintText: 'Không bắt buộc'),
              keyboardType: TextInputType.datetime,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9/\-.]'))
              ],
              validator: (v) => (v == null ||
                      v.trim().isEmpty ||
                      parseVnDate(v) != null)
                  ? null
                  : 'Ngày sinh không đúng, ví dụ 25/12/1990',
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _address,
              decoration: const InputDecoration(
                  labelText: 'Hộ khẩu thường trú',
                  hintText: 'Không bắt buộc'),
              maxLines: 2,
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                  'Ngày ký HĐ: ${_start != null ? FormatUtils.date(_start) : 'Chưa chọn'}'),
              trailing: const Icon(Icons.calendar_today),
              onTap: () => _pickDate(true),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                  'Ngày hết HĐ: ${_end != null ? FormatUtils.date(_end) : 'Chưa chọn'}'),
              trailing: const Icon(Icons.calendar_today),
              onTap: () => _pickDate(false),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _deposit,
              decoration: const InputDecoration(labelText: 'Tiền cọc (VNĐ)'),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _notes,
              decoration: const InputDecoration(labelText: 'Ghi chú'),
              maxLines: 3,
            ),
            const SizedBox(height: 16),
            if (widget.tenant?.id != null) ...[
              const Divider(),
              TenantDocsSection(tenant: widget.tenant!),
              const Divider(height: 32),
              RoomMembersSection(tenantId: widget.tenant!.id!),
            ] else
              const Text(
                  'Lưu khách trước, sau đó mở lại để thêm ảnh giấy tờ và người ở cùng.',
                  style: TextStyle(fontSize: 12, color: Colors.grey)),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.save),
              label: const Text('Lưu'),
            ),
          ],
        ),
      ),
    );
  }
}
