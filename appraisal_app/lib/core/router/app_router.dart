import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/providers.dart';
import '../../features/capture/capture_screen.dart';
import '../../features/capture/category_picker_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/onboarding/onboarding_screen.dart';
import 'app_shell.dart';
import 'placeholder_screen.dart';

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
  static String report(String itemId) => '/item/$itemId/report';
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
                builder: (context, state) => const PlaceholderScreen(
                  title: 'Cài đặt',
                  message: 'Cài đặt API key và model sẽ có ở bước sau.',
                  showAppBar: false,
                ),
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
        builder: (context, state) => const PlaceholderScreen(
          title: 'Đang phân tích',
          message: 'Tiến trình nhận dạng và phân tích.',
        ),
      ),
      GoRoute(
        path: '/item/:itemId',
        builder: (context, state) => const PlaceholderScreen(
          title: 'Hồ sơ chi tiết',
          message: 'Kết quả và dòng thời gian kiểm tra.',
        ),
        routes: [
          GoRoute(
            path: 'chat',
            builder: (context, state) => const PlaceholderScreen(
              title: 'Hỏi đáp',
              message: 'Hỏi thêm về hồ sơ này.',
            ),
          ),
          GoRoute(
            path: 'report',
            builder: (context, state) => const PlaceholderScreen(
              title: 'Báo cáo',
              message: 'Xuất báo cáo PDF.',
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
