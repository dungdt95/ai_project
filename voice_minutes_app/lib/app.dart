import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/providers/app_providers.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'models/app_settings.dart';

class VoiceMinutesApp extends ConsumerStatefulWidget {
  const VoiceMinutesApp({super.key, this.initialLocation = '/library'});

  final String initialLocation;

  @override
  ConsumerState<VoiceMinutesApp> createState() => _VoiceMinutesAppState();
}

class _VoiceMinutesAppState extends ConsumerState<VoiceMinutesApp> {
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    _router = createAppRouter(initialLocation: widget.initialLocation);
  }

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themePreference = ref.watch(
      settingsProvider.select(
        (asyncSettings) =>
            asyncSettings.value?.themePreference ?? AppThemePreference.system,
      ),
    );

    return MaterialApp.router(
      title: 'AI Voice Minutes',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themePreference.themeMode,
      routerConfig: _router,
    );
  }
}
