import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/providers/data_version_provider.dart';
import 'features/ai/presentation/ai_assistant_screen.dart';
import 'features/ai/presentation/ai_settings_screen.dart';
import 'features/bank_capture/presentation/bank_capture_settings_screen.dart';
import 'features/bank_capture/presentation/pending_bank_tx_screen.dart';
import 'core/providers/finance_providers.dart';
import 'core/theme/app_themes.dart';
import 'core/theme/theme_provider.dart';
import 'core/widgets/app_lock_gate.dart';
import 'features/home/presentation/home_screen.dart';
import 'features/transactions/presentation/transactions_screen.dart';
import 'features/deposits/presentation/deposits_screen.dart';
import 'features/loans/presentation/loans_screen.dart';
import 'features/reports/presentation/reports_screen.dart';
import 'features/calendar/presentation/calendar_screen.dart';
import 'features/settings/presentation/settings_screen.dart';
import 'features/settings/presentation/categories_screen.dart';
import 'features/settings/presentation/banks_screen.dart';
import 'features/settings/presentation/borrowers_screen.dart';
import 'features/settings/presentation/theme_settings_screen.dart';
import 'features/wallets/presentation/wallets_screen.dart';
import 'features/budgets/presentation/budgets_screen.dart';
import 'features/recurring/presentation/recurring_screen.dart';
import 'services/app_update_service.dart';
import 'services/bank_capture/bank_capture_bridge.dart';

class App extends ConsumerWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pref = ref.watch(themePreferenceProvider);
    final preset = getPresetByKey(pref.colorName);

    return MaterialApp(
      title: 'Quản lý Thu Chi',
      debugShowCheckedModeBanner: false,
      themeMode: pref.mode,
      theme: buildAppTheme(preset.seedColor, Brightness.light),
      darkTheme: buildAppTheme(preset.seedColor, Brightness.dark),
      // builder (không phải home) để màn khóa phủ cả các route đang mở.
      builder: (context, child) => AppLockGate(child: child ?? const SizedBox.shrink()),
      home: const MainShell(),
      routes: {
        '/settings': (_) => const SettingsScreen(),
        '/categories': (_) => const CategoriesScreen(),
        '/banks': (_) => const BanksScreen(),
        '/borrowers': (_) => const BorrowersScreen(),
        '/theme': (_) => const ThemeSettingsScreen(),
        '/wallets': (_) => const WalletsScreen(),
        '/budgets': (_) => const BudgetsScreen(),
        '/recurring': (_) => const RecurringScreen(),
        '/ai-settings': (_) => const AiSettingsScreen(),
        '/ai-assistant': (_) => const AiAssistantScreen(),
        '/bank-capture-settings': (_) => const BankCaptureSettingsScreen(),
        '/pending-bank-tx': (_) => const PendingBankTxScreen(),
      },
    );
  }
}

