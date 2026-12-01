import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../config/constants.dart';
import '../../providers/app_state.dart';
import '../../services/ai/ai_config_service.dart';
import '../../services/ai/bank_reconcile_service.dart';
import '../../services/ai/gemini_client.dart';
import '../../services/ai/meter_ocr_service.dart';
import '../../services/ai/reconcile_writer.dart';
import '../../utils/format_utils.dart';
import '../../utils/vietqr_utils.dart';
import '../../widgets/meter_photo_widgets.dart';

/// Luồng "Đối khớp CK": chọn ảnh -> AI trích xuất giao dịch -> khớp bằng code
/// -> người dùng xác nhận -> ghi thu. Ảnh sao kê chỉ nằm trong bộ nhớ, không lưu.
Future<void> startBankReconcile(
  BuildContext context, {
  required int month,
  required int year,
}) async {
  final app = context.read<AppState>();
  final messenger = ScaffoldMessenger.of(context);
  void snack(String m) => messenger.showSnackBar(SnackBar(content: Text(m)));

  final cfg = AiConfigService(app.settingsRepo);
  final key = await cfg.getApiKey();
  final models = await cfg.getModels();
  if (key == null) {
    snack('Chưa có API key. Vào Cài đặt > Trợ lý AI để nhập.');
    return;
  }

  final files = await ImagePicker().pickMultiImage();
  if (files.isEmpty || !context.mounted) return;

  // Đồng ý quyền riêng tư dùng chung (nếu chưa).
  if (!await cfg.hasConsent()) {
    if (!context.mounted) return;
    if (!await askPrivacyConsent(context)) return;
    await cfg.recordConsent();
  }
  if (!context.mounted) return;

  final status = ValueNotifier<String>('Đang đọc ảnh 1/${files.length}...');
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 16),
            Expanded(
              child: ValueListenableBuilder<String>(
                valueListenable: status,
                builder: (_, v, __) => Text(v),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  void closeProgress() {
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
  }

  final client = GeminiClient();
  final txns = <BankTxn>[];
  try {
    final svc =
        BankReconcileService(client: client, apiKey: key, models: models);
    for (var i = 0; i < files.length; i++) {
      status.value = 'Đang đọc ảnh ${i + 1}/${files.length}...';
      // Ảnh sao kê dài: nén cạnh lớn hơn để chữ vẫn rõ. Không lưu ra đĩa.
      final bytes = await compressMeterImage(await files[i].readAsBytes(),
          maxSide: 2000);
      txns.addAll(await svc.extractTransactions(bytes));
    }
  } on GeminiException catch (e) {
    closeProgress();
    snack(e.isTemporary
        ? 'AI tạm thời chưa phản hồi. Hãy thử lại sau ít phút.'
        : e.message);
    return;
  } catch (_) {
    closeProgress();
    snack('Không xử lý được ảnh. Hãy thử lại.');
    return;
  } finally {
    client.close();
  }
  closeProgress();
  if (!context.mounted) return;

  final deduped = dedupeTransactions(txns);
  if (deduped.isEmpty) {
    snack('Không thấy giao dịch tiền vào nào trong ảnh.');
    return;
  }
  // Bỏ các giao dịch đã ghi thu ở lần đối khớp trước (quét lại cùng ảnh).
  final (unique, skipped) = await dropAlreadyRecorded(app.paymentRepo, deduped);
  if (!context.mounted) return;
  if (unique.isEmpty) {
    snack('Tất cả $skipped giao dịch trong ảnh đã được ghi thu trước đó.');
    return;
  }
  if (skipped > 0) {
    snack('Bỏ qua $skipped giao dịch đã ghi thu trước đó.');
  }

  final invoices = await app.unpaidInvoicesUpTo(month, year);
  if (!context.mounted) return;
  if (invoices.isEmpty) {
    snack('Không có hóa đơn nào còn phải thu để đối khớp.');
    return;
  }
  final roomById = {for (final r in app.rooms) r.id!: r};
  final tpl = (app.currentLocation?.transferTemplate ?? '').trim();
  final candidates = <ReconcileCandidate>[
    for (final inv in invoices)
      if (roomById[inv.roomId] != null)
        ReconcileCandidate(
          invoiceId: inv.id!,
          roomNumber: roomById[inv.roomId]!.roomNumber,
          remaining: inv.remaining,
          month: inv.month,
          year: inv.year,
          transferContent: sanitizeTransferContent(buildTransferContent(
              tpl.isEmpty ? 'Phòng [PHONG] [THANG]' : tpl,
              roomById[inv.roomId]!.roomNumber,
              inv.month,
              inv.year)),
        ),
  ];
  final suggestions = matchTransactions(unique, candidates);

  final selected = await Navigator.of(context).push<List<MatchSuggestion>>(
    MaterialPageRoute(builder: (_) => _ReconcileScreen(suggestions)),
  );
  if (selected == null || selected.isEmpty) return;

  // Người dùng đã bấm xác nhận -> mới ghi.
  final n = await applyReconcileSuggestions(
    invoiceRepo: app.invoiceRepo,
    paymentRepo: app.paymentRepo,
    selected: selected,
  );
  app.notifyDataChanged();
  snack(n == 0
      ? 'Không ghi được khoản nào (hóa đơn đã được thu đủ).'
      : 'Đã ghi thu $n khoản chuyển khoản.');
}

String _levelLabel(MatchLevel l) {
  switch (l) {
    case MatchLevel.strong:
      return 'Khớp chắc';
    case MatchLevel.partial:
      return 'Thu 1 phần';
    case MatchLevel.review:
      return 'Số tiền dư';
    case MatchLevel.amountOnly:
      return 'Chỉ khớp số tiền';
    case MatchLevel.none:
      return 'Không khớp';
  }
}

Color _levelColor(MatchLevel l) {
  switch (l) {
    case MatchLevel.strong:
      return Colors.green.shade700;
    case MatchLevel.partial:
      return Colors.blue.shade700;
    case MatchLevel.review:
      return Colors.deepOrange;
    case MatchLevel.amountOnly:
      return Colors.amber.shade800;
    case MatchLevel.none:
      return Colors.grey;
  }
}

class _ReconcileScreen extends StatefulWidget {
  final List<MatchSuggestion> suggestions;
  const _ReconcileScreen(this.suggestions);

  @override
  State<_ReconcileScreen> createState() => _ReconcileScreenState();
}

class _ReconcileScreenState extends State<_ReconcileScreen> {
  late final List<bool> _checked;

  @override
  void initState() {
    super.initState();
    _checked = [for (final s in widget.suggestions) s.defaultChecked];
  }

  List<MatchSuggestion> get _selected => [
        for (var i = 0; i < widget.suggestions.length; i++)
          if (_checked[i] && widget.suggestions[i].candidate != null)
            widget.suggestions[i]
      ];

  @override
  Widget build(BuildContext context) {
    final matched =
        widget.suggestions.where((s) => s.candidate != null).toList();
    final unmatched =
        widget.suggestions.where((s) => s.candidate == null).toList();
    final selected = _selected;
    final sum = selected.fold<int>(0, (a, s) => a + s.payAmount);

    return Scaffold(
      appBar: AppBar(title: const Text('Đối khớp chuyển khoản')),
      body: ListView(
        children: [
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text(
                'AI chỉ đọc giao dịch từ ảnh; việc khớp với hóa đơn do app '
                'tính. Chỉ các khoản được tick mới được ghi thu. Hãy đối '
                'chiếu với app ngân hàng trước khi xác nhận.',
                style:
                    TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          ),
          for (var i = 0; i < widget.suggestions.length; i++)
            if (widget.suggestions[i].candidate != null) _tile(i),
          if (unmatched.isNotEmpty) ...[
            Container(
              width: double.infinity,
              color: Colors.grey.shade100,
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text('Không khớp (${unmatched.length}) - sẽ không ghi',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      color: AppColors.textSecondary)),
            ),
            for (final s in unmatched)
              ListTile(
                dense: true,
                leading: const Icon(Icons.help_outline, color: Colors.grey),
                title: Text('${FormatUtils.money(s.txn.amount)}đ'),
                subtitle: Text(
                    '${s.txn.content.isEmpty ? '(không có nội dung)' : s.txn.content}'
                    '${s.txn.time != null ? '\n${s.txn.time}' : ''}'),
              ),
          ],
          if (matched.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Không có giao dịch nào khớp với hóa đơn còn nợ.'),
            ),
          const SizedBox(height: 80),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: ElevatedButton.icon(
            onPressed: selected.isEmpty
                ? null
                : () => Navigator.pop(context, selected),
            icon: const Icon(Icons.check),
            label: Text(selected.isEmpty
                ? 'Chưa chọn khoản nào'
                : 'Xác nhận ghi thu ${selected.length} khoản '
                    '(${FormatUtils.money(sum)}đ)'),
          ),
        ),
      ),
    );
  }

  Widget _tile(int i) {
    final s = widget.suggestions[i];
    final c = s.candidate!;
    final color = _levelColor(s.level);
    return CheckboxListTile(
      value: _checked[i],
      onChanged: (v) => setState(() => _checked[i] = v ?? false),
      controlAffinity: ListTileControlAffinity.leading,
      title: Row(
        children: [
          Expanded(
            child: Text(
                'Phòng ${c.roomNumber} • ${FormatUtils.money(s.txn.amount)}đ',
                style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(_levelLabel(s.level),
                style: TextStyle(fontSize: 11, color: color)),
          ),
        ],
      ),
      subtitle: Text(
        'Nội dung: ${s.txn.content.isEmpty ? '(không có)' : s.txn.content}'
        '${s.txn.time != null ? ' • ${s.txn.time}' : ''}\n'
        'HĐ T${c.month}/${c.year}, còn thiếu ${FormatUtils.money(c.remaining)}đ'
        '${s.level == MatchLevel.review ? ' • dư ${FormatUtils.money(s.excess)}đ (chỉ ghi ${FormatUtils.money(s.payAmount)}đ)' : ''}\n'
        '${s.reason}',
        style: const TextStyle(fontSize: 12),
      ),
      isThreeLine: true,
    );
  }
}
