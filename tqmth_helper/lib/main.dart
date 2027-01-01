import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app.dart';
import 'data/repositories/seed_loader.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await SeedLoader().ensureSeeded();
  } catch (e) {
    debugPrint('Lỗi nạp dữ liệu khởi tạo: $e');
  }
  runApp(const ProviderScope(child: TqmthHelperApp()));
}
