import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/providers/data_version_provider.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/category.dart';
import '../../../data/models/transaction.dart';
import '../../../data/models/wallet.dart';
import '../../../data/repositories/budget_repository.dart';
import '../../../data/repositories/category_repository.dart';
import '../../../data/repositories/transaction_repository.dart';
import '../../../data/repositories/wallet_repository.dart';
import '../../../services/ai/ai_client.dart';
import '../../../services/ai/ai_providers.dart';
import '../../../services/ai/ai_transaction_service.dart';
import '../../../services/parser/rule_transaction_parser.dart';
import '../../../services/speech_input_service.dart';
import 'add_transaction_screen.dart';

/// Mở hộp nhập nhanh bằng câu tự nhiên / giọng nói ("ăn phở 55k hôm qua").
Future<void> showQuickInputSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const QuickInputSheet(),
  );
}

/// Nút nhỏ mở [showQuickInputSheet], đặt cạnh FAB thêm giao dịch.
class QuickInputFab extends StatelessWidget {
  final String heroTag;
  const QuickInputFab({super.key, required this.heroTag});

  @override
  Widget build(BuildContext context) {
    return FloatingActionButton.small(
      heroTag: heroTag,
      tooltip: 'Nhập nhanh',
      onPressed: () => showQuickInputSheet(context),
      child: const Icon(Icons.bolt),
    );
  }
}

class QuickInputSheet extends ConsumerStatefulWidget {
  const QuickInputSheet({super.key});

  @override
  ConsumerState<QuickInputSheet> createState() => _QuickInputSheetState();
}

class _QuickInputSheetState extends ConsumerState<QuickInputSheet> {
  final _ctrl = TextEditingController();
  final _speech = SpeechInputService();
  final _txRepo = TransactionRepository();
  final _budgetRepo = BudgetRepository();

