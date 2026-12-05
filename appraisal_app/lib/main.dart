import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import 'core/database/app_database.dart';
import 'data/backup_service.dart';
import 'root_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    // Lần khôi phục trước bị ngắt giữa chừng → trả dữ liệu về bản cũ trước khi mở DB.
    await BackupService.recoverInterrupted(
      dbPath: p.join(await getDatabasesPath(), AppDatabase.fileName),
      support: await getApplicationSupportDirectory(),
    );
    final db = await AppDatabase.open();
    final prefs = await SharedPreferences.getInstance();
    runApp(RootApp(database: db, prefs: prefs));
  } on Object catch (e) {
    debugPrint('Không khởi động được dữ liệu: $e');
    runApp(const _StartupError());
  }
}

class _StartupError extends StatelessWidget {
  const _StartupError();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, size: 48),
                const SizedBox(height: 12),
                const Text(
                  'Không mở được dữ liệu của ứng dụng. Hãy đóng và mở lại ứng dụng.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton(onPressed: main, child: const Text('Thử lại')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
