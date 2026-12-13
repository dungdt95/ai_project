import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/providers/data_version_provider.dart';
import 'features/ai/presentation/ai_assistant_screen.dart';
import 'features/ai/presentation/ai_settings_screen.dart';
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
  int _lastPending = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _collectRecurring();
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
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _collectRecurring();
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