  List<Category> _categories = [];
  Wallet? _wallet;
  ParsedTransaction? _parsed;
  bool _micVisible = true;
  bool _listening = false;
  bool _saving = false;
  // Kết quả AI chỉ có hiệu lực cho đúng câu đã gửi; sửa câu thì quay về parser offline.
  ParsedTransaction? _aiResult;
  String? _aiText;
  bool _aiBusy = false;

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(_reparse);
    _load();
    _prepareMic();
  }

  @override
  void dispose() {
    _ctrl.removeListener(_reparse);
    _ctrl.dispose();
    _speech.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final cats = await CategoryRepository().getAll();
    final wallets = await WalletRepository().getAll(includeArchived: false);
    if (!mounted) return;
    setState(() {
      _categories = cats;
      _wallet = wallets.where((w) => w.isDefault).firstOrNull ?? wallets.firstOrNull;
    });
    _reparse();
  }

  /// Đã có quyền micro từ trước thì kiểm tra luôn bộ nhận dạng để ẩn mic nếu máy không có.
  /// Chưa có quyền thì để nút hiện, xin quyền khi người dùng bấm.
  Future<void> _prepareMic() async {
    if (!await _speech.hasPermission()) return;
    final result = await _speech.init(onStatus: _onSpeechStatus, onError: _onSpeechError);
    if (!mounted) return;
    if (result == SpeechInitResult.unavailable) setState(() => _micVisible = false);
  }

  void _reparse() {
    final text = _ctrl.text.trim();
    setState(() {
      if (text != _aiText) {
        _aiResult = null;
        _aiText = null;
      }
      _parsed = text.isEmpty
          ? null
          : (_aiResult ?? parseTransaction(text, _categories, now: DateTime.now()));
    });
  }

  /// Chỉ gọi khi người dùng bấm nút; không tự gửi mỗi lần gõ.
  Future<void> _analyzeWithAi() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty || _aiBusy) return;
    setState(() => _aiBusy = true);
    try {
      final client = await ref.read(aiConfigServiceProvider).createClient();
      final result = await aiParseTransaction(client, text, _categories, now: DateTime.now());
      if (!mounted) return;
      _aiResult = result;
      _aiText = text;
      _reparse();
    } on AiException catch (e) {
      if (mounted) _snack(e.message);
    } catch (e) {
      debugPrint('Phân tích AI lỗi: ${e.runtimeType}');
      if (mounted) _snack('Không phân tích được bằng AI. Vui lòng thử lại.');
    } finally {
      if (mounted) setState(() => _aiBusy = false);
    }
  }

  void _onSpeechStatus(String status) {
    if (!mounted) return;
    if (status == 'done' || status == 'notListening') setState(() => _listening = false);
  }

  void _onSpeechError(String error) {
    if (!mounted) return;
    setState(() => _listening = false);
    // Không nghe thấy gì / không khớp là chuyện thường, không cần báo lỗi.
    if (error == 'error_no_match' || error == 'error_speech_timeout') return;
    _snack('Không nhận được giọng nói. Vui lòng thử lại.');
  }

  void _snack(String message) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _toggleMic() async {
    if (_listening) {
      await _speech.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    final result = await _speech.init(onStatus: _onSpeechStatus, onError: _onSpeechError);
    if (!mounted) return;
    switch (result) {
      case SpeechInitResult.noPermission:
        _snack('Chưa cấp quyền micro. Hãy cấp quyền trong Cài đặt của máy để nhập bằng giọng nói.');
        return;
      case SpeechInitResult.unavailable:
        setState(() => _micVisible = false);
        _snack('Máy này chưa hỗ trợ nhận dạng giọng nói.');
        return;
      case SpeechInitResult.ready:
        break;
    }
    setState(() => _listening = true);
    try {
      await _speech.listen((words, isFinal) {
        if (!mounted) return;
        _ctrl.value = TextEditingValue(
          text: words,
          selection: TextSelection.collapsed(offset: words.length),
        );
        if (isFinal) setState(() => _listening = false);
      });
    } catch (e) {
      debugPrint('Bắt đầu nghe lỗi: ${e.runtimeType}');
      if (!mounted) return;
      setState(() => _listening = false);
      _snack('Không bật được micro. Vui lòng thử lại.');
    }
  }

  /// Danh mục dùng khi lưu: khớp được thì dùng, không thì "Khác" của loại giao dịch.
  Category? _effectiveCategory(ParsedTransaction p) {
    if (p.categoryId != null) {
      return _categories.where((c) => c.id == p.categoryId).firstOrNull;
    }
    return fallbackCategory(p.type, _categories);
  }

  /// Hiện khi AI sẵn sàng, đã có câu nhập và parser offline chưa chắc chắn (confidence < 0.6).
  bool get _showAiButton {
    final p = _parsed;
    if (!(ref.watch(aiReadyProvider).valueOrNull ?? false)) return false;
    return p != null && _aiResult == null && p.confidence < 0.6;
  }

  bool get _canSave {
    final p = _parsed;
    return !_saving && p != null && p.hasAmount && _wallet != null;
  }

  Future<void> _save() async {
    final p = _parsed;
    final wallet = _wallet;
    if (p == null || !p.hasAmount || wallet == null) return;
    final category = _effectiveCategory(p);
    if (category == null) {
      _snack('Chưa có danh mục phù hợp. Hãy dùng "Sửa chi tiết".');
      return;
    }
    setState(() => _saving = true);
    final now = DateTime.now().toIso8601String();
    final tx = Transaction(
      type: p.type,
      amount: p.amount!,
      categoryId: category.id!,
      date: toIso(p.date),
      note: p.note.isEmpty ? null : p.note,
      paymentMethod: wallet.paymentMethod,
      walletId: wallet.id,
      createdAt: now,
      updatedAt: now,
    );
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await _txRepo.insert(tx);
    } on TransactionException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
      return;
    } catch (e) {
      debugPrint('Lưu nhập nhanh lỗi: ${e.runtimeType}');
      if (!mounted) return;
      setState(() => _saving = false);
      messenger.showSnackBar(
          const SnackBar(content: Text('Không lưu được giao dịch. Vui lòng thử lại.')));
      return;
    }
    if (!mounted) return;
    bumpDataVersion(ref);
    final warning = await _budgetWarning(tx);
    navigator.pop();
    messenger.showSnackBar(SnackBar(
      content: Text(warning ?? 'Đã lưu ${formatCurrency(tx.amount)} • ${category.name}'),
      duration: Duration(seconds: warning == null ? 3 : 5),
    ));
  }

  /// Lỗi ở đây không được làm hỏng việc lưu nên chỉ bỏ qua cảnh báo.
  Future<String?> _budgetWarning(Transaction saved) async {
    try {
      final alerts = await _budgetRepo.alertsAfterSave(saved);
      return alerts.isEmpty ? null : alerts.map((a) => a.message).join('\n');
    } catch (e) {
      debugPrint('Kiểm tra ngân sách lỗi: ${e.runtimeType}');
      return null;
    }
  }

  void _editDetails() {
    final p = _parsed;
    final navigator = Navigator.of(context);
    final category = p == null ? null : _effectiveCategory(p);
    navigator.pop();
    navigator.push(MaterialPageRoute(
      builder: (_) => AddTransactionScreen(
        initialType: p?.type,
        initialCategoryId: category?.id,
        initialAmount: p?.amount,
        initialDate: p?.date,
        initialNote: (p?.note.isEmpty ?? true) ? null : p!.note,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _ctrl,
                autofocus: true,
                minLines: 1,
                maxLines: 3,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  labelText: 'Nhập nhanh',
                  hintText: 'VD: ăn phở 55k hôm qua',
                  border: const OutlineInputBorder(),
                  suffixIcon: _micVisible
                      ? IconButton(
                          tooltip: _listening ? 'Dừng nghe' : 'Nhập bằng giọng nói',
                          icon: Icon(_listening ? Icons.stop_circle : Icons.mic,
                              color: _listening ? Theme.of(context).colorScheme.error : null),
                          onPressed: _toggleMic,
                        )
                      : null,
                ),
              ),
              const SizedBox(height: 12),
              _buildPreview(context),
              if (_showAiButton) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _aiBusy ? null : _analyzeWithAi,
                  icon: _aiBusy
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.auto_awesome, size: 18),
                  label: const Text('Phân tích bằng AI'),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _saving ? null : _editDetails,
                      child: const Text('Sửa chi tiết'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _canSave ? _save : null,
                      child: _saving
                          ? const SizedBox(
                              width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('Lưu'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPreview(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final p = _parsed;
    if (p == null) {
      return Text(
        'Gõ hoặc nói một câu, ví dụ "cafe 30k", "nhận lương 15tr", "xăng 80k hôm qua".',
        style: TextStyle(color: scheme.onSurfaceVariant),
      );
    }
    final category = _effectiveCategory(p);
    final isIncome = p.type == 'income';
    final amountColor = isIncome ? AppColors.income : AppColors.expense;
    final labelStyle = TextStyle(color: scheme.onSurfaceVariant);
    Widget row(String label, Widget value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            children: [
              SizedBox(width: 84, child: Text(label, style: labelStyle)),
              Expanded(child: value),
            ],
          ),
        );
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (p.hasAmount)
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  '${isIncome ? '+' : '-'}${formatCurrency(p.amount!)}',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: amountColor),
                ),
              )
            else
              Text('Chưa nhận ra số tiền (vd: 50k, 1tr5)',
                  style: TextStyle(color: scheme.error, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            row('Loại', Text(isIncome ? 'Thu nhập' : 'Chi tiêu')),
            row(
              'Danh mục',
              Text(
                category == null
                    ? 'Chưa rõ'
                    : (p.categoryId == null ? '${category.name} (mặc định)' : category.name),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            row('Ngày', Text(formatDate(p.date))),
            row('Ví', Text(_wallet?.name ?? 'Chưa có ví', overflow: TextOverflow.ellipsis)),
            if (p.note.isNotEmpty) row('Ghi chú', Text(p.note, maxLines: 2, overflow: TextOverflow.ellipsis)),
            if (_aiResult != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('Kết quả do AI phân tích, hãy kiểm tra lại trước khi lưu.',
                    style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
              )
            else if (p.confidence < 0.6 && p.hasAmount)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('Chưa chắc về danh mục, hãy kiểm tra hoặc bấm "Sửa chi tiết".',
                    style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
              ),
          ],
        ),
      ),
    );
  }
}
