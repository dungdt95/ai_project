import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/providers.dart';
import '../../features/analysis/run_screen.dart';
import '../../features/capture/capture_screen.dart';
import '../../features/chat/chat_screen.dart';
import '../../features/capture/category_picker_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/item/item_screen.dart';
import '../../features/onboarding/onboarding_screen.dart';
import '../../features/report/report_screen.dart';
import '../../features/settings/settings_screen.dart';
import 'app_shell.dart';

/// Đường dẫn tập trung để các màn sau dùng lại, tránh gõ chuỗi rải rác.
class AppRoutes {
  const AppRoutes._();

  static const home = '/';
  static const settings = '/settings';
  static const onboarding = '/onboarding';
  static const newCategory = '/new/category';
  static String capture(String checkId) => '/check/$checkId/capture';
  static String run(String checkId) => '/check/$checkId/run';
  static String item(String itemId) => '/item/$itemId';
  static String chat(String itemId) => '/item/$itemId/chat';
  static String report(String itemId, {String? checkId}) => checkId == null
      ? '/item/$itemId/report'
      : '/item/$itemId/report?check=${Uri.encodeQueryComponent(checkId)}';
}

/// [isOnboarded] báo đã bấm "Tôi hiểu" chưa; chưa thì mọi đường dẫn chuyển sang /onboarding.
GoRouter buildRouter({
  String initialLocation = AppRoutes.home,
  bool Function() isOnboarded = _alwaysOnboarded,
}) {
  return GoRouter(
    initialLocation: initialLocation,
    redirect: (context, state) {
      final atOnboarding = state.matchedLocation == AppRoutes.onboarding;
      if (!isOnboarded() && !atOnboarding) return AppRoutes.onboarding;
      return null;
    },
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.home,
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.settings,
                builder: (context, state) => const SettingsScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.onboarding,
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: AppRoutes.newCategory,
        builder: (context, state) => const CategoryPickerScreen(),
      ),
      GoRoute(
        path: '/check/:checkId/capture',
        builder: (context, state) =>
            CaptureScreen(checkId: state.pathParameters['checkId'] ?? ''),
      ),
      GoRoute(
        path: '/check/:checkId/run',
        builder: (context, state) =>
            RunScreen(checkId: state.pathParameters['checkId'] ?? ''),
      ),
      GoRoute(
        path: '/item/:itemId',
        builder: (context, state) =>
            ItemScreen(itemId: state.pathParameters['itemId'] ?? ''),
        routes: [
          GoRoute(
            path: 'chat',
            builder: (context, state) =>
                ChatScreen(itemId: state.pathParameters['itemId'] ?? ''),
          ),
          GoRoute(
            path: 'report',
            builder: (context, state) => ReportScreen(
              itemId: state.pathParameters['itemId'] ?? '',
              initialCheckId: state.uri.queryParameters['check'],
            ),
          ),
        ],
      ),
    ],
  );
}

bool _alwaysOnboarded() => true;

/// Provider để test thay router. Cờ onboarding đọc lúc điều hướng nên không cần dựng lại router.
final routerProvider = Provider<GoRouter>((ref) {
  final router = buildRouter(
    isOnboarded: () => ref.read(onboardingAcceptedProvider),
  );
  ref.onDispose(router.dispose);
  return router;
});
