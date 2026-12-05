import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' hide Category;

import '../core/ai/ai_settings.dart';
import '../core/ai/gemini_client.dart';
import '../core/ai/prompts.dart';
import '../core/utils/money_format.dart';
import '../models/ai_validators.dart';
import '../models/analysis_modules.dart';
import '../models/category.dart';
import '../models/check.dart';
import '../models/identify_result.dart';
import '../models/json_reader.dart';
import '../models/price_estimate.dart';
import 'ai_access.dart';
import 'category_repository.dart';
import 'item_repository.dart';

/// Ước giá bán lại đồ si cho quần áo (PLAN §4.7). Thử `google_search` trước; nếu key
/// không hỗ trợ (429/400) thì gọi lại không công cụ và gắn cờ `grounded = false`.
class PriceService {
  PriceService({
    required this.items,
    required this.categories,
    required this.client,
    required this.access,
    required this.settings,
    required this.currency,
  });

  /// Dưới ngưỡng này (hoặc `likely_fake`) thì không ước giá.
  static const int minIdentifyConfidence = 50;

  final ItemRepository items;
  final CategoryRepository categories;
  final GeminiClient client;
  final AiAccess access;
  final AiSettings Function() settings;

  /// Tiền tệ đang chọn trong Cài đặt ("VND"/"USD").
  final String Function() currency;

  /// Chỉ quần áo và khi người dùng bật "ước giá bán lại".
  static bool appliesTo(Category category, Map<String, Object?> answers) =>
      category.id == 'clothing' &&
      category.enabledModules(answers).contains(CategoryModule.price);

  /// Ước giá cho lượt kiểm tra đã xong và lưu vào `checks.price_json`.
  /// Ném [AiException] (tiếng Việt) khi lỗi; kết quả phân tích không bị ảnh hưởng.
  Future<PriceEstimate> estimate(
    String checkId, {
    CancelToken? cancelToken,
  }) async {
    final apiKey = await access.requireKey();
    try {
      return await _estimate(checkId, apiKey, cancelToken);
    } on AiException {
      rethrow;
    } on DataFormatException catch (e) {
      throw AiException(e.message);
    } on FormatException {
      throw const AiException(
        'AI trả về giá chưa đúng định dạng. Hãy thử lại.',
      );
    }
  }

  Future<PriceEstimate> _estimate(
    String checkId,
    String apiKey,
    CancelToken? cancelToken,
  ) async {
    final check = await items.getCheck(checkId);
    if (check == null) {
      throw const AiException('Không tìm thấy lượt kiểm tra để ước giá.');
    }
    final item = await items.getItem(check.itemId);
    final catalog = await categories.load();
    final category = item == null ? null : catalog.byId(item.categoryId);
    if (item == null || category == null) {
      throw const AiException('Không tìm thấy hồ sơ hoặc danh mục để ước giá.');
    }
    if (!appliesTo(category, check.contextAnswers)) {
      throw const AiException(
        'Chỉ ước giá được cho quần áo khi bạn chọn "Muốn ước giá bán lại".',
      );
    }
    final identifyJson = check.identifyJson;
    final resultJson = check.resultJson;
    if (check.state != CheckState.done ||
        identifyJson == null ||
        resultJson == null) {
      throw const AiException('Hãy phân tích xong trước khi ước giá.');
    }
    final identify = parseIdentify(
      identifyJson,
      fallbackCategoryId: item.categoryId,
    );
    final result = parseAnalysis(resultJson);

    final skip = _skipReason(identify, result.authenticity?.verdict);
    if (skip != null) {
      final skipped = PriceEstimate.insufficient(skip);
      await items.savePrice(checkId, skipped.toJson());
      return skipped;
    }

    final cur = normalizeCurrency(currency());
    final prompt = Prompts.price(
      identify: identify,
      result: result,
      currency: cur,
      purchasePrice: item.purchasePrice,
      purchaseCurrency: item.purchaseCurrency,
      whereBought: _text(check.contextAnswers['where_bought']),
    );
    final model = settings().model;

    Future<AiTextResult> call(List<Map<String, Object?>> tools) =>
        client.generateTextResult(
          apiKey: apiKey,
          model: model,
          systemInstruction: Prompts.system,
          prompt: prompt,
          tools: tools,
          cancelToken: cancelToken,
        );

    var grounded = true;
    AiTextResult reply;
    try {
      reply = await call(const [googleSearchTool]);
    } on AiException catch (e) {
      // Key miễn phí thường bị 429 với google_search (docs/SPIKE.md); 400 = model không hỗ trợ.
      if (e.statusCode != 429 && e.statusCode != 400) rethrow;
      debugPrint(
        'google_search không dùng được (${e.statusCode}), ước giá không nguồn.',
      );
      grounded = false;
      reply = await call(const []);
    }

    PriceEstimate parse(AiTextResult r) =>
        parsePriceEstimate(r.text, fallbackCurrency: cur);
    PriceEstimate parsed;
    try {
      parsed = parse(reply);
    } on PriceParseException {
      // Đúng 1 lần thử lại khi AI trả giá hỏng (cùng chế độ đã chạy được).
      reply = await call(grounded ? const [googleSearchTool] : const []);
      parsed = parse(reply);
    }
    final sources = grounded
        ? [
            for (final s in reply.sources)
              PriceSource(uri: s.uri, title: s.title),
          ]
        : const <PriceSource>[];
    final estimate = parsed.copyWith(
      grounded: grounded && sources.isNotEmpty,
      sources: sources,
    );
    await items.savePrice(checkId, estimate.toJson());
    return estimate;
  }

  static PriceSkipReason? _skipReason(
    IdentifyResult identify,
    AuthVerdict? verdict,
  ) {
    if (verdict == AuthVerdict.likelyFake) return PriceSkipReason.likelyFake;
    if (identify.identifyConfidence < minIdentifyConfidence) {
      return PriceSkipReason.lowConfidence;
    }
    return null;
  }

  static String? _text(Object? v) {
    if (v is! String) return null;
    final t = v.trim();
    return t.isEmpty ? null : t;
  }
}
