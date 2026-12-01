import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/app_state.dart';
import '../services/notification_service.dart';
import 'home/home_screen.dart';
import 'invoices/invoices_screen.dart';
import 'reports/reports_screen.dart';
import 'rooms/rooms_screen.dart';
import 'settings/settings_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;
  int _lastDataVersion = -1;
  Timer? _reminderTimer;

  final _pages = const [
    HomeScreen(),
    RoomsScreen(),
    InvoicesScreen(),
    ReportsScreen(),
    SettingsScreen(),
  ];

  @override
  void dispose() {
    _reminderTimer?.cancel();
    super.dispose();
  }

  /// Lên lịch nhắc lại khi mở app / dữ liệu đổi (chờ 3s gộp các thay đổi liên tiếp).
  /// Công tắc nhắc tắt -> không làm gì; lỗi bị nuốt trong ReminderService.
  void _scheduleReminders() {
    _reminderTimer?.cancel();
    _reminderTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      context.read<ReminderService>().reschedule(skipIfDisabled: true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final version = context.select<AppState, int>((a) => a.dataVersion);
    if (version != _lastDataVersion) {
      _lastDataVersion = version;
      _scheduleReminders();
    }
    return Scaffold(
      body: IndexedStack(index: _index, children: _pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.dashboard_outlined),
              selectedIcon: Icon(Icons.dashboard),
              label: 'Trang chủ'),
          NavigationDestination(
              icon: Icon(Icons.meeting_room_outlined),
              selectedIcon: Icon(Icons.meeting_room),
              label: 'Phòng'),
          NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long),
              label: 'Hóa đơn'),
          NavigationDestination(
              icon: Icon(Icons.bar_chart_outlined),
              selectedIcon: Icon(Icons.bar_chart),
              label: 'Báo cáo'),
          NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings),
              label: 'Cài đặt'),
        ],
      ),
    );
  }
}
