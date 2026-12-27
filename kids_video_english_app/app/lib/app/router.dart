import 'package:go_router/go_router.dart';

import '../features/game_quiz/game_session_screen.dart';
import '../features/game_quiz/result_args.dart';
import '../features/game_quiz/result_celebrate_screen.dart';
import '../features/home/home_screen.dart';
import '../features/parent_zone/parent_zone_screen.dart';
import '../features/topic_hub/topic_hub_screen.dart';
import '../features/video_player/topic_video_screen.dart';

/// Danh sách route (các route "chờ" sẽ được thay ở milestone sau):
/// `/`, `/topic/:id`, `/topic/:id/video`, `/topic/:id/play?game=<GameType.name>`,
/// `/topic/:id/result`, `/parent`.
GoRouter buildRouter({String initialLocation = '/'}) {
  return GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(path: '/', builder: (_, _) => const HomeScreen()),
      GoRoute(
        path: '/topic/:id',
        builder: (_, state) =>
            TopicHubScreen(topicId: state.pathParameters['id'] ?? ''),
        routes: [
          GoRoute(
            path: 'video',
            builder: (_, state) =>
                TopicVideoScreen(topicId: state.pathParameters['id'] ?? ''),
          ),
          GoRoute(
            path: 'play',
            builder: (_, state) => GameSessionScreen(
              topicId: state.pathParameters['id'] ?? '',
              gameParam: state.uri.queryParameters['game'],
            ),
          ),
          GoRoute(
            path: 'result',
            builder: (_, state) {
              final extra = state.extra;
              return ResultCelebrateScreen(
                topicId: state.pathParameters['id'] ?? '',
                args: extra is ResultArgs ? extra : null,
                gameParam: state.uri.queryParameters['game'],
              );
            },
          ),
        ],
      ),
      GoRoute(path: '/parent', builder: (_, _) => const ParentZoneScreen()),
    ],
  );
}
