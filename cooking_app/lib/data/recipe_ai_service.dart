import 'dart:typed_data';

import 'package:uuid/uuid.dart';

import '../core/ai/ai_settings.dart';
import '../core/ai/gemini_client.dart';
import '../core/ai/prompts.dart';
import '../core/ai/schemas.dart';
import '../core/ai/secure_key_store.dart';
import '../core/services/image_service.dart';
import '../core/utils/clock.dart';
import '../core/utils/meal_time.dart';
import '../core/utils/week_dates.dart';
import '../models/family_profile.dart';
import '../models/meal_plan_ai.dart';
import '../models/recipe.dart';
import '../models/recipe_enums.dart';
import '../models/recipe_format_exception.dart';
import '../models/scan_result.dart';

/// Nội dung import không phải công thức: UI hiện thông điệp, không retry.
class NotARecipeException extends AiException {
  const NotARecipeException()
    : super('Không tìm thấy công thức trong nội dung này.');
}

/// Các tác vụ AI của app (PLAN §4.3). Không giữ trạng thái: key đọc từ
/// [SecureKeyStore], model đọc từ [AiSettingsStore] ở mỗi lần gọi.
class RecipeAiService {
  RecipeAiService({
    required this._client,
    required this._keys,
    required this._settings,
    required this._clock,
  });

  static const String draftPrefix = 'draft-';

  final GeminiClient _client;
  final SecureKeyStore _keys;
  final AiSettingsStore _settings;
  final Clock _clock;

  Future<String> _key() async {
    final key = await _keys.read();
    if (key == null || key.trim().isEmpty) throw const MissingApiKeyException();
    return key;
  }

  List<AiImage> _images(List<Uint8List> raw) {
    if (raw.length > ImageService.maxImages) {
      throw const AiException('Chỉ gửi tối đa 4 ảnh mỗi lần.');
    }
    return [for (final b in raw) AiImage(b)];
  }

  /// [images] có thể rỗng: khi đó chỉ dùng [ingredients] (nút "Gợi ý lại").
  Future<ScanResult> analyzeIngredients({
    List<Uint8List> images = const [],
    List<String> ingredients = const [],
    required FamilyProfile profile,
    Set<QuickOption> options = const {},
  }) async {
    if (images.isEmpty && ingredients.isEmpty) {
      throw const AiException(
        'Hãy chụp ảnh hoặc thêm ít nhất một nguyên liệu.',
      );
    }
    final key = await _key();
    final aiImages = _images(images);
    return _client.generateStructured<ScanResult>(
      apiKey: key,
      model: _settings.load().model,
      systemInstruction: AiPrompts.systemInstruction,
      prompt: AiPrompts.analyzeIngredients(
        hasImages: aiImages.isNotEmpty,
        ingredients: ingredients,
        profile: profile,
        options: options,
      ),
      schema: AiSchemas.scanResult,
      images: aiImages,
      parse: ScanResult.fromJson,
    );
  }

  /// Trả công thức nháp (`draft-<uuid>`); chưa lưu DB.
  Future<Recipe> generateRecipe({
    required String dishName,
    required List<String> ingredients,
    required int servings,
    required FamilyProfile profile,
    Set<QuickOption> options = const {},
  }) async {
    final name = dishName.trim();
    if (name.isEmpty) {
      throw const AiException('Hãy chọn một món để soạn công thức.');
    }
    final key = await _key();
    return _client.generateStructured<Recipe>(
      apiKey: key,
      model: _settings.load().model,
      systemInstruction: AiPrompts.systemInstruction,
      prompt: AiPrompts.generateRecipe(
        dishName: name,
        ingredients: ingredients,
        servings: servings,
        profile: profile,
        options: options,
      ),
      schema: AiSchemas.recipe,
      parse: (json) {
        if (json is! Map) {
          throw const RecipeFormatException(
            'recipe',
            'Dữ liệu công thức không phải là một đối tượng.',
          );
        }
        return Recipe.fromJson({
          ...json.cast<String, Object?>(),
          'id': '$draftPrefix${const Uuid().v4()}',
          'source': RecipeSource.aiSaved.code,
          'createdAtMs': _clock.nowMs(),
        }, lenient: true);
      },
    );
  }

  /// Tác vụ 4: xếp thực đơn từ [library] (gửi danh mục rút gọn, KHÔNG gửi công thức đầy đủ).
  /// Kết quả đã lọc; thư viện quá nhỏ hoặc AI trả < 50% ô hợp lệ → [AiException].
  Future<MealPlanFilterResult> planMeals({
    required List<Recipe> library,
    required DateTime start,
    required int days,
    required Set<MealType> meals,
    String note = '',
    required FamilyProfile profile,
    List<String> pantryNames = const [],
    List<String> expiringNames = const [],
  }) async {
    final key =
        await _key(); // chưa có key thì hướng dẫn nhập key trước mọi lỗi khác
    if (library.length < minLibraryForAiPlan) {
      throw const AiException(
        'Thư viện món còn ít (dưới 5 món) nên AI chưa xếp thực đơn được. '
        'Hãy lưu thêm món hoặc tự thêm vào thực đơn.',
      );
    }
    if (days < 1 || meals.isEmpty) {
      throw const AiException('Hãy chọn ít nhất một ngày và một bữa để xếp.');
    }
    final first = DateTime(start.year, start.month, start.day);
    final slots = await _client.generateStructured<List<AiPlanSlot>>(
      apiKey: key,
      model: _settings.load().model,
      systemInstruction: AiPrompts.systemInstruction,
      prompt: AiPrompts.planMeals(
        catalog: buildPlanCatalog(library),
        dates: [for (var i = 0; i < days; i++) addDays(first, i)],
        meals: meals,
        note: note,
        profile: profile,
        pantryNames: pantryNames,
        expiringNames: expiringNames,
      ),
      schema: AiSchemas.mealPlan,
      parse: parseAiPlan,
    );
    final result = filterAiPlan(
      slots: slots,
      library: library,
      start: first,
      days: days,
      meals: meals,
    );
    if (!result.enoughFilled) {
      throw const AiException(
        'AI xếp chưa đủ bữa hợp lệ (nhiều món không có trong thư viện). '
        'Hãy thử lại.',
      );
    }
    return result;
  }

