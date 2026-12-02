import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'providers.dart';
import 'router.dart';
import 'theme.dart';

class JpStudyApp extends ConsumerStatefulWidget {
  const JpStudyApp({super.key});

  @override
  ConsumerState<JpStudyApp> createState() => _JpStudyAppState();
}

class _JpStudyAppState extends ConsumerState<JpStudyApp> {
  // Giữ một GoRouter duy nhất cho vòng đời app (không dựng lại khi theme đổi).
  late final GoRouter _router = buildRouter();

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mode = ref.watch(settingsProvider.select((s) => s.themeMode));
    return MaterialApp.router(
      title: 'JP Study',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: mode,
      routerConfig: _router,
    );
  }
}
