import 'package:go_router/go_router.dart';

import '../data/exam/exam_data.dart';
import '../data/quiz/quiz_generator.dart';
import 'study_providers.dart' show MistakeEntry;
import '../data/srs/review_service.dart';

import '../features/achievements/achievements_screen.dart';
import '../features/chat/ai_sensei_settings_screen.dart';
import '../features/chat/chat_list_screen.dart';
import '../features/chat/chat_mode_screen.dart';
import '../features/chat/chat_screen.dart';
import '../features/chat/kaiwa_scenarios_screen.dart';
import '../features/commute/commute_screen.dart';
import '../features/exam/exam_detail_screen.dart';
import '../features/exam/exam_list_screen.dart';
import '../features/exam/exam_result_screen.dart';
import '../features/exam/exam_room_screen.dart';
import '../features/exercises/exercise_screen.dart';
import '../features/games/boss_screen.dart';
import '../features/games/conj_blitz_screen.dart';
import '../features/games/kanji_wall_screen.dart';
import '../features/games/speed_match_screen.dart';
import '../features/home/home_screen.dart';
import '../features/backup/backup_screen.dart';
import '../features/learn/detail_screens.dart';
import '../features/learn/grammar/grammar_detail_screen.dart';
import '../features/learn/flashcard_screen.dart';
import '../features/learn/lesson_list_screen.dart';
import '../features/learn/lesson_screen.dart';
import '../features/mistakes/mistake_bank_screen.dart';
import '../features/notes/notes_screen.dart';
import '../features/pack_manager/drive_screen.dart';
import '../features/pack_manager/pack_manager_screen.dart';
import '../features/quiz/quiz_screens.dart';
import '../features/review/review_hub_screen.dart';
import '../features/review/review_session_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/stats/stats_screen.dart';

abstract final class Routes {
  static const home = '/';
  static const packs = '/packs';
  static const drive = '/packs/drive';
  static const settings = '/settings';
  static const learn = '/learn';
  static const review = '/review';
  static const cram = '/review/cram';
  static const quiz = '/quiz';
  static const quizPlay = '/quiz/play';
  static const mistakes = '/mistakes';
  static const mistakeRetry = '/mistakes/retry';
  static const exam = '/exam';
  static const notes = '/notes';
  static const stats = '/stats';
  static const backup = '/backup';
  static const speedMatch = '/games/speed-match';
  static const conjBlitz = '/games/conj-blitz';
  static const commute = '/commute';
  static const achievements = '/achievements';
  static const chat = '/chat';
  static const chatModes = '/chat/modes';
  static const kaiwaScenarios = '/chat/kaiwa';
  static const aiSettings = '/settings/ai';

  static String chatSession(int id) => '/chat/session/$id';

  /// Bức tường Kanji; [packId] = chọn sẵn một gói.
  static String kanjiWall({String? packId}) =>
      Uri(path: '/games/kanji-wall', queryParameters: {'pack': ?packId}).toString();

  /// Đấu Boss của cụm [index] (bắt đầu từ 1) trong gói [packId].
  static String boss(String packId, int index) => '/games/boss/${Uri.encodeComponent(packId)}/$index';

  static String examDetail(String uid) => '/exam/$uid';
  static String examResult(int attemptId) => '/exam/result/$attemptId';

  /// Phòng thi; [resume] = tiếp tục phiên đang làm dở (chế độ lấy từ nháp).
  static String examRoom(String uid, ExamMode mode, {bool resume = false}) =>
      Uri(path: '/exam/$uid/room', queryParameters: {'mode': mode.dbValue, if (resume) 'resume': '1'}).toString();