class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key});

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> with WidgetsBindingObserver {
  int _currentIndex = 0;
  bool _collecting = false;
  bool _drainingBank = false;
  int _lastPending = 0;
  StreamSubscription<RawBankNotification>? _bankEventSub;
  StreamSubscription<String>? _bankRouteSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _collectRecurring();
    _initBankCapture();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _checkForUpdatesOnLaunch();
    });
  }

  /// Kiểm tra bản cập nhật nền sau frame đầu để không cản trở khởi động app.
  Future<void> _checkForUpdatesOnLaunch() async {
    try {
      await AppUpdateService.checkAndPrompt(context, manual: false);
    } catch (e) {
      debugPrint('Kiểm tra cập nhật nền lỗi: ${e.runtimeType}');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _bankEventSub?.cancel();
    _bankRouteSub?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _collectRecurring();
      _drainBankQueue();
    }
  }

  Future<void> _initBankCapture() async {
    try {
      final service = ref.read(bankCaptureServiceProvider);
      await service.syncConfigToNative();
      if (!mounted) return;

      _bankEventSub = service.bridge.events.listen(
        _onLiveBankEvent,
        onError: (Object e) {
          debugPrint('Lỗi luồng thông báo ngân hàng: ${e.runtimeType}');
        },
      );
      _bankRouteSub = service.bridge.routeEvents.listen(
        _openRoute,
        onError: (Object e) {
          debugPrint('Lỗi điều hướng từ thông báo: ${e.runtimeType}');
        },
      );

      await _drainBankQueue();
      if (!mounted) return;

      final pendingRoute = await service.bridge.consumePendingRoute();
      if (!mounted) return;
      if (pendingRoute != null) {
        _openRoute(pendingRoute);
      }
    } catch (e) {
      debugPrint('Khởi tạo đọc thông báo ngân hàng lỗi: ${e.runtimeType}');
    }
  }

  Future<void> _drainBankQueue() async {
    if (_drainingBank) return;
    _drainingBank = true;
    try {
      final added = await ref.read(bankCaptureServiceProvider).drainQueue();
      if (!mounted) return;
      if (added > 0) {
        bumpDataVersion(ref);
      }
    } catch (e) {
      debugPrint('Xử lý hàng đợi thông báo ngân hàng lỗi: ${e.runtimeType}');
    } finally {
      _drainingBank = false;
    }
  }

  Future<void> _onLiveBankEvent(RawBankNotification raw) async {
    try {
      final added = await ref
          .read(bankCaptureServiceProvider)
          .processRawNotification(raw);
      if (!mounted) return;
      if (added > 0) {
        bumpDataVersion(ref);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Phát hiện giao dịch ngân hàng mới'),
            action: SnackBarAction(
              label: 'Xem',
              onPressed: () => _openRoute('/pending-bank-tx'),
            ),
          ),
        );
      }
    } catch (e) {
      debugPrint('Xử lý thông báo ngân hàng realtime lỗi: ${e.runtimeType}');
    }
  }

  void _openRoute(String route) {
    if (!mounted) return;
    if (route == '/pending-bank-tx') {
      Navigator.of(context).popUntil((r) => r.isFirst);
      Navigator.of(context).pushNamed('/pending-bank-tx');
    }
  }

  /// Tự tạo giao dịch định kỳ đến hạn (mở app / quay lại app) rồi làm mới màn hình
  /// nếu có thay đổi, kể cả khi số kỳ thủ công chờ xác nhận thay đổi (qua ngày mới).
  Future<void> _collectRecurring() async {
    if (_collecting) return;
    _collecting = true;
    try {
      final result = await recurringService.collectDue(DateTime.now());
      if (!mounted) return;
      final pending = result.pending.length;
      if (result.created > 0 || pending != _lastPending) {
        _lastPending = pending;
        bumpDataVersion(ref);
      }
    } catch (e) {
      debugPrint('Xử lý định kỳ lỗi: ${e.runtimeType}');
    } finally {
      _collecting = false;
    }
  }

  void _onTabSelected(int index) => setState(() => _currentIndex = index);

  static const _screens = [
    HomeScreen(),
    TransactionsScreen(),
    CalendarScreen(),
    DepositsScreen(),
    LoansScreen(),
    ReportsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: _screens,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: _onTabSelected,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Tổng quan',
          ),
          NavigationDestination(
            icon: Icon(Icons.swap_horiz_outlined),
            selectedIcon: Icon(Icons.swap_horiz),
            label: 'Giao dịch',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            selectedIcon: Icon(Icons.calendar_month),
            label: 'Lịch',
          ),
          NavigationDestination(
            icon: Icon(Icons.account_balance_outlined),
            selectedIcon: Icon(Icons.account_balance),
            label: 'Tiền gửi',
          ),
          NavigationDestination(
            icon: Icon(Icons.handshake_outlined),
            selectedIcon: Icon(Icons.handshake),
            label: 'Vay nợ',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined),
            selectedIcon: Icon(Icons.bar_chart),
            label: 'Báo cáo',
          ),
        ],
      ),
    );
  }
}
