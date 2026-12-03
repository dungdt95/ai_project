import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';

class BepNhaApp extends ConsumerStatefulWidget {
  const BepNhaApp({super.key});

  @override
  ConsumerState<BepNhaApp> createState() => _BepNhaAppState();
}

class _BepNhaAppState extends ConsumerState<BepNhaApp> {
  late final GoRouter _router = buildRouter();

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Bếp Nhà AI',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      routerConfig: _router,
    );
  }
}
