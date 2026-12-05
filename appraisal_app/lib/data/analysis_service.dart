import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' hide Category;
import 'package:intl/intl.dart';

import '../core/ai/ai_settings.dart';
import '../core/ai/gemini_client.dart';
import '../core/ai/prompts.dart';
import '../core/ai/schema_builder.dart';
import '../core/ai/secure_key_store.dart';
import '../core/image/image_processor.dart';
import '../models/ai_validators.dart';
import '../models/analysis_result.dart';
import '../models/category.dart';
import '../models/check.dart';
import '../models/check_photo.dart';
import '../models/identify_result.dart';
import '../models/item.dart';
import '../models/json_reader.dart';
import '../models/result_policy.dart';
import 'ai_access.dart';
import 'category_repository.dart';
import 'item_repository.dart';
import 'onboarding_repository.dart';
import 'photo_store.dart';
import 'price_service.dart';

export 'ai_access.dart' show AiReadiness;

/// Các bước hiển thị ở màn Đang phân tích.
enum AnalysisStep { preparing, identifying, analyzing, saving, pricing }

/// Kết quả bước 1: [result] hoặc [rejectReason] (khi `isAnalyzable = false`).
class IdentifyOutcome {
  const IdentifyOutcome.done(IdentifyResult this.result) : rejectReason = null;
  const IdentifyOutcome.rejected(String this.rejectReason) : result = null;

  final IdentifyResult? result;
  final String? rejectReason;

  bool get isRejected => rejectReason != null;
}

/// Kết quả cả luồng: [check] đã lưu hoặc [rejectReason] (không lưu kết quả phân tích).
class AnalysisOutcome {
  const AnalysisOutcome.done(Check this.check) : rejectReason = null;
  const AnalysisOutcome.rejected(String this.rejectReason) : check = null;

  final Check? check;
  final String? rejectReason;

  bool get isRejected => rejectReason != null;
}

/// Điều phối nhận dạng (bước 1) và phân tích (bước 2) bằng Gemini, rồi lưu kết quả.
/// Lỗi bất kỳ không làm mất ảnh và câu trả lời ngữ cảnh (DEV_RULES §3.5).
class AnalysisService {
  AnalysisService({
    required this.items,
    required this.photos,
    required this.categories,
    required this.client,
    required this.keys,
    required this.onboarding,
    required this.processor,
    required this.settings,
    this.prices,
  });

  /// Bước 1 gửi tối đa 3 ảnh, bước 2 tối đa 8 ảnh (DEV_RULES §4.7).
  static const int identifyPhotoLimit = 3;
  static const int analyzePhotoLimit = 8;

  final ItemRepository items;
  final PhotoStore photos;
  final CategoryRepository categories;
  final GeminiClient client;
  final SecureKeyStore keys;
  final OnboardingRepository onboarding;
  final ImageProcessor processor;
  final AiSettings Function() settings;

  /// Bước "Ước giá" sau phân tích (quần áo bật price); null = không có bước này.
  final PriceService? prices;

  AiAccess get _access => AiAccess(keys: keys, onboarding: onboarding);

  Future<AiReadiness> readiness() => _access.readiness();

  Future<String> _requireKey() => _access.requireKey();

  /// Chỉ chạy bước 1; lưu `identify_json` vào lượt kiểm tra (trạng thái giữ nguyên).
  Future<IdentifyOutcome> identify(
    String checkId, {
    CancelToken? cancelToken,
    void Function(AnalysisStep step)? onStep,
  }) async {
    final apiKey = await _requireKey();
    final ctx = await _loadSafe(checkId);
    final prepared = <String, Uint8List>{};
    try {
      final outcome = await _identify(
        ctx,
        apiKey,
        prepared,
        cancelToken,
        onStep,
      );
      return outcome;
    } on AiException {
      rethrow;
    } on Object catch (e) {
      throw _toAiException(e);
    }
  }

  final Map<String, Future<AnalysisOutcome>> _running = {};

  /// Chạy trọn luồng: nhận dạng (nếu chưa có hoặc [reidentify]) → phân tích → policy → lưu.
  /// Gọi trùng cho cùng [checkId] khi đang chạy thì dùng chung Future đang chạy.
  Future<AnalysisOutcome> analyze(
    String checkId, {
    CancelToken? cancelToken,
    void Function(AnalysisStep step)? onStep,
    bool reidentify = false,
  }) {
    final existing = _running[checkId];
    if (existing != null) return existing;
    final future = _analyze(
      checkId,
      cancelToken: cancelToken,
      onStep: onStep,
      reidentify: reidentify,
    );
    _running[checkId] = future;
    return future.whenComplete(() => _running.remove(checkId));
  }

