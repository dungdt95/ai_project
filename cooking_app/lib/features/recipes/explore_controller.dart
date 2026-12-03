import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/recipe_repository.dart';

class ExploreQueryController extends Notifier<RecipeQuery> {
  @override
  RecipeQuery build() => const RecipeQuery();

  void update(RecipeQuery Function(RecipeQuery) change) =>
      state = change(state);
}

final exploreQueryProvider =
    NotifierProvider<ExploreQueryController, RecipeQuery>(
      ExploreQueryController.new,
    );
