import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/recipe.dart';
import '../models/recipe_format_exception.dart';
import 'recipe_repository.dart';

/// Nạp kho món có sẵn từ asset. `seed_version` trong prefs < `seedVersion` của file → đồng bộ lại.
class SeedLoader {
  SeedLoader({
    required this.repository,
    required this.prefs,
    required this.loadAsset,
  });

  static const String assetPath = 'assets/data/seed_recipes_vi.json';
  static const String prefsKey = 'seed_version';

  final RecipeRepository repository;
  final SharedPreferences prefs;
  final Future<String> Function() loadAsset;

  /// Trả về true nếu đã nạp/cập nhật seed lần này.
  Future<bool> run() async {
    final text = await loadAsset();
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      throw const RecipeFormatException(
        'seed',
        'File dữ liệu món có sẵn bị hỏng.',
      );
    }
    if (decoded is! Map) {
      throw const RecipeFormatException(
        'seed',
        'File dữ liệu món có sẵn không đúng định dạng.',
      );
    }
    final version = decoded['seedVersion'];
    if (version is! int) {
      throw const RecipeFormatException(
        'seedVersion',
        'Thiếu số phiên bản dữ liệu món.',
      );
    }
    final current = prefs.getInt(prefsKey) ?? 0;
    if (current >= version) return false;

    final list = decoded['recipes'];
    if (list is! List) {
      throw const RecipeFormatException(
        'recipes',
        'Thiếu danh sách món có sẵn.',
      );
    }
    // Kiểm tra toàn bộ trước khi ghi DB để một món sai không làm hỏng dở kho món.
    final recipes = <Recipe>[];
    for (var i = 0; i < list.length; i++) {
      try {
        recipes.add(Recipe.fromJson(list[i]));
      } on RecipeFormatException catch (e) {
        throw RecipeFormatException('recipes[$i].${e.path}', e.message);
      }
    }
    await repository.syncBuiltin(recipes);
    await prefs.setInt(prefsKey, version);
    return true;
  }
}