  Future<AnalysisOutcome> _analyze(
    String checkId, {
    CancelToken? cancelToken,
    void Function(AnalysisStep step)? onStep,
    bool reidentify = false,
  }) async {
    final apiKey = await _requireKey();
    final ctx = await _loadSafe(checkId);
    await items.setCheckState(checkId, CheckState.analyzing);
    try {
      final prepared = <String, Uint8List>{};
      IdentifyResult? identify;
      final stored = ctx.check.identifyJson;
      if (stored != null && !reidentify) {
        try {
          identify = parseIdentify(
            stored,
            fallbackCategoryId: ctx.item.categoryId,
          );
        } on FormatException {
          identify = null; // dữ liệu cũ hỏng: nhận dạng lại
        }
      }
      if (identify == null) {
        final outcome = await _identify(
          ctx,
          apiKey,
          prepared,
          cancelToken,
          onStep,
        );
        if (outcome.isRejected) {
          await items.setCheckState(checkId, CheckState.draft);
          return AnalysisOutcome.rejected(outcome.rejectReason ?? '');
        }
        identify = outcome.result;
      }
      if (identify == null) throw const AiException('Không nhận dạng được.');

      _throwIfCancelled(cancelToken);
      onStep?.call(AnalysisStep.analyzing);
      final selected = _select(ctx, analyzePhotoLimit);
      final images = await _images(ctx, selected, prepared);
      final labels = [for (final p in selected) _label(ctx, p, identify)];
      final previous = await _previous(ctx);
      final modules = SchemaBuilder.modulesFor(
        category: ctx.category,
        answers: ctx.check.contextAnswers,
        identify: identify,
      );
      final model = settings().model;
      final parsed = await client.generateStructured<AnalysisResult>(
        apiKey: apiKey,
        model: model,
        systemInstruction: Prompts.system,
        prompt: Prompts.analyze(
          category: ctx.category,
          identify: identify,
          answers: ctx.check.contextAnswers,
          photoLabels: labels,
          modules: modules,
          previous: previous?.info,
        ),
        schema: SchemaBuilder.analysis(
          modules: modules,
          withComparison: previous != null,
        ),
        // Ảnh lần trước (nếu có) luôn đứng CUỐI và không tính vào giới hạn / photoIndex.
        images: [
          for (final b in images) AiImage(b),
          if (previous?.photo case final bytes?) AiImage(bytes),
        ],
        cancelToken: cancelToken,
        parse: (json) => parseAnalysis(
          json,
          requiredModules: modules.toSet(),
          photoCount: selected.length,
          allowComparison: previous != null,
        ),
      );

      _throwIfCancelled(cancelToken);
      onStep?.call(AnalysisStep.saving);
      final policy = applyResultPolicy(
        result: parsed.copyWith(photoIds: [for (final p in selected) p.id]),
        identify: identify,
        categoryId: ctx.category.id,
        missingRequiredSlots: _missingRequired(ctx),
        answers: ctx.check.contextAnswers,
      );
      await items.saveAnalysis(
        checkId: checkId,
        identifyJson: identify.toJson(),
        resultJson: policy.result.toJson(),
        policyNotes: policy.notes,
        model: model,
        promptVersion: promptVersion,
        identifiedName: identify.name,
        statusLabel: policy.result.statusLabel,
        searchTerms: identify.searchTerms,
      );
      await _estimatePrice(ctx, checkId, cancelToken, onStep);
      final saved = await items.getCheck(checkId);
      if (saved == null) throw const AiException('Không lưu được kết quả.');
      return AnalysisOutcome.done(saved);
    } on AiCancelledException {
      await _setState(checkId, CheckState.draft);
      rethrow;
    } on AiException {
      await _setState(checkId, CheckState.failed);
      rethrow;
    } on Object catch (e) {
      await _setState(checkId, CheckState.failed);
      throw _toAiException(e);
    }
  }

  // ---- nội bộ ----

  /// Bước "Ước giá": kết quả phân tích đã lưu rồi nên mọi lỗi ở đây chỉ được ghi log;
  /// màn kết quả sẽ hiện thẻ "Không ước giá được" kèm nút thử lại.
  Future<void> _estimatePrice(
    _Ctx ctx,
    String checkId,
    CancelToken? cancelToken,
    void Function(AnalysisStep step)? onStep,
  ) async {
    final service = prices;
    if (service == null ||
        !PriceService.appliesTo(ctx.category, ctx.check.contextAnswers)) {
      return;
    }
    onStep?.call(AnalysisStep.pricing);
    try {
      await service.estimate(checkId, cancelToken: cancelToken);
    } on Object catch (e) {
      debugPrint(
        'Bước ước giá lỗi (kết quả phân tích vẫn được giữ): ${e.runtimeType}',
      );
    }
  }

