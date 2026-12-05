import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import 'app.dart';
import 'data/providers.dart';

/// Gốc ứng dụng: giữ kết nối DB và dựng lại toàn bộ ProviderScope khi khôi phục
/// sao lưu thay DB (mọi provider/cache cũ bị bỏ, màn hình quay về Hồ sơ).
class RootApp extends StatefulWidget {
  const RootApp({super.key, required this.database, required this.prefs});

  final Database database;
  final SharedPreferences prefs;

  @override
  State<RootApp> createState() => _RootAppState();
}

class _RootAppState extends State<RootApp> {
  late Database _db = widget.database;
  int _generation = 0;

  void _swap(Database db) => setState(() {
    _db = db;
    _generation++;
  });

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      key: ValueKey(_generation),
      overrides: [
        databaseProvider.overrideWithValue(_db),
        sharedPreferencesProvider.overrideWithValue(widget.prefs),
        databaseSwapperProvider.overrideWithValue(_swap),
      ],
      child: const GiamDinhApp(),
    );
  }
}
