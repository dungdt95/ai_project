import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/app_env.dart';
import 'app/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final env = await AppEnv.open();
  runApp(ProviderScope(
    overrides: [appEnvProvider.overrideWithValue(env)],
    child: const JpStudyApp(),
  ));
}
