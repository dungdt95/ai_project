import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../core/database/app_database.dart';
import '../core/utils/clock.dart';
import '../core/utils/meal_time.dart';
import '../core/utils/vn_text.dart';
import '../models/recipe.dart';
import '../models/recipe_enums.dart';
import '../models/recipe_format_exception.dart';

/// Bộ lọc cho màn Khám phá / Home.
class RecipeQuery {
  const RecipeQuery({
    this.text = '',
    this.maxMinutes,
    this.difficulty,
    this.source,
    this.favoritesOnly = false,
    this.mealType,
    this.limit,
  });

  final String text;
  final int? maxMinutes;
  final Difficulty? difficulty;
  final RecipeSource? source;
  final bool favoritesOnly;
  final MealType? mealType;
  final int? limit;

  RecipeQuery copyWith({
    String? text,
    Object? maxMinutes = _keep,
    Object? difficulty = _keep,
    Object? source = _keep,
    bool? favoritesOnly,
  }) => RecipeQuery(
    text: text ?? this.text,
    maxMinutes: identical(maxMinutes, _keep)
        ? this.maxMinutes
        : maxMinutes as int?,
    difficulty: identical(difficulty, _keep)
        ? this.difficulty
        : difficulty as Difficulty?,
    source: identical(source, _keep) ? this.source : source as RecipeSource?,
    favoritesOnly: favoritesOnly ?? this.favoritesOnly,
    mealType: mealType,
    limit: limit,
  );

  bool get isEmpty =>
      text.trim().isEmpty &&
      maxMinutes == null &&
      difficulty == null &&
      source == null &&
      !favoritesOnly;

  static const Object _keep = Object();

  @override
  bool operator ==(Object other) =>
      other is RecipeQuery &&
      other.text == text &&
      other.maxMinutes == maxMinutes &&
      other.difficulty == difficulty &&
      other.source == source &&
      other.favoritesOnly == favoritesOnly &&
      other.mealType == mealType &&
      other.limit == limit;

  @override
  int get hashCode => Object.hash(
    text,
    maxMinutes,
    difficulty,
    source,
    favoritesOnly,
    mealType,
    limit,
  );
}

class RecipeRepository {
  RecipeRepository(this._appDb, this._clock);

  final AppDatabase _appDb;
  final Clock _clock;

  Database get _db => _appDb.db;

  static String buildSearchText(Recipe r) => removeDiacritics(
    '${r.title} ${r.ingredients.map((i) => i.name).join(' ')}',
  );

  Map<String, Object?> _toRow(Recipe r, {required int nowMs}) => {
    'id': r.id,
    'source': r.source.code,
    'title': r.title,
    'search_text': buildSearchText(r),
    'category': r.category.code,
    'difficulty': r.difficulty.code,
    'total_minutes': r.totalMinutes,
    'meal_types': r.mealTypes.map((m) => m.code).join(','),
    'data_json': jsonEncode(r.toJson()),
    'created_at_ms': r.createdAtMs == 0 ? nowMs : r.createdAtMs,
    'updated_at_ms': nowMs,
  };

  Recipe _fromRow(Map<String, Object?> row) {
    final raw = row['data_json'];
    if (raw is! String) {
      throw RecipeFormatException(
        row['id']?.toString() ?? '?',
        'Dữ liệu món bị hỏng.',
      );
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      throw RecipeFormatException(
        row['id']?.toString() ?? '?',
        'Dữ liệu món bị hỏng.',
      );
    }
    return Recipe.fromJson(decoded)
        .copyWith(isFavorite: row['is_favorite'] == 1);
  }

  /// Bỏ qua dòng hỏng thay vì làm hỏng cả danh sách.
  List<Recipe> _fromRows(List<Map<String, Object?>> rows) {
    final out = <Recipe>[];
    for (final row in rows) {
      try {
        out.add(_fromRow(row));
      } on RecipeFormatException catch (e) {
        debugPrint('Bỏ qua món hỏng: $e');
      }
    }
    return out;
  }

  Future<List<Recipe>> query(RecipeQuery q) async {
    final where = <String>[];
    final args = <Object?>[];
    for (final token in normalizeSearch(q.text).split(' ')) {
      if (token.isEmpty) continue;
      where.add("search_text LIKE ? ESCAPE '\\'");
      args.add('%${_escapeLike(token)}%');
    }
    if (q.maxMinutes != null) {
      where.add('total_minutes <= ?');
      args.add(q.maxMinutes);
    }
    if (q.difficulty != null) {
      where.add('difficulty = ?');
      args.add(q.difficulty!.code);
    }
    if (q.source != null) {
      where.add('source = ?');
      args.add(q.source!.code);
    }
    if (q.favoritesOnly) where.add('is_favorite = 1');
    if (q.mealType != null) {
      where.add("(',' || meal_types || ',') LIKE ?");
      args.add('%,${q.mealType!.code},%');
    }
    final rows = await _db.query(
      'recipes',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'total_minutes ASC, title ASC',
      limit: q.limit,
    );
    return _fromRows(rows);
  }

  static String _escapeLike(String s) =>
      s.replaceAll('\\', '\\\\').replaceAll('%', '\\%').replaceAll('_', '\\_');

