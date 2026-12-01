import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../config/constants.dart';
import '../../models/expense.dart';
import '../../providers/app_state.dart';
import '../../services/ai/ai_config_service.dart';
import '../../services/ai/ai_feature_flags.dart';
import '../../services/ai/expense_ocr_service.dart';
import '../../services/ai/gemini_client.dart';
import '../../services/media_store.dart';
import '../../utils/format_utils.dart';
import '../../widgets/ai_feature_widgets.dart';
import '../../widgets/doc_photo_widgets.dart';
import '../../widgets/meter_photo_widgets.dart';

/// Thêm/sửa một khoản chi. Trả `true` khi đã lưu/xóa.
class ExpenseFormScreen extends StatefulWidget {
  final int locationId;
  final int month;
  final int year;
  final Expense? expense;
  const ExpenseFormScreen({
    super.key,
    required this.locationId,
    required this.month,
    required this.year,
    this.expense,
  });

  @override
  State<ExpenseFormScreen> createState() => _ExpenseFormScreenState();
}

class _ExpenseFormScreenState extends State<ExpenseFormScreen> {
  static const String _receiptDir = 'receipts';

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _amount;
  late final TextEditingController _meter;
  late final TextEditingController _notes;
  late String _category;
  late int _month;
  late int _year;
  DateTime? _date;

  String? _receipt; // đường dẫn tương đối đang gắn với form
  final Set<String> _addedFiles = {}; // file mới ghi trong lúc sửa form
  bool _saved = false;

  bool _showScan = false;
  bool _scanning = false;
  List<String> _scanWarnings = [];

  bool get _isEdit => widget.expense != null;

