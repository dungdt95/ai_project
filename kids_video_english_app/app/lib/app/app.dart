import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'router.dart';
import 'theme.dart';

class KidsVideoEnglishApp extends StatefulWidget {
  const KidsVideoEnglishApp({super.key, this.router});

  /// Cho phép test truyền router riêng.
  final GoRouter? router;

  @override
  State<KidsVideoEnglishApp> createState() => _KidsVideoEnglishAppState();
}

class _KidsVideoEnglishAppState extends State<KidsVideoEnglishApp> {
  late final GoRouter _router = widget.router ?? buildRouter();

  @override
  void dispose() {
    if (widget.router == null) _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Bé Vui Tiếng Anh Video',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      routerConfig: _router,
    );
  }
}
