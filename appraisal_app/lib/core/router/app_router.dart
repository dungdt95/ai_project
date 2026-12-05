import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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

GoRouter buildRouter({String initialLocation = AppRoutes.home}) {
  return GoRouter(
    initialLocation: initialLocation,
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.home,
                builder: (context, state) => const PlaceholderScreen(
                  title: 'Hồ sơ',
                  message: 'Danh sách hồ sơ sẽ có ở bước sau.',
                  showAppBar: false,
                ),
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
        builder: (context, state) => const PlaceholderScreen(
          title: 'Chào mừng',
          message: 'Màn giới thiệu sẽ có ở bước sau.',
        ),
      ),
      GoRoute(
        path: AppRoutes.newCategory,
        builder: (context, state) => const PlaceholderScreen(
          title: 'Chọn danh mục',
          message: 'Chọn Cây cảnh, Động vật, Quần áo hoặc Khác.',
        ),
      ),
      GoRoute(
        path: '/check/:checkId/capture',
        builder: (context, state) => const PlaceholderScreen(
          title: 'Chụp ảnh',
          message: 'Chụp ảnh và trả lời câu hỏi ngữ cảnh.',
        ),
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

/// Provider để test thay router (ví dụ đổi vị trí ban đầu).
final routerProvider = Provider<GoRouter>((ref) => buildRouter());