  @override
  void initState() {
    super.initState();
    final e = widget.expense;
    _category = e?.category ?? ExpenseCategory.electricTotal;
    _title = TextEditingController(
        text: e?.title ?? ExpenseCategory.label(_category));
    _amount = TextEditingController(text: e == null ? '' : '${e.amount}');
    _meter = TextEditingController(text: e?.meterUsed?.toString() ?? '');
    _notes = TextEditingController(text: e?.notes ?? '');
    _month = e?.month ?? widget.month;
    _year = e?.year ?? widget.year;
    _date = e?.expenseDate ?? (e == null ? DateTime.now() : null);
    _receipt = e?.receiptImagePath;
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadFlags());
  }

  @override
  void dispose() {
    // Thoát mà không lưu: dọn các ảnh vừa chụp.
    if (!_saved) {
      for (final f in _addedFiles) {
        MediaStore.instance.delete(f);
      }
    }
    _title.dispose();
    _amount.dispose();
    _meter.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _loadFlags() async {
    final flags = await loadAiFlags(context);
    if (!mounted) return;
    setState(() => _showScan = flags.isVisible(AiFeature.expenseScan));
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  void _onCategoryChanged(String c) {
    setState(() {
      // Tên mặc định theo hạng mục được cập nhật nếu người dùng chưa tự sửa.
      final t = _title.text.trim();
      if (t.isEmpty ||
          ExpenseCategory.all.any((k) => ExpenseCategory.label(k) == t)) {
        _title.text = ExpenseCategory.label(c);
      }
      _category = c;
      if (!ExpenseCategory.hasMeter(c)) _meter.clear();
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      locale: const Locale('vi', 'VN'),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<String> _writeReceipt(Uint8List bytes) async {
    final rel = await MediaStore.instance.saveImage(bytes, _receiptDir,
        fileName: 'e${DateTime.now().microsecondsSinceEpoch}.jpg');
    _addedFiles.add(rel);
    return rel;
  }

  Future<void> _setReceipt(Uint8List bytes) async {
    final rel = await _writeReceipt(bytes);
    if (mounted) setState(() => _receipt = rel);
  }

  Future<ImageSource?> _chooseSource() async {
    if (!supportsCamera) return ImageSource.gallery;
    return showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Chụp ảnh'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Chọn từ thư viện'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
  }

  /// Quét biên lai bằng AI: chọn ảnh -> AI -> ĐIỀN SẴN vào form. Không tự lưu.
  Future<void> _scan() async {
    final source = await _chooseSource();
    if (source == null || !mounted) return;
    final cfg = AiConfigService(context.read<AppState>().settingsRepo);
    final key = await cfg.getApiKey();
    final models = await cfg.getModels();
    if (!mounted) return;
    if (key == null) {
      _snack('Chưa có API key. Vào Cài đặt > Trợ lý AI để nhập.');
      return;
    }
    if (!await cfg.hasConsent()) {
      if (!mounted) return;
      if (!await askPrivacyConsent(context)) return;
      await cfg.recordConsent();
    }
    if (!mounted) return;

    setState(() => _scanning = true);
    final client = GeminiClient();
    try {
      final bytes = await pickAndCompress(context, source, maxSide: 1600);
      if (bytes == null || !mounted) return;
      final r = await ExpenseOcrService(
              client: client, apiKey: key, models: models)
          .readReceipt(bytes);
      if (!mounted) return;
      setState(() {
        if (r.category != null) _category = r.category!;
        if (r.title != null) {
          _title.text = r.title!;
        } else if (r.category != null) {
          _title.text = ExpenseCategory.label(r.category!);
        }
        if (r.amount != null) _amount.text = '${r.amount}';
        if (r.date != null) _date = r.date;
        if (r.meterUsed != null) _meter.text = '${r.meterUsed}';
        _scanWarnings = r.warnings;
      });
      // Giữ luôn ảnh làm biên lai nếu chưa có (lưu cục bộ, không gửi đi đâu thêm).
      if (_receipt == null) await _setReceipt(bytes);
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

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final app = context.read<AppState>();
    final old = widget.expense;
    final meter = ExpenseCategory.hasMeter(_category) &&
            _meter.text.trim().isNotEmpty
        ? FormatUtils.parseInt(_meter.text)
        : null;
    final e = Expense(
      id: old?.id,
      locationId: old?.locationId ?? widget.locationId,
      month: _month,
      year: _year,
      category: _category,
      title: _title.text.trim(),
      amount: FormatUtils.parseInt(_amount.text),
      meterUsed: meter,
      expenseDate: _date,
      receiptImagePath: _receipt,
      notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
      createdAt: old?.createdAt,
    );
    if (old == null) {
      await app.expenseRepo.insert(e);
    } else {
      await app.expenseRepo.update(e);
    }
    _saved = true;
    // Dọn ảnh không còn dùng: ảnh cũ bị thay/xóa và ảnh mới chụp rồi bỏ.
    final keep = _receipt;
    for (final f in _addedFiles) {
      if (f != keep) await MediaStore.instance.delete(f);
    }
    final oldPath = old?.receiptImagePath;
    if (oldPath != null && oldPath != keep) {
      await MediaStore.instance.delete(oldPath);
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa khoản chi'),
        content: Text('Xóa "${widget.expense!.title}"?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Xóa')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await context.read<AppState>().expenseRepo.delete(widget.expense!.id!);
    _saved = true;
    for (final f in _addedFiles) {
      await MediaStore.instance.delete(f);
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final hasMeter = ExpenseCategory.hasMeter(_category);
    final years = {for (var y = _year - 2; y <= _year + 1; y++) y}.toList()
      ..sort();
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Sửa chi phí' : 'Thêm chi phí'),
        actions: [
          if (_isEdit)
            IconButton(
              tooltip: 'Xóa',
              icon: const Icon(Icons.delete_outline),
              onPressed: _delete,
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_showScan) ...[
              OutlinedButton.icon(
                onPressed: _scanning ? null : _scan,
                icon: _scanning
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.document_scanner_outlined),
                label: Text(
                    _scanning ? 'Đang đọc hóa đơn...' : 'Quét hóa đơn (AI)'),
              ),
              MeterWarningBox(warnings: _scanWarnings),
              const SizedBox(height: 12),
            ],
            DropdownButtonFormField<String>(
              key: ValueKey(_category),
              initialValue: _category,
              decoration: const InputDecoration(labelText: 'Hạng mục *'),
              items: [
                for (final c in ExpenseCategory.all)
                  DropdownMenuItem(
                      value: c, child: Text(ExpenseCategory.label(c))),
              ],
              onChanged: (v) {
                if (v != null) _onCategoryChanged(v);
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _title,
              decoration: const InputDecoration(labelText: 'Tên khoản chi *'),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Bắt buộc' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _amount,
              decoration: const InputDecoration(
                  labelText: 'Số tiền (VNĐ) *', suffixText: 'đ'),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              validator: (v) =>
                  FormatUtils.parseInt(v) > 0 ? null : 'Nhập số tiền lớn hơn 0',
            ),
            if (hasMeter) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _meter,
                decoration: InputDecoration(
                  labelText: 'Số kWh / m³ trên hóa đơn nhà nước',
                  suffixText:
                      _category == ExpenseCategory.waterTotal ? 'm³' : 'kWh',
                  helperText:
                      'Dùng để đối chiếu với tổng số điện/nước các phòng.',
                ),
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              ),
            ],
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                  'Ngày chi: ${_date != null ? FormatUtils.date(_date) : 'Chưa chọn'}'),
              trailing: const Icon(Icons.calendar_today),
              onTap: _pickDate,
            ),
            Row(
              children: [
                const Text('Tính vào tháng:'),
                const SizedBox(width: 12),
                DropdownButton<int>(
                  value: _month,
                  items: [
                    for (var m = 1; m <= 12; m++)
                      DropdownMenuItem(value: m, child: Text('Tháng $m')),
                  ],
                  onChanged: (v) => setState(() => _month = v ?? _month),
                ),
                const SizedBox(width: 12),
                DropdownButton<int>(
                  value: _year,
                  items: [
                    for (final y in years)
                      DropdownMenuItem(value: y, child: Text('$y')),
                  ],
                  onChanged: (v) => setState(() => _year = v ?? _year),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _notes,
              decoration: const InputDecoration(labelText: 'Ghi chú'),
              maxLines: 2,
            ),
            const SizedBox(height: 16),
            const Text('Ảnh biên lai (không bắt buộc)',
                style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: DocPhotoSlot(
                label: 'Biên lai',
                relPath: _receipt,
                onBytes: _setReceipt,
                onRemove: () async {
                  if (mounted) setState(() => _receipt = null);
                },
              ),
            ),
            const Text('Ảnh lưu trong máy và trong file sao lưu.',
                style:
                    TextStyle(fontSize: 11, color: AppColors.textSecondary)),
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
