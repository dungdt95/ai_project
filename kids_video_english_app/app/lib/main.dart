import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await initHive();
  runApp(
    // Tắt tự thử lại của Riverpod để lỗi hiện ngay và dùng nút "Thử lại".
    ProviderScope(retry: (_, _) => null, child: const KidsVideoEnglishApp()),
  );
}