  /// Lần kiểm tra trước đã xong (nếu có): tóm tắt chữ + đúng 1 ảnh toàn cảnh
  /// (ô bắt buộc đầu tiên). Kết quả trước không đọc được → bỏ so sánh, không báo lỗi.
  Future<_Previous?> _previous(_Ctx ctx) async {
    final Check? prev;
    try {
      prev = await items.previousDoneCheck(ctx.check.id);
    } on Object catch (e) {
      debugPrint('Không đọc được lần kiểm tra trước: ${e.runtimeType}');
      return null;
    }
    final json = prev?.resultJson;
    if (prev == null || json == null) return null;
    final AnalysisResult result;
    try {
      result = parseAnalysis(json);
    } on FormatException {
      return null;
    }
    Uint8List? photo;
    final firstRequired = ctx.category.requiredSlots.firstOrNull;
    if (firstRequired != null) {
      final prevPhotos = await items.photosOfCheck(prev.id);
      final cover = prevPhotos
          .where((p) => p.slotId == firstRequired.id)
          .firstOrNull;
      if (cover != null) {
        try {
          final file = await photos.fileFor(ctx.item.id, cover.fileName);
          photo = await processor.prepareForAi(await file.readAsBytes());
        } on Object catch (e) {
          debugPrint('Không đọc được ảnh lần trước: ${e.runtimeType}');
        }
      }
    }
    String? name;
    final idJson = prev.identifyJson;
    if (idJson != null) {
      try {
        name = parseIdentify(
          idJson,
          fallbackCategoryId: ctx.item.categoryId,
        ).name;
      } on FormatException {
        name = null;
      }
    }
    return _Previous(
      PreviousCheckInfo(
        dateLabel: DateFormat('dd/MM/yyyy')
            .format(DateTime.fromMillisecondsSinceEpoch(prev.createdAt)),
        summary: Prompts.describePrevious(result, name: name),
        hasPhoto: photo != null,
      ),
      photo,
    );
  }

  Future<IdentifyOutcome> _identify(
    _Ctx ctx,
    String apiKey,
    Map<String, Uint8List> prepared,
    CancelToken? cancelToken,
    void Function(AnalysisStep step)? onStep,
  ) async {
    onStep?.call(AnalysisStep.preparing);
    final selected = _select(ctx, identifyPhotoLimit);
    final images = await _images(ctx, selected, prepared);
    _throwIfCancelled(cancelToken);
    onStep?.call(AnalysisStep.identifying);
    final ids = {for (final c in ctx.catalog.categories) c.id};
    final model = settings().model;
    final identify = await client.generateStructured<IdentifyResult>(
      apiKey: apiKey,
      model: model,
      systemInstruction: Prompts.system,
      prompt: Prompts.identify(
        category: ctx.category,
        answers: ctx.check.contextAnswers,
        photoLabels: [for (final p in selected) _label(ctx, p, null)],
        allCategories: ctx.catalog.categories,
      ),
      schema: SchemaBuilder.identify(categoryIds: ids.toList()),
      images: [for (final b in images) AiImage(b)],
      cancelToken: cancelToken,
      parse: (json) => parseIdentify(
        json,
        categoryIds: ids,
        fallbackCategoryId: ctx.item.categoryId,
      ),
    );
    if (!identify.isAnalyzable) {
      return IdentifyOutcome.rejected(
        identify.notAnalyzableReason ??
            'Ảnh chưa đủ rõ hoặc không phù hợp để phân tích.',
      );
    }
    await items.saveIdentify(
      ctx.check.id,
      identifyJson: identify.toJson(),
      model: model,
      promptVersion: promptVersion,
    );
    return IdentifyOutcome.done(identify);
  }

  /// Lỗi đọc dữ liệu (dòng DB hỏng…) thành [AiException] tiếng Việt, không lộ exception thô.
  Future<_Ctx> _loadSafe(String checkId) async {
    try {
      return await _load(checkId);
    } on AiException {
      rethrow;
    } on Object catch (e) {
      throw _toAiException(e);
    }
  }

  Future<_Ctx> _load(String checkId) async {
    final check = await items.getCheck(checkId);
    if (check == null) {
      throw const AiException(
        'Không tìm thấy lượt kiểm tra. Có thể hồ sơ đã bị xoá.',
      );
    }
    final item = await items.getItem(check.itemId);
    if (item == null) {
      throw const AiException('Không tìm thấy hồ sơ của lượt kiểm tra này.');
    }
    final CategoryCatalog catalog;
    try {
      catalog = await categories.load();
    } on DataFormatException catch (e) {
      throw AiException(e.message);
    }
    final category = catalog.byId(item.categoryId);
    if (category == null) {
      throw AiException('Danh mục "${item.categoryId}" không còn được hỗ trợ.');
    }
    final list = await items.photosOfCheck(checkId);
    if (list.isEmpty) {
      throw const AiException('Hãy thêm ít nhất một ảnh trước khi phân tích.');
    }
    return _Ctx(check, item, catalog, category, _ordered(category, list));
  }

