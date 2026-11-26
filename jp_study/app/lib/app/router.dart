import 'package:go_router/go_router.dart';

import '../features/exercises/exercise_screen.dart';
import '../features/home/home_screen.dart';
import '../features/learn/detail_screens.dart';
import '../features/learn/flashcard_screen.dart';
import '../features/learn/lesson_list_screen.dart';
import '../features/learn/lesson_screen.dart';
import '../features/pack_manager/drive_screen.dart';
import '../features/pack_manager/pack_manager_screen.dart';
import '../features/settings/settings_screen.dart';

abstract final class Routes {
  static const home = '/';
  static const packs = '/packs';
  static const drive = '/packs/drive';
  static const settings = '/settings';
  static const learn = '/learn';

  static String lesson(String uid) => '/learn/lesson/$uid';
  static String flashcards(String lessonUid) => '/learn/lesson/$lessonUid/flashcards';
  static String vocab(String uid) => '/learn/vocab/$uid';
  static String kanji(String uid) => '/learn/kanji/$uid';
  static String grammar(String uid) => '/learn/grammar/$uid';

  /// [kind] = `grammar` | `lesson`.
  static String exercises(String kind, String uid) => '/learn/exercises/$kind/$uid';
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
    GoRoute(
      path: Routes.learn,
      builder: (_, _) => const LessonListScreen(),
      routes: [
        GoRoute(
          path: 'lesson/:uid',
          builder: (_, s) => LessonScreen(lessonUid: s.pathParameters['uid']!),
          routes: [
            GoRoute(
              path: 'flashcards',
              builder: (_, s) => FlashcardScreen(lessonUid: s.pathParameters['uid']!),
            ),
          ],
        ),
        GoRoute(
          path: 'vocab/:uid',
          builder: (_, s) => VocabDetailScreen(vocabUid: s.pathParameters['uid']!),
        ),
        GoRoute(
          path: 'kanji/:uid',
          builder: (_, s) => KanjiDetailScreen(kanjiUid: s.pathParameters['uid']!),
        ),
        GoRoute(
          path: 'grammar/:uid',
          builder: (_, s) => GrammarDetailScreen(grammarUid: s.pathParameters['uid']!),
        ),
        GoRoute(
          path: 'exercises/:kind/:uid',
          builder: (_, s) => ExerciseScreen(scope: '${s.pathParameters['kind']}:${s.pathParameters['uid']}'),
        ),
      ],
    ),
  ],
);
