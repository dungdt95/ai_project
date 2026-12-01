import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'config/app_theme.dart';
import 'config/constants.dart';
import 'database/database_helper.dart';
import 'database/seed_data.dart';
import 'providers/app_state.dart';
import 'screens/main_shell.dart';
import 'services/notification_service.dart';
import 'widgets/app_lock_gate.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('vi_VN');

  final db = await DatabaseHelper.instance.db;
  await SeedData.seedIfEmpty(db);

  runApp(const RentalApp());
}

class RentalApp extends StatelessWidget {
  const RentalApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppState()..loadAll()),
        Provider<ReminderService>(
          create: (ctx) => ReminderService(
            settings: ctx.read<AppState>().settingsRepo,
            scheduler: LocalNotificationScheduler(),
          ),
        ),
      ],
      child: MaterialApp(
        title: AppConstants.appName,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        locale: const Locale('vi', 'VN'),
        supportedLocales: const [Locale('vi', 'VN'), Locale('en', 'US')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        // Khóa app: mặc định tắt (công tắc trong Cài đặt), tắt thì không làm gì.
        builder: (context, child) =>
            AppLockGate(child: child ?? const SizedBox.shrink()),
        home: const MainShell(),
      ),
    );
  }
}
