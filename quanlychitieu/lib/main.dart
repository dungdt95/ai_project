import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'services/notification_service.dart';
import 'services/reminder_scheduler.dart';
import 'data/repositories/loan_repository.dart';
import 'app.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await NotificationService.init();
  await NotificationService.requestPermission();
  await LoanRepository().checkAndMarkOverdue();
  runApp(const ProviderScope(child: App()));
  // Không chặn khởi động: lên lịch lại thông báo theo dữ liệu hiện tại.
  unawaited(ReminderScheduler.rescheduleAll());
}
