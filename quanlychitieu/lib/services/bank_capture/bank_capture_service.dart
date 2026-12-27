import '../../data/models/pending_bank_transaction.dart';
import '../../data/models/wallet.dart';
import '../../data/repositories/category_repository.dart';
import '../../data/repositories/pending_bank_tx_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../../data/repositories/wallet_repository.dart';
import 'bank_capture_bridge.dart';
import 'bank_notification_parser.dart';
import 'bank_registry.dart';

/// Điều phối đồng bộ cấu hình, rút hàng đợi từ native, phân tích và lưu giao dịch chờ duyệt.
class BankCaptureService {
  final BankCaptureBridge bridge;
  final PendingBankTxRepository _pendingRepo;
  final SettingsRepository _settingsRepo;
  final CategoryRepository _categoryRepo;
  final WalletRepository _walletRepo;

  BankCaptureService({
    BankCaptureBridge? bridge,
    PendingBankTxRepository? pendingRepo,
    SettingsRepository? settingsRepo,
    CategoryRepository? categoryRepo,
    WalletRepository? walletRepo,
  })  : bridge = bridge ?? MethodChannelBankCaptureBridge(),
        _pendingRepo = pendingRepo ?? PendingBankTxRepository(),
        _settingsRepo = settingsRepo ?? SettingsRepository(),
        _categoryRepo = categoryRepo ?? CategoryRepository(),
        _walletRepo = walletRepo ?? WalletRepository();

  Future<void> syncConfigToNative() async {
    final enabled = await _settingsRepo.isBankCaptureEnabled();
    final packages = await _settingsRepo.getBankCapturePackages();
    await bridge.syncConfig(enabled: enabled, packages: packages);
  }

  /// Phân tích một thông báo thô và lưu vào hàng đợi chờ duyệt nếu là chi tiêu hợp lệ.
  /// Trả về `1` nếu thêm mới, `0` nếu bỏ qua hoặc trùng lặp.
  Future<int> processRawNotification(RawBankNotification raw) async {
    final enabled = await _settingsRepo.isBankCaptureEnabled();
    if (!enabled) return 0;

    final allowedPackages = await _settingsRepo.getBankCapturePackages();
    if (!allowedPackages.contains(raw.packageName)) return 0;

    final categories = await _categoryRepo.getAll(type: 'expense');
    final parsed = parseBankExpenseNotification(
      packageName: raw.packageName,
      title: raw.title,
      body: raw.body,
      receivedAt: raw.receivedAt,
      categories: categories,
    );
    if (parsed == null) return 0;

    final wallets = await _walletRepo.getAll(includeArchived: false);
    final walletMap = await _settingsRepo.getBankWalletMap();
    final suggestedWalletId = _pickSuggestedWalletId(
      packageName: raw.packageName,
      wallets: wallets,
      walletMap: walletMap,
    );

    final pending = PendingBankTransaction(
      packageName: raw.packageName,
      bankCode: parsed.bankCode,
      bankName: parsed.bankName,
      rawTitle: raw.title.trim().isEmpty ? null : raw.title.trim(),
      rawBody: raw.body.trim(),
      amount: parsed.amount,
      type: 'expense',
      suggestedCategoryId: parsed.suggestedCategoryId,
      suggestedWalletId: suggestedWalletId,
      suggestedNote: parsed.suggestedNote,
      txDate: parsed.txDate,
      receivedAt: raw.receivedAt.toIso8601String(),
      dedupeHash: parsed.dedupeHash,
      status: PendingBankStatus.pending,
    );

    final insertedId = await _pendingRepo.insertIfNew(pending);
    return insertedId != null ? 1 : 0;
  }

  /// Rút toàn bộ hàng đợi từ native, lưu giao dịch mới và dọn bản ghi cũ quá 30 ngày.
  Future<int> drainQueue() async {
    final items = await bridge.drainQueue();
    var added = 0;
    for (final raw in items) {
      added += await processRawNotification(raw);
    }
    await _pendingRepo.pruneOldHandled(days: 30);
    return added;
  }

  /// Thử phân tích một mẫu thông báo phục vụ công cụ kiểm tra trong Cài đặt.
  Future<ParsedBankExpense?> testParseSample({
    required String packageName,
    required String title,
    required String body,
  }) async {
    final categories = await _categoryRepo.getAll(type: 'expense');
    return parseBankExpenseNotification(
      packageName: packageName,
      title: title,
      body: body,
      receivedAt: DateTime.now(),
      categories: categories,
    );
  }

  int? _pickSuggestedWalletId({
    required String packageName,
    required List<Wallet> wallets,
    required Map<String, int> walletMap,
  }) {
    if (wallets.isEmpty) return null;

    final mappedId = walletMap[packageName];
    if (mappedId != null && wallets.any((w) => w.id == mappedId)) {
      return mappedId;
    }

    final preferredType =
        BankRegistry.findByPackage(packageName)?.defaultWalletType ??
            WalletTypes.bank;
    for (final w in wallets) {
      if (w.type == preferredType && w.id != null) {
        return w.id;
      }
    }

    return wallets.first.id;
  }
}