  /// null nếu không có; ném [RecipeFormatException] nếu dữ liệu hỏng.
  Future<Recipe?> getById(String id) async {
    final rows = await _db.query(
      'recipes',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return _fromRow(rows.first);
  }

  Future<int> count() async =>
      Sqflite.firstIntValue(
        await _db.rawQuery('SELECT COUNT(*) FROM recipes'),
      ) ??
      0;

  /// Id mọi món đang yêu thích (kể cả món có sẵn) cho sao lưu.
  Future<List<String>> favoriteIds() async {
    final rows = await _db.query(
      'recipes',
      columns: ['id'],
      where: 'is_favorite = 1',
      orderBy: 'id',
    );
    return [
      for (final r in rows)
        if (r['id'] case final String id) id,
    ];
  }

  Future<void> setFavorite(String id, bool value) async {
    await _db.update(
      'recipes',
      {'is_favorite': value ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Ghi một lần nấu xong vào `cooking_logs`; trả id bản ghi để nhật ký cập nhật vào đó.
  Future<int> logCooked({required String recipeId, required int servings}) {
    return _db.insert('cooking_logs', {
      'recipe_id': recipeId,
      'cooked_at_ms': _clock.nowMs(),
      'servings': servings,
    });
  }

  /// Số lần đã nấu một món (dùng cho thống kê/test).
  Future<int> cookedCount(String recipeId) async =>
      Sqflite.firstIntValue(
        await _db.rawQuery(
          'SELECT COUNT(*) FROM cooking_logs WHERE recipe_id = ?',
          [recipeId],
        ),
      ) ??
      0;

  /// Lưu món người dùng/AI (không ghi đè món builtin cùng id).
  Future<void> save(Recipe recipe) async {
    if (recipe.source == RecipeSource.builtin) {
      throw const RecipeFormatException(
        'source',
        'Không thể lưu món có sẵn như món của người dùng.',
      );
    }
    final row = _toRow(recipe, nowMs: _clock.nowMs());
    await _db.transaction((txn) async {
      final existing = await txn.query(
        'recipes',
        columns: ['source'],
        where: 'id = ?',
        whereArgs: [recipe.id],
        limit: 1,
      );
      if (existing.isEmpty) {
        await txn.insert('recipes', row);
        return;
      }
      if (existing.first['source'] == RecipeSource.builtin.code) {
        throw const RecipeFormatException(
          'id',
          'Mã món trùng với món có sẵn, không thể ghi đè.',
        );
      }
      await txn.update(
        'recipes',
        Map.of(row)
          ..remove('id')
          ..remove('created_at_ms'),
        where: 'id = ?',
        whereArgs: [recipe.id],
      );
    });
  }

  /// Lưu bản nháp thành món mới (không dùng tiền tố draft trong DB): bản import
  /// (`user_custom`) → id `user-<uuid>`; còn lại là món AI soạn → `ai_saved`, id
  /// `ai-<uuid>`. Trả về món đã lưu.
  Future<Recipe> saveDraft(Recipe draft) async {
    final custom = draft.source == RecipeSource.userCustom;
    final saved = draft.copyWith(
      id: '${custom ? 'user' : 'ai'}-${const Uuid().v4()}',
      source: custom ? RecipeSource.userCustom : RecipeSource.aiSaved,
    );
    await save(saved);
    return saved;
  }

  /// Chèn món người dùng nếu id chưa có (sao lưu / khôi phục, trong transaction của
  /// người gọi). Trả false nếu id đã tồn tại (kể cả trùng món có sẵn) → bỏ qua.
  Future<bool> insertIfAbsent(Transaction txn, Recipe recipe) async {
    if (recipe.source == RecipeSource.builtin) return false;
    final existing = await txn.query(
      'recipes',
      columns: ['id'],
      where: 'id = ?',
      whereArgs: [recipe.id],
      limit: 1,
    );
    if (existing.isNotEmpty) return false;
    await txn.insert('recipes', _toRow(recipe, nowMs: _clock.nowMs()));
    return true;
  }

  /// Đồng bộ món builtin từ seed trong 1 transaction: upsert (giữ is_favorite),
  /// xoá builtin không còn trong seed, không đụng ai_saved/user_custom.
  Future<void> syncBuiltin(List<Recipe> seed) async {
    final nowMs = _clock.nowMs();
    await _db.transaction((txn) async {
      final existing = await txn.query('recipes', columns: ['id', 'source']);
      final sourceById = {
        for (final r in existing) r['id'] as String: r['source'] as String,
      };
      for (final recipe in seed) {
        final row = _toRow(
          recipe.copyWith(source: RecipeSource.builtin),
          nowMs: nowMs,
        );
        final current = sourceById[recipe.id];
        if (current == null) {
          await txn.insert('recipes', row);
        } else if (current == RecipeSource.builtin.code) {
          await txn.update(
            'recipes',
            Map.of(row)
              ..remove('id')
              ..remove('created_at_ms'),
            where: 'id = ?',
            whereArgs: [recipe.id],
          );
        } // trùng id với món người dùng: bỏ qua, không ghi đè.
      }
      final keep = seed.map((r) => r.id).toSet();
      for (final entry in sourceById.entries) {
        if (entry.value == RecipeSource.builtin.code &&
            !keep.contains(entry.key)) {
          await txn.delete('recipes', where: 'id = ?', whereArgs: [entry.key]);
        }
      }
    });
  }
}