  /// Phiên ôn: hằng ngày (lọc theo [filter]) hoặc Cram theo [packId]/[lessonUid].
  static String reviewSession({
    ReviewTypeFilter filter = ReviewTypeFilter.all,
    bool cram = false,
    bool quick = false,
    String? packId,
    String? lessonUid,
  }) => Uri(
    path: '/review/session',
    queryParameters: {
      if (filter != ReviewTypeFilter.all) 'type': filter.name,
      if (cram) 'cram': '1',
      if (quick) 'quick': '1',
      'pack': ?packId,
      'lesson': ?lessonUid,
    },
  ).toString();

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
    GoRoute(
      path: Routes.settings,
      builder: (_, _) => const SettingsScreen(),
      routes: [GoRoute(path: 'ai', builder: (_, _) => const AiSenseiSettingsScreen())],
    ),
    GoRoute(
      path: Routes.chat,
      builder: (_, _) => const ChatListScreen(),
      routes: [
        GoRoute(path: 'modes', builder: (_, _) => const ChatModeScreen()),
        GoRoute(path: 'kaiwa', builder: (_, _) => const KaiwaScenariosScreen()),
        GoRoute(
          path: 'session/:id',
          builder: (_, s) => ChatScreen(sessionId: int.tryParse(s.pathParameters['id'] ?? '') ?? -1),
        ),
      ],
    ),
    GoRoute(path: Routes.notes, builder: (_, _) => const NotesScreen()),
    GoRoute(path: Routes.stats, builder: (_, _) => const StatsScreen()),
    GoRoute(path: Routes.backup, builder: (_, _) => const BackupScreen()),
    GoRoute(path: Routes.commute, builder: (_, _) => const CommuteScreen()),
    GoRoute(path: Routes.achievements, builder: (_, _) => const AchievementsScreen()),
    GoRoute(
      path: '/games/kanji-wall',
      builder: (_, s) => KanjiWallScreen(initialPackId: s.uri.queryParameters['pack']),
    ),
    GoRoute(path: Routes.speedMatch, builder: (_, _) => const SpeedMatchScreen()),
    GoRoute(path: Routes.conjBlitz, builder: (_, _) => const ConjBlitzScreen()),
    GoRoute(
      path: '/games/boss/:pack/:index',
      builder: (_, s) =>
          BossScreen(packId: s.pathParameters['pack']!, index: int.tryParse(s.pathParameters['index'] ?? '') ?? 0),
    ),
    GoRoute(
      path: Routes.review,
      builder: (_, _) => const ReviewHubScreen(),
      routes: [
        GoRoute(path: 'cram', builder: (_, _) => const CramPickerScreen()),
        GoRoute(
          path: 'session',
          builder: (_, s) {
            final q = s.uri.queryParameters;
            return ReviewSessionScreen(
              filter: ReviewTypeFilter.values.firstWhere(
                (f) => f.name == q['type'],
                orElse: () => ReviewTypeFilter.all,
              ),
              cram: q['cram'] == '1',
              quick: q['quick'] == '1',
              packId: q['pack'],
              lessonUid: q['lesson'],
            );
          },
        ),
      ],
    ),
    GoRoute(
      path: Routes.quiz,
      builder: (_, _) => const QuizSetupScreen(),
      routes: [
        GoRoute(
          path: 'play',
          builder: (_, s) => QuizPlayScreen(quiz: s.extra as QuizBuild?),
        ),
      ],
    ),
    GoRoute(
      path: Routes.mistakes,
      builder: (_, _) => const MistakeBankScreen(),
      routes: [
        GoRoute(
          path: 'retry',
          builder: (_, s) => MistakeRetryScreen(entries: (s.extra as List<MistakeEntry>?) ?? const []),
        ),
      ],
    ),
    GoRoute(
      path: Routes.exam,
      builder: (_, _) => const ExamListScreen(),
      routes: [
        GoRoute(
          path: 'result/:id',
          builder: (_, s) => ExamResultScreen(attemptId: int.tryParse(s.pathParameters['id'] ?? '') ?? -1),
        ),
        GoRoute(
          path: ':uid',
          builder: (_, s) => ExamDetailScreen(examUid: s.pathParameters['uid']!),
          routes: [
            GoRoute(
              path: 'room',
              builder: (_, s) => ExamRoomScreen(
                examUid: s.pathParameters['uid']!,
                mode: ExamMode.parse(s.uri.queryParameters['mode']),
                resume: s.uri.queryParameters['resume'] == '1',
              ),
            ),
          ],
        ),
      ],
    ),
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