  /// Ảnh theo thứ tự ô trong danh mục; ảnh ngoài ô (ảnh khác, ô đề xuất) xếp sau.
  List<CheckPhoto> _ordered(Category category, List<CheckPhoto> list) {
    int rank(CheckPhoto p) {
      for (var i = 0; i < category.slots.length; i++) {
        if (category.slots[i].id == p.slotId) return i;
      }
      return category.slots.length;
    }

    final sorted = [...list]
      ..sort((a, b) {
        final c = rank(a).compareTo(rank(b));
        return c != 0 ? c : a.sortOrder.compareTo(b.sortOrder);
      });
    return sorted;
  }

  /// Chọn tối đa [limit] ảnh: ưu tiên ô bắt buộc, giữ nguyên thứ tự danh mục.
  List<CheckPhoto> _select(_Ctx ctx, int limit) {
    if (ctx.photos.length <= limit) return ctx.photos;
    bool isRequired(CheckPhoto p) =>
        ctx.category.slotById(p.slotId ?? '')?.required ?? false;
    final picked = <CheckPhoto>[
      ...ctx.photos.where(isRequired),
      ...ctx.photos.where((p) => !isRequired(p)),
    ].take(limit).toSet();
    return [
      for (final p in ctx.photos)
        if (picked.contains(p)) p,
    ];
  }

  int _missingRequired(_Ctx ctx) => ctx.category.requiredSlots
      .where((s) => !ctx.photos.any((p) => p.slotId == s.id))
      .length;

  String _label(_Ctx ctx, CheckPhoto p, IdentifyResult? identify) {
    final slot = ctx.category.slotById(p.slotId ?? '');
    if (slot != null) return slot.title;
    final shots = identify?.suggestedShots ?? _storedShots(ctx);
    for (var i = 0; i < shots.length; i++) {
      if (p.slotId == suggestedSlotId(i)) return shots[i].title;
    }
    return 'Ảnh bổ sung';
  }

  List<SuggestedShot> _storedShots(_Ctx ctx) {
    final stored = ctx.check.identifyJson;
    if (stored == null) return const [];
    try {
      return parseIdentify(
        stored,
        fallbackCategoryId: ctx.item.categoryId,
      ).suggestedShots;
    } on FormatException {
      return const [];
    }
  }

  /// Đọc ảnh đã lưu rồi nén cho AI (≤ 1600px, không EXIF); dùng lại bản đã nén.
  Future<List<Uint8List>> _images(
    _Ctx ctx,
    List<CheckPhoto> selected,
    Map<String, Uint8List> prepared,
  ) async {
    final out = <Uint8List>[];
    for (final p in selected) {
      final cached = prepared[p.id];
      if (cached != null) {
        out.add(cached);
        continue;
      }
      final Uint8List raw;
      try {
        final File file = await photos.fileFor(ctx.item.id, p.fileName);
        raw = await file.readAsBytes();
      } on FileSystemException {
        throw const AiException(
          'Không đọc được một ảnh đã lưu. Hãy chụp lại ảnh đó rồi thử lại.',
        );
      }
      final bytes = await processor.prepareForAi(raw);
      prepared[p.id] = bytes;
      out.add(bytes);
    }
    return out;
  }

  void _throwIfCancelled(CancelToken? token) {
    if (token?.isCancelled ?? false) throw const AiCancelledException();
  }

  Future<void> _setState(String checkId, CheckState state) async {
    try {
      await items.setCheckState(checkId, state);
    } on Object catch (e) {
      debugPrint('Không cập nhật được trạng thái lượt kiểm tra: $e');
    }
  }

  AiException _toAiException(Object e) {
    if (e is ImageProcessingException) return AiException(e.message);
    if (e is DataFormatException) return AiException(e.message);
    debugPrint('Lỗi phân tích: $e');
    return const AiException('Đã xảy ra lỗi khi phân tích. Hãy thử lại.');
  }
}

class _Previous {
  const _Previous(this.info, this.photo);

  final PreviousCheckInfo info;
  final Uint8List? photo;
}

class _Ctx {
  const _Ctx(this.check, this.item, this.catalog, this.category, this.photos);

  final Check check;
  final Item item;
  final CategoryCatalog catalog;
  final Category category;
  final List<CheckPhoto> photos;
}
