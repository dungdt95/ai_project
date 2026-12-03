import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/services/web_page_fetcher.dart';
import 'providers.dart';
import 'recipe_import_service.dart';

/// Test override bằng bản giả (không dùng mạng thật).
final webPageFetcherProvider = Provider<WebPageFetcher>(
  (ref) => DioWebPageFetcher(),
);

final recipeImportServiceProvider = Provider<RecipeImportService>(
  (ref) => RecipeImportService(
    ai: ref.watch(recipeAiServiceProvider),
    fetcher: ref.watch(webPageFetcherProvider),
  ),
);
