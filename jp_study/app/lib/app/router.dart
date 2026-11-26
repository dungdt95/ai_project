import 'package:go_router/go_router.dart';

import '../features/home/home_screen.dart';
import '../features/pack_manager/drive_screen.dart';
import '../features/pack_manager/pack_manager_screen.dart';
import '../features/settings/settings_screen.dart';

abstract final class Routes {
  static const home = '/';
  static const packs = '/packs';
  static const drive = '/packs/drive';
  static const settings = '/settings';
}

GoRouter buildRouter() => GoRouter(
      initialLocation: Routes.home,
      routes: [
        GoRoute(path: Routes.home, builder: (_, _) => const HomeScreen()),
        GoRoute(
          path: Routes.packs,
          builder: (_, _) => const PackManagerScreen(),
          routes: [GoRoute(path: 'drive', builder: (_, _) => const DriveScreen())],
        ),
        GoRoute(path: Routes.settings, builder: (_, _) => const SettingsScreen()),
      ],
    );
