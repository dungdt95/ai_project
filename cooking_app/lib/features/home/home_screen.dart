import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/utils/meal_time.dart';
import '../../data/providers.dart';
import '../../data/recipe_repository.dart';
import '../../models/recipe.dart';
import '../../services/app_update_service.dart';
import '../journal/journal_cards.dart';
import '../learn/next_lesson_card.dart';
import '../pantry/pantry_home_cards.dart';
import '../recipes/recipe_card.dart';
import '../shared_states.dart';
import '../stats/streak_card.dart';

const _quickQuery = RecipeQuery(maxMinutes: 20, limit: 10);
const _favoriteQuery = RecipeQuery(favoritesOnly: true, limit: 10);

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      AppUpdateService.checkAndPrompt(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final meal = mealForHour(ref.watch(clockProvider).now().hour);
    final mealQuery = RecipeQuery(mealType: meal, limit: 10);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Bếp Nhà AI'),
        actions: [
          IconButton(
            tooltip: 'Cài đặt',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push('/settings'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              'Hôm nay nấu gì cho ${meal.label}?',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const _ResumeCard(),
          const CookedThisWeekCard(),
          const StreakCard(),
          const NextLessonCard(),
          const _ScanCard(),
          const PantryHomeCards(),
          _Section(
            title: 'Gợi ý cho ${meal.label}',
            query: mealQuery,
            emptyMessage: 'Chưa có món phù hợp.',
          ),
          const _Section(
            title: 'Món nhanh (≤ 20 phút)',
            query: _quickQuery,
            emptyMessage: 'Chưa có món nhanh.',
          ),
          const _Section(
            title: 'Món yêu thích',
            query: _favoriteQuery,
            emptyMessage:
                'Chưa có món yêu thích.\nBấm ♥ ở món bạn thích để lưu ở đây.',
          ),
        ],
      ),
    );
  }
}

class _ScanCard extends StatelessWidget {
  const _ScanCard();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
    child: Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: const Icon(Icons.photo_camera, size: 36),
        title: const Text('Hôm nay có gì trong tủ lạnh?'),
        subtitle: const Text('Chụp ảnh nguyên liệu, AI gợi ý món cho bạn'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.push('/scan'),
      ),
    ),
  );
}

class _ResumeCard extends ConsumerWidget {
  const _ResumeCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final resume = ref.watch(resumeCookingProvider).value;
    if (resume == null) return const SizedBox.shrink();
    final Recipe recipe = resume.recipe;
    final step = resume.session.stepIndex.clamp(0, recipe.steps.length - 1) + 1;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Card(
        color: Theme.of(context).colorScheme.primaryContainer,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 8,
          ),
          leading: const Icon(Icons.play_circle_fill, size: 40),
          title: const Text('Tiếp tục nấu'),
          subtitle: Text('${recipe.title} · bước $step/${recipe.steps.length}'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push(
            '/cook/${recipe.id}?servings=${resume.session.servings}&resume=1',
          ),
        ),
      ),
    );
  }
}

class _Section extends ConsumerWidget {
  const _Section({
    required this.title,
    required this.query,
    required this.emptyMessage,
  });

  final String title;
  final RecipeQuery query;
  final String emptyMessage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final result = ref.watch(recipeListProvider(query));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        result.when(
          loading: () => const SizedBox(height: 160, child: LoadingView()),
          error: (e, _) => SizedBox(
            height: 160,
            child: ErrorView(
              message: 'Không tải được danh sách món.',
              onRetry: () => ref.invalidate(recipeListProvider(query)),
            ),
          ),
          data: (recipes) {
            if (recipes.isEmpty) {
              return Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Text(
                  emptyMessage,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              );
            }
            return SizedBox(
              height: 190,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: recipes.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (_, i) =>
                    RecipeCard(recipe: recipes[i], compact: true),
              ),
            );
          },
        ),
      ],
    );
  }
}
