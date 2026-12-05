import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' hide Category;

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
import 'category_repository.dart';
import 'item_repository.dart';
import 'onboarding_repository.dart';
import 'photo_store.dart';

/// Các bước hiển thị ở màn Đang phân tích.
enum AnalysisStep { preparing, identifying, analyzing, saving }

/// Điều kiện để gọi AI (DEV_CHECKLIST M2: chặn luồng khi chưa có key).
enum AiReadiness { ready, needsConsent, missingKey }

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

  Future<AiReadiness> readiness() async {
    if (!onboarding.isAccepted) return AiReadiness.needsConsent;
    final key = await keys.read();
    if (key == null || key.trim().isEmpty) return AiReadiness.missingKey;
    return AiReadiness.ready;
  }

  Future<String> _requireKey() async {
    switch (await readiness()) {
      case AiReadiness.needsConsent:
        throw const AiException(
          'Bạn cần đọc và đồng ý lưu ý ban đầu trước khi dùng AI.',
        );
      case AiReadiness.missingKey:
        throw const MissingApiKeyException();
      case AiReadiness.ready:
        return (await keys.read())?.trim() ?? '';
    }
  }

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
        ),
        schema: SchemaBuilder.analysis(modules: modules),
        images: [for (final b in images) AiImage(b)],
        cancelToken: cancelToken,
        parse: (json) => parseAnalysis(
          json,
          requiredModules: modules.toSet(),
          photoCount: selected.length,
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

class _Ctx {
  const _Ctx(this.check, this.item, this.catalog, this.category, this.photos);

  final Check check;
  final Item item;
  final CategoryCatalog catalog;
  final Category category;
  final List<CheckPhoto> photos;
}
