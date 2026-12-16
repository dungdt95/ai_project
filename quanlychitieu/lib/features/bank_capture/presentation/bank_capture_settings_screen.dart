import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/providers/finance_providers.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/wallet.dart';
import '../../../data/repositories/settings_repository.dart';
import '../../../services/bank_capture/bank_notification_parser.dart';
import '../../../services/bank_capture/bank_registry.dart';

/// Màn hình cài đặt tính năng tự động đọc thông báo trừ tiền ngân hàng.
class BankCaptureSettingsScreen extends ConsumerStatefulWidget {
  const BankCaptureSettingsScreen({super.key});

  @override
  ConsumerState<BankCaptureSettingsScreen> createState() =>
      _BankCaptureSettingsScreenState();
}

class _BankCaptureSettingsScreenState
    extends ConsumerState<BankCaptureSettingsScreen>
    with WidgetsBindingObserver {
  final _settingsRepo = SettingsRepository();
  final _sampleBodyCtrl = TextEditingController();

  bool _loading = true;
  bool _permissionGranted = false;
  bool _enabled = false;
  Set<String> _allowedPackages = <String>{};
  Map<String, int> _walletMap = <String, int>{};

  String _samplePackage = BankRegistry.all.first.packageName;
  bool _sampleTested = false;
  ParsedBankExpense? _sampleResult;
  bool _testingSample = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sampleBodyCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshPermission();
    }
  }

  Future<void> _load() async {
    final service = ref.read(bankCaptureServiceProvider);
    final granted = await service.bridge.isPermissionGranted();
    final enabled = await _settingsRepo.isBankCaptureEnabled();
    final packages = await _settingsRepo.getBankCapturePackages();
    final walletMap = await _settingsRepo.getBankWalletMap();
    if (!mounted) return;
    setState(() {
      _permissionGranted = granted;
      _enabled = enabled;
      _allowedPackages = packages.toSet();
      _walletMap = walletMap;
      _loading = false;
    });
  }

  Future<void> _refreshPermission() async {
    final service = ref.read(bankCaptureServiceProvider);
    if (!service.bridge.isSupportedPlatform) return;
    final granted = await service.bridge.isPermissionGranted();
    if (!mounted) return;
    setState(() => _permissionGranted = granted);
  }

  Future<void> _toggleEnabled(bool value) async {
    await _settingsRepo.setBankCaptureEnabled(value);
    await ref.read(bankCaptureServiceProvider).syncConfigToNative();
    if (!mounted) return;
    setState(() => _enabled = value);
    if (value && !_permissionGranted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Hãy cấp quyền truy cập thông báo để bắt đầu theo dõi'),
        ),
      );
    }
  }

  Future<void> _toggleBankPackage(String packageName, bool checked) async {
    final next = Set<String>.from(_allowedPackages);
    if (checked) {
      next.add(packageName);
    } else {
      next.remove(packageName);
    }
    setState(() => _allowedPackages = next);
    await _settingsRepo.setBankCapturePackages(next.toList());
    await ref.read(bankCaptureServiceProvider).syncConfigToNative();
  }

  Future<void> _setBankWallet(String packageName, int? walletId) async {
    await _settingsRepo.setBankWallet(packageName, walletId);
    if (!mounted) return;
    setState(() {
      if (walletId == null) {
        _walletMap.remove(packageName);
      } else {
        _walletMap[packageName] = walletId;
      }
    });
  }

  void _fillSampleText() {
    const samples = <String, String>{
      'com.tpb.mb.gprsandroid':
          'TPBank: TK 0123xxx456 -125,000 VND luc 16/12/2026 12:30. ND: Highlands Coffee. SD: 5,000,000 VND',
      'com.mbmobile':
          'MBBank: TK 098xxx -250,000VND 16/12/2026. ND: Thanh toan GrabCar. So du: 3,200,000VND',
      'vn.com.techcombank.bb.app':
          'Techcombank: -85,000 VND tai Circle K ngay 16/12/2026. So du: 2,100,000 VND',
    };
    final bankName = BankRegistry.findByPackage(_samplePackage)?.name ?? 'Ngân hàng';
    _sampleBodyCtrl.text = samples[_samplePackage] ??
        '$bankName: Giao dich -150,000 VND tai WinMart ngay 16/12/2026. SD: 4,000,000 VND';
    setState(() {
      _sampleTested = false;
      _sampleResult = null;
    });
  }

  Future<void> _runSampleTest() async {
    final text = _sampleBodyCtrl.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Hãy dán nội dung thông báo mẫu trước')),
      );
      return;
    }
    setState(() => _testingSample = true);
    try {
      final parsed = await ref.read(bankCaptureServiceProvider).testParseSample(
            packageName: _samplePackage,
            title: '',
            body: text,
          );
      if (!mounted) return;
      setState(() {
        _sampleTested = true;
        _sampleResult = parsed;
      });
    } catch (e) {
      debugPrint('Thử nhận diện mẫu lỗi: ${e.runtimeType}');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không kiểm tra được mẫu thông báo')),
        );
      }
    } finally {
      if (mounted) setState(() => _testingSample = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = ref.watch(bankCaptureServiceProvider);
    final isSupported = service.bridge.isSupportedPlatform;

    if (!isSupported) {
      return Scaffold(
        appBar: AppBar(title: const Text('Tự động đọc thông báo ngân hàng')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.android_outlined, size: 56),
                SizedBox(height: 12),
                Text(
                  'Tính năng này chỉ hỗ trợ trên Android',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Tự động đọc thông báo ngân hàng')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final scheme = Theme.of(context).colorScheme;
    final walletsAsync = ref.watch(walletsProvider);
    final activeWallets = (walletsAsync.valueOrNull ?? const <Wallet>[])
        .where((w) => !w.isArchived && w.id != null)
        .toList();

    final priorityBanks = BankRegistry.all.where((b) => b.isPriority).toList();
    final otherBanks = BankRegistry.all.where((b) => !b.isPriority).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Tự động đọc thông báo ngân hàng')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          _PermissionCard(
            granted: _permissionGranted,
            onOpenPermissionSettings: service.bridge.openPermissionSettings,
            onOpenAppDetailsSettings: service.bridge.openAppDetailsSettings,
          ),
          const SizedBox(height: 12),
          Card(
            child: SwitchListTile(
              title: const Text(
                'Bật gợi ý chi tiêu từ thông báo',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'Chỉ đọc thông báo trừ tiền từ các ngân hàng bạn chọn và luôn hỏi ý kiến trước khi thêm.',
              ),
              value: _enabled,
              onChanged: _toggleEnabled,
            ),
          ),
          const SizedBox(height: 16),
          _SectionLabel(
            'Ngân hàng ưu tiên',
            color: scheme.primary,
          ),
          const SizedBox(height: 6),
          ...priorityBanks.map(
            (bank) => _BankConfigTile(
              bank: bank,
              enabled: _allowedPackages.contains(bank.packageName),
              selectedWalletId: _walletMap[bank.packageName],
              wallets: activeWallets,
              onToggle: (checked) =>
                  _toggleBankPackage(bank.packageName, checked),
              onWalletChanged: (wId) =>
                  _setBankWallet(bank.packageName, wId),
            ),
          ),
          const SizedBox(height: 12),
          _SectionLabel(
            'Ngân hàng & ví khác',
            color: scheme.primary,
          ),
          const SizedBox(height: 6),
          ...otherBanks.map(
            (bank) => _BankConfigTile(
              bank: bank,
              enabled: _allowedPackages.contains(bank.packageName),
              selectedWalletId: _walletMap[bank.packageName],
              wallets: activeWallets,
              onToggle: (checked) =>
                  _toggleBankPackage(bank.packageName, checked),
              onWalletChanged: (wId) =>
                  _setBankWallet(bank.packageName, wId),
            ),
          ),
          const SizedBox(height: 16),
          _SampleTesterCard(
            samplePackage: _samplePackage,
            bodyController: _sampleBodyCtrl,
            testing: _testingSample,
            tested: _sampleTested,
            result: _sampleResult,
            onPackageChanged: (pkg) {
              if (pkg == null) return;
              setState(() {
                _samplePackage = pkg;
                _sampleTested = false;
                _sampleResult = null;
              });
            },
            onFillSample: _fillSampleText,
            onRunTest: _runSampleTest,
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  final Color color;
  const _SectionLabel(this.text, {required this.color});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: color,
      ),
    );
  }
}

class _PermissionCard extends StatelessWidget {
  final bool granted;
  final Future<void> Function() onOpenPermissionSettings;
  final Future<void> Function() onOpenAppDetailsSettings;

  const _PermissionCard({
    required this.granted,
    required this.onOpenPermissionSettings,
    required this.onOpenAppDetailsSettings,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final statusColor = granted ? AppColors.income : scheme.error;
    final statusBg = granted
        ? AppColors.income.withValues(alpha: 0.12)
        : scheme.errorContainer;
    final statusFg = granted ? AppColors.income : scheme.onErrorContainer;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  granted
                      ? Icons.verified_user_outlined
                      : Icons.notifications_paused_outlined,
                  color: statusColor,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Quyền truy cập thông báo',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    granted ? 'Đã cấp quyền' : 'Chưa cấp quyền',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: statusFg,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: onOpenPermissionSettings,
                icon: const Icon(Icons.security_outlined),
                label: Text(
                  granted
                      ? 'Mở cài đặt quyền thông báo'
                      : 'Cấp quyền truy cập thông báo',
                ),
              ),
            ),
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: EdgeInsets.zero,
                dense: true,
                title: Text(
                  'Hướng dẫn cho Android 13+ nếu nút bật bị mờ',
                  style: TextStyle(
                    fontSize: 13,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                children: [
                  Text(
                    'Nếu cài đặt bằng file APK trực tiếp, Android có thể chặn quyền truy cập thông báo ("Cài đặt bị hạn chế"). '
                    'Hãy bấm nút bên dưới để mở Thông tin ứng dụng → chọn biểu tượng ⋮ ở góc trên → chọn "Cho phép cài đặt bị hạn chế", sau đó quay lại bật quyền.',
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: onOpenAppDetailsSettings,
                      icon: const Icon(Icons.app_settings_alt_outlined, size: 18),
                      label: const Text('Mở thông tin ứng dụng'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BankConfigTile extends StatelessWidget {
  final BankAppInfo bank;
  final bool enabled;
  final int? selectedWalletId;
  final List<Wallet> wallets;
  final ValueChanged<bool> onToggle;
  final ValueChanged<int?> onWalletChanged;

  const _BankConfigTile({
    required this.bank,
    required this.enabled,
    required this.selectedWalletId,
    required this.wallets,
    required this.onToggle,
    required this.onWalletChanged,
  });

  @override
  Widget build(BuildContext context) {
    final validWalletId =
        selectedWalletId != null && wallets.any((w) => w.id == selectedWalletId)
            ? selectedWalletId
            : null;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Column(
        children: [
          SwitchListTile(
            title: Text(bank.name, style: const TextStyle(fontWeight: FontWeight.w500)),
            subtitle: Text(
              bank.defaultWalletType == WalletTypes.ewallet
                  ? 'Ví điện tử (${bank.code})'
                  : 'Ngân hàng (${bank.code})',
              style: const TextStyle(fontSize: 12),
            ),
            value: enabled,
            onChanged: onToggle,
          ),
          if (enabled && wallets.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: DropdownButtonFormField<int?>(
                key: ValueKey(
                    'bank_wallet_${bank.packageName}_${validWalletId}_${wallets.length}'),
                initialValue: validWalletId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Ví mặc định khi thêm giao dịch',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                items: [
                  const DropdownMenuItem<int?>(
                    value: null,
                    child: Text('Tự động theo loại ví'),
                  ),
                  for (final w in wallets)
                    DropdownMenuItem<int?>(
                      value: w.id,
                      child: Text(w.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: onWalletChanged,
              ),
            ),
        ],
      ),
    );
  }
}

class _SampleTesterCard extends StatelessWidget {
  final String samplePackage;
  final TextEditingController bodyController;
  final bool testing;
  final bool tested;
  final ParsedBankExpense? result;
  final ValueChanged<String?> onPackageChanged;
  final VoidCallback onFillSample;
  final VoidCallback onRunTest;

  const _SampleTesterCard({
    required this.samplePackage,
    required this.bodyController,
    required this.testing,
    required this.tested,
    required this.result,
    required this.onPackageChanged,
    required this.onFillSample,
    required this.onRunTest,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Thử nhận diện mẫu thông báo',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              key: ValueKey('sample_pkg_$samplePackage'),
              initialValue: samplePackage,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Ứng dụng ngân hàng',
                isDense: true,
                border: OutlineInputBorder(),
              ),
              items: [
                for (final b in BankRegistry.all)
                  DropdownMenuItem<String>(
                    value: b.packageName,
                    child: Text(b.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: onPackageChanged,
            ),
            const SizedBox(height: 10),
            TextField(
              controller: bodyController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Nội dung thông báo mẫu',
                hintText: 'Dán nội dung thông báo biến động số dư tại đây...',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: testing ? null : onFillSample,
                  icon: const Icon(Icons.auto_fix_high_outlined, size: 18),
                  label: const Text('Điền mẫu thử'),
                ),
                FilledButton.icon(
                  onPressed: testing ? null : onRunTest,
                  icon: testing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.play_arrow_outlined, size: 18),
                  label: const Text('Kiểm tra'),
                ),
              ],
            ),
            if (tested) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: result != null
                      ? AppColors.income.withValues(alpha: 0.1)
                      : scheme.errorContainer.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: result != null
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Nhận diện thành công (${result!.bankName})',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              color: AppColors.income,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text('Số tiền: ${formatCurrency(result!.amount)}'),
                          Text(
                              'Ngày: ${formatDateFromString(result!.txDate)}'),
                          Text(
                              'Danh mục gợi ý: ${result!.suggestedCategoryName ?? 'Chưa khớp'}'),
                          Text('Ghi chú: ${result!.suggestedNote}'),
                        ],
                      )
                    : Text(
                        'Thông báo này bị bỏ qua: có thể là OTP/quảng cáo, thông báo cộng tiền hoặc chưa tìm thấy số tiền trừ hợp lệ.',
                        style: TextStyle(
                          fontSize: 13,
                          color: scheme.onErrorContainer,
                        ),
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
