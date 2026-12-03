import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/gemini_client.dart';
import '../../core/services/image_service.dart';
import '../../data/providers.dart';
import '../../data/recipe_ai_service.dart';
import '../../models/family_profile.dart';
import '../../models/recipe.dart';
import '../../models/scan_result.dart';

enum ScanPhase { idle, analyzing, review, generating }

class ScanState {
  const ScanState({
    this.phase = ScanPhase.idle,
    this.ingredients = const [],
    this.suggestions = const [],
    this.options = const {},
    this.servings,
    this.error,
    this.needKey = false,
  });

  final ScanPhase phase;
  final List<String> ingredients;
  final List<DishSuggestion> suggestions;
  final Set<QuickOption> options;

  /// null = dùng mặc định trong hồ sơ.
  final int? servings;
  final String? error;
  final bool needKey;

  bool get busy =>
      phase == ScanPhase.analyzing || phase == ScanPhase.generating;

  ScanState copyWith({
    ScanPhase? phase,
    List<String>? ingredients,
    List<DishSuggestion>? suggestions,
    Set<QuickOption>? options,
    int? servings,
    Object? error = _keep,
    bool? needKey,
  }) => ScanState(
    phase: phase ?? this.phase,
    ingredients: ingredients ?? this.ingredients,
    suggestions: suggestions ?? this.suggestions,
    options: options ?? this.options,
    servings: servings ?? this.servings,
    error: identical(error, _keep) ? this.error : error as String?,
    needKey: needKey ?? this.needKey,
  );

  static const Object _keep = Object();
}

/// Luồng Quét AI (PLAN §4.4). Ảnh chỉ gửi ở lần nhận diện; "Gợi ý lại" chỉ gửi text.
class ScanController extends Notifier<ScanState> {
  @override
  ScanState build() => const ScanState();

  RecipeAiService get _ai => ref.read(recipeAiServiceProvider);
  FamilyProfile get _profile => ref.read(familyProfileProvider);

  int get servings => state.servings ?? _profile.defaultServings;

  void reset() => state = const ScanState();

  Future<void> pickAndAnalyze(ImageSourceKind source) async {
    if (state.busy) return;
    final images = await ref
        .read(imageServiceProvider)
        .pick(source, maxCount: ImageService.maxImages);
    if (images.isEmpty) return;
    await _analyze(images: images);
  }

  /// Bắt đầu chỉ bằng nguyên liệu gõ tay (không ảnh).
  Future<void> startFromText(List<String> ingredients) async {
    if (state.busy || ingredients.isEmpty) return;
    state = state.copyWith(ingredients: ingredients);
    await _analyze();
  }

  /// "Gợi ý lại": chỉ gửi danh sách chips, không gửi lại ảnh.
  Future<void> resuggest() => _analyze();

  Future<void> _analyze({List<Uint8List> images = const []}) async {
    state = state.copyWith(
      phase: ScanPhase.analyzing,
      error: null,
      needKey: false,
    );
    try {
      final result = await _ai.analyzeIngredients(
        images: images,
        ingredients: state.ingredients,
        profile: _profile,
        options: state.options,
      );
      final merged = <String>[...state.ingredients];
      for (final i in result.ingredients) {
        if (!merged.any((m) => m.toLowerCase() == i.toLowerCase())) {
          merged.add(i);
        }
      }
      state = state.copyWith(
        phase: ScanPhase.review,
        ingredients: merged,
        suggestions: result.suggestions,
      );
    } on MissingApiKeyException {
      state = state.copyWith(
        phase: state.suggestions.isEmpty && state.ingredients.isEmpty
            ? ScanPhase.idle
            : ScanPhase.review,
        needKey: true,
      );
    } on AiException catch (e) {
      state = state.copyWith(
        phase: state.suggestions.isEmpty && state.ingredients.isEmpty
            ? ScanPhase.idle
            : ScanPhase.review,
        error: e.message,
      );
    }
  }

  void addIngredient(String name) {
    final v = name.trim();
    if (v.isEmpty) return;
    if (state.ingredients.any((i) => i.toLowerCase() == v.toLowerCase())) {
      return;
    }
    state = state.copyWith(
      phase: state.phase == ScanPhase.idle ? ScanPhase.review : null,
      ingredients: [...state.ingredients, v],
    );
  }

  void removeIngredient(String name) => state = state.copyWith(
    ingredients: [
      for (final i in state.ingredients)
        if (i != name) i,
    ],
  );

  void toggleOption(QuickOption o) {
    final next = {...state.options};
    next.contains(o) ? next.remove(o) : next.add(o);
    state = state.copyWith(options: next);
  }

  void setServings(int v) => state = state.copyWith(servings: v.clamp(1, 12));

  /// Sinh công thức; trả về bản nháp (đã đưa vào [draftRecipesProvider]) hoặc null nếu lỗi.
  Future<Recipe?> generate(DishSuggestion dish) async {
    if (state.busy) return null;
    state = state.copyWith(
      phase: ScanPhase.generating,
      error: null,
      needKey: false,
    );
    try {
      final recipe = await _ai.generateRecipe(
        dishName: dish.name,
        ingredients: state.ingredients,
        servings: servings,
        profile: _profile,
        options: state.options,
      );
      ref.read(draftRecipesProvider.notifier).put(recipe);
      state = state.copyWith(phase: ScanPhase.review);
      return recipe;
    } on MissingApiKeyException {
      state = state.copyWith(phase: ScanPhase.review, needKey: true);
    } on AiException catch (e) {
      state = state.copyWith(phase: ScanPhase.review, error: e.message);
    }
    return null;
  }
}

final scanControllerProvider = NotifierProvider<ScanController, ScanState>(
  ScanController.new,
);