  /// Tác vụ 5: trích công thức từ [images] (≤ 4), [text] hoặc video YouTube [youtubeUrl].
  /// Trả bản nháp `draft-<uuid>` nguồn `user_custom` (chưa lưu DB); [sourceUrl] ghi vào món.
  Future<Recipe> importRecipe({
    String? text,
    List<Uint8List> images = const [],
    String? youtubeUrl,
    String? sourceUrl,
    required FamilyProfile profile,
  }) async {
    final content = text?.trim();
    final hasText = content != null && content.isNotEmpty;
    if (!hasText && images.isEmpty && youtubeUrl == null) {
      throw const AiException(
        'Hãy dán nội dung, chọn ảnh hoặc nhập link công thức.',
      );
    }
    final key = await _key();
    final aiImages = _images(images);
    try {
      return await _client.generateStructured<Recipe>(
        apiKey: key,
        model: _settings.load().model,
        systemInstruction: AiPrompts.systemInstruction,
        prompt: AiPrompts.importRecipe(
          profile: profile,
          content: hasText ? content : null,
          hasImages: aiImages.isNotEmpty,
          hasVideo: youtubeUrl != null,
          sourceUrl: sourceUrl,
        ),
        schema: AiSchemas.importRecipe,
        images: aiImages,
        fileUris: [if (youtubeUrl != null) AiFileUri(youtubeUrl)],
        parse: (json) {
          if (json is! Map) {
            throw const RecipeFormatException(
              'recipe',
              'Dữ liệu công thức không phải là một đối tượng.',
            );
          }
          if (json['notRecipe'] == true) throw const NotARecipeException();
          return Recipe.fromJson({
            ...json.cast<String, Object?>(),
            'id': '$draftPrefix${const Uuid().v4()}',
            'source': RecipeSource.userCustom.code,
            'createdAtMs': _clock.nowMs(),
            'sourceUrl': sourceUrl,
          }, lenient: true);
        },
      );
    } on AiException catch (e) {
      // Gemini trả 400/403 khi không đọc được video riêng tư (hoặc key sai).
      final code = e.statusCode;
      if (youtubeUrl != null && (code == 400 || code == 403)) {
        throw const AiException(
          'Không đọc được video này (video riêng tư/bị giới hạn, hoặc API Key '
          'chưa hợp lệ). Hãy thử video công khai hoặc dán phần mô tả công thức '
          'vào ô văn bản.',
        );
      }
      rethrow;
    }
  }

  /// Tác vụ 6: nhận xét món vừa nấu (nhật ký bếp). [photo] đã nén ≤ 1024px.
  Future<String> journalFeedback({
    required String dishName,
    required int? rating,
    required String note,
    required FamilyProfile profile,
    Uint8List? photo,
  }) async {
    final key = await _key();
    final text = await _client.generateText(
      apiKey: key,
      model: _settings.load().model,
      systemInstruction: AiPrompts.systemInstruction,
      prompt: AiPrompts.journalFeedback(
        dishName: dishName,
        rating: rating,
        note: note,
        hasImage: photo != null,
        profile: profile,
      ),
      images: photo == null ? const [] : [AiImage(photo)],
    );
    if (text.isEmpty) {
      throw const AiException('AI chưa nhận xét được. Hãy thử lại.');
    }
    return text;
  }

  Future<String> askSos({
    required Recipe recipe,
    required int stepIndex,
    required String question,
    required FamilyProfile profile,
    Uint8List? image,
  }) async {
    if (question.trim().isEmpty) {
      throw const AiException('Hãy nhập câu hỏi cho AI Chef.');
    }
    final key = await _key();
    final text = await _client.generateText(
      apiKey: key,
      model: _settings.load().model,
      systemInstruction: AiPrompts.systemInstruction,
      prompt: AiPrompts.askSos(
        recipe: recipe,
        stepIndex: stepIndex,
        question: question,
        profile: profile,
        hasImage: image != null,
      ),
      images: image == null ? const [] : [AiImage(image)],
    );
    if (text.isEmpty) {
      throw const AiException('AI chưa trả lời được. Hãy thử hỏi lại.');
    }
    return text;
  }

  /// Hỏi nhanh ngoài ngữ cảnh món (Hỏi AI Chef ở màn Mẹo bếp).
  Future<String> askQuick({
    required String question,
    required FamilyProfile profile,
  }) async {
    if (question.trim().isEmpty) {
      throw const AiException('Hãy nhập câu hỏi cho AI Chef.');
    }
    final key = await _key();
    final text = await _client.generateText(
      apiKey: key,
      model: _settings.load().model,
      systemInstruction: AiPrompts.systemInstruction,
      prompt: AiPrompts.askQuick(question: question, profile: profile),
    );
    if (text.isEmpty) {
      throw const AiException('AI chưa trả lời được. Hãy thử hỏi lại.');
    }
    return text;
  }

  /// Danh sách model; [apiKey] truyền vào để kiểm tra key chưa lưu.
  Future<List<String>> listModels({String? apiKey}) async =>
      _client.listModels(apiKey: apiKey ?? await _key());
}
