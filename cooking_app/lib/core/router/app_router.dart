import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/cooking_mode/cooking_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/backup/backup_screen.dart';
import '../../features/import_recipe/import_screen.dart';
import '../../features/journal/journal_detail_screen.dart';
import '../../features/journal/journal_screen.dart';
import '../../features/learn/skill_detail_screen.dart';
import '../../features/pantry/pantry_screen.dart';
import '../../features/plan/plan_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../../features/recipes/explore_screen.dart';
import '../../features/recipes/recipe_detail_screen.dart';
import '../../features/scan_ai/scan_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/stats/stats_screen.dart';
import '../../features/tips/tip_detail_screen.dart';
import '../../features/shell/app_shell.dart';

final GlobalKey<NavigatorState> _rootKey = GlobalKey<NavigatorState>(
  debugLabel: 'root',
);

GoRouter buildRouter() => GoRouter(
  navigatorKey: _rootKey,
  initialLocation: '/',
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => AppShell(shell: shell),
      branches: [
        StatefulShellBranch(
          routes: [GoRoute(path: '/', builder: (_, _) => const HomeScreen())],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/recipes',
              builder: (_, state) => ExploreScreen(
                initialTab: ExploreScreen.tabIndexFor(
                  state.uri.queryParameters['tab'],
                ),
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/plan', builder: (_, _) => const PlanScreen()),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/pantry', builder: (_, _) => const PantryScreen()),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/profile', builder: (_, _) => const ProfileScreen()),
          ],
        ),
      ],
    ),
    GoRoute(
      path: '/scan',
      parentNavigatorKey: _rootKey,
      builder: (_, _) => const ScanScreen(),
    ),
    GoRoute(
      path: '/recipes/:id',
      parentNavigatorKey: _rootKey,
      builder: (_, state) => RecipeDetailScreen(
        recipeId: state.pathParameters['id'] ?? '',
        initialServings: int.tryParse(
          state.uri.queryParameters['servings'] ?? '',
        ),
      ),
    ),
    GoRoute(
      path: '/cook/:id',
      parentNavigatorKey: _rootKey,
      builder: (_, state) => CookingScreen(
        recipeId: state.pathParameters['id'] ?? '',
        servings: int.tryParse(state.uri.queryParameters['servings'] ?? ''),
        resume: state.uri.queryParameters['resume'] == '1',
      ),
    ),
    GoRoute(
      path: '/learn/:skillId',
      parentNavigatorKey: _rootKey,
      builder: (_, state) =>
          SkillDetailScreen(skillId: state.pathParameters['skillId'] ?? ''),
    ),
    GoRoute(
      path: '/tips/:id',
      parentNavigatorKey: _rootKey,
      builder: (_, state) =>
          TipDetailScreen(tipId: state.pathParameters['id'] ?? ''),
    ),
    GoRoute(
      path: '/stats',
      parentNavigatorKey: _rootKey,
      builder: (_, _) => const StatsScreen(),
    ),
    GoRoute(
      path: '/journal',
      parentNavigatorKey: _rootKey,
      builder: (_, _) => const JournalScreen(),
    ),
    GoRoute(
      path: '/journal/:id',
      parentNavigatorKey: _rootKey,
      builder: (_, state) => JournalDetailScreen(
        entryId: int.tryParse(state.pathParameters['id'] ?? '') ?? -1,
      ),
    ),
    GoRoute(
      path: '/import',
      parentNavigatorKey: _rootKey,
      builder: (_, _) => const ImportScreen(),
    ),
    GoRoute(
      path: '/backup',
      parentNavigatorKey: _rootKey,
      builder: (_, _) => const BackupScreen(),
    ),
    GoRoute(
      path: '/settings',
      parentNavigatorKey: _rootKey,
      builder: (_, _) => const SettingsScreen(),
    ),
  ],
);
