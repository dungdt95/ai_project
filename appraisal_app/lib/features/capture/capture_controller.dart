import 'dart:async';

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/foundation.dart' hide Category;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/gemini_client.dart';
import '../../core/image/image_picker_service.dart';
import '../../core/image/image_processor.dart';
import '../../data/analysis_service.dart';
import '../../data/item_repository.dart';
import '../../data/providers.dart';
import '../../models/ai_validators.dart';
import '../../models/category.dart';
import '../../models/check.dart';
import '../../models/check_photo.dart';
import '../../models/identify_result.dart';
import '../../models/item.dart';
import '../../models/json_reader.dart';
import '../home/home_providers.dart';

/// Trạng thái màn Chụp & ngữ cảnh của một lượt kiểm tra.
class CaptureState {
  const CaptureState({
    required this.item,
    required this.check,
    required this.category,
    required this.photos,
    required this.answers,
    this.busy = const {},
    this.identify,
  });

  final Item item;
  final Check check;
  final Category category;
  final List<CheckPhoto> photos;
  final Map<String, Object?> answers;

  /// Khoá ô đang xử lý ảnh (slotId, hoặc [CaptureController.extraKey]).
  final Set<String> busy;

  /// Kết quả nhận dạng (bước 1) đã lưu của lượt kiểm tra này, nếu có.
  final IdentifyResult? identify;

  /// Ô tuỳ chọn tạm từ `suggestedShots` của AI (PLAN §4.3). Id theo vị trí để
  /// ảnh chụp vào ô vẫn gắn đúng ô khi mở lại.
  List<PhotoSlot> get suggestedSlots => [
    for (final (i, shot) in (identify?.suggestedShots ?? const []).indexed)
      if (category.slotById(shot.slotId ?? '') == null)
        PhotoSlot(
          id: suggestedSlotId(i),
          title: shot.title,
          tip: shot.reason,
          required: false,
        ),
  ];

  CheckPhoto? photoForSlot(String slotId) {
    for (final p in photos) {
      if (p.slotId == slotId) return p;
    }
    return null;
  }

  List<CheckPhoto> get extraPhotos {
    final known = {
      for (final s in category.slots) s.id,
      for (final s in suggestedSlots) s.id,
    };
    return [
      for (final p in photos)
        if (!known.contains(p.slotId)) p,
    ];
  }

  /// Lượt "kiểm tra lại": hồ sơ đã có kết quả của lượt khác (PLAN §4.8).
  bool get isRecheck =>
      item.latestCheckId != null && item.latestCheckId != check.id;

  /// Số ô bắt buộc chưa có ảnh.
  int get missingRequired =>
      category.requiredSlots.where((s) => photoForSlot(s.id) == null).length;

  int get answeredCount => answers.length;

  CaptureState copyWith({
    List<CheckPhoto>? photos,
    Map<String, Object?>? answers,
    Set<String>? busy,
    IdentifyResult? identify,
  }) => CaptureState(
    item: item,
    check: check,
    category: category,
    photos: photos ?? this.photos,
    answers: answers ?? this.answers,
    busy: busy ?? this.busy,
    identify: identify ?? this.identify,
  );
}

class CaptureController extends AsyncNotifier<CaptureState> {
  CaptureController(this.checkId);

  /// Khoá "busy" dùng chung cho các ảnh thêm ngoài ô định sẵn.
  static const String extraKey = '_extra';

  /// Khoá "busy" khi đang nhận dạng (bước 1).
  static const String identifyKey = '_identify';

  final String checkId;
  Timer? _saveTimer;
  Future<void> _saveChain = Future.value();
  late ItemRepository _repo;
  bool _dirty = false;
  Map<String, Object?> _latestAnswers = const {};

  @override
  Future<CaptureState> build() async {
    _repo = ref.watch(itemRepositoryProvider);
    final repo = _repo;
    // Mọi ref.watch phải đứng trước await đầu tiên.
    final catalogFuture = ref.watch(categoryCatalogProvider.future);
    final lostSource = _lostSource(ref.read(imagePickerServiceProvider));
    final processor = ref.read(imageProcessorProvider);
    ref.onDispose(() {
      _saveTimer?.cancel();
      // Ghi nốt thay đổi chưa kịp lưu khi rời màn.
      if (_dirty) _enqueueSave(repo, _latestAnswers);
    });

    final check = await repo.getCheck(checkId);
    if (check == null) {
      throw const DataFormatException(
        'Không tìm thấy lượt kiểm tra này. Có thể hồ sơ đã bị xoá.',
      );
    }
    final item = await repo.getItem(check.itemId);
    if (item == null) {
      throw const DataFormatException(
        'Không tìm thấy hồ sơ của lượt kiểm tra này.',
      );
    }
    final catalog = await catalogFuture;
    final category = catalog.byId(item.categoryId);
    if (category == null) {
      throw DataFormatException(
        'Danh mục "${item.categoryId}" không còn được hỗ trợ.',
      );
    }
    _latestAnswers = check.contextAnswers;
    await _recoverLostPhoto(category, lostSource, processor);
    return CaptureState(
      item: item,
      check: check,
      category: category,
      photos: await repo.photosOfCheck(checkId),
      answers: check.contextAnswers,
      identify: _storedIdentify(check, item),
    );
  }

  static LostPhotoSource? _lostSource(ImagePickerService picker) =>
      picker is LostPhotoSource ? picker as LostPhotoSource : null;

  IdentifyResult? _storedIdentify(Check check, Item item) {
    final json = check.identifyJson;
    if (json == null) return null;
    try {
      return parseIdentify(json, fallbackCategoryId: item.categoryId);
    } on FormatException {
      return null;
    }
  }

  /// Android có thể huỷ activity khi mở camera; lấy lại ảnh vừa chụp (PLAN §3.5 / M1 lỗi 6).
  Future<void> _recoverLostPhoto(
    Category category,
    LostPhotoSource? source,
    ImageProcessor processor,
  ) async {
    if (source == null) return;
    try {
      final lost = await source.retrieveLost(checkId: checkId);
      if (lost == null || !ref.mounted) return;
      final processed = await processor.processPickedPhoto(lost.bytes);
      var slotId = lost.slotId;
      if (slotId != null) {
        final existing = await _repo.photosOfCheck(checkId);
        final known =
            category.slotById(slotId) != null || slotId.startsWith('sug_');
        // Ô đã có ảnh hoặc không còn tồn tại: giữ ảnh như "ảnh khác".
        if (!known || existing.any((p) => p.slotId == slotId)) slotId = null;
      }
      await _repo.addPhoto(
        checkId: checkId,
        slotId: slotId,
        jpegBytes: processed.bytes,
        width: processed.width,
        height: processed.height,
        quality: processed.quality,
      );
    } on Object catch (e) {
      debugPrint('Không khôi phục được ảnh bị mất: $e');
    }
  }

  /// Chụp/chọn ảnh vào [slotId] (null = ảnh thêm). Trả về thông báo lỗi tiếng Việt
  /// hoặc null nếu thành công/người dùng huỷ.
  Future<String?> pickPhoto({
    String? slotId,
    required PickSource source,
    String? replacePhotoId,
  }) async {
    final current = state.value;
    if (current == null) return null;
    final key = slotId ?? extraKey;
    if (current.busy.contains(key)) return null;
    final picker = ref.read(imagePickerServiceProvider);
    final processor = ref.read(imageProcessorProvider);
    final lostSource = _lostSource(picker);
    try {
      await lostSource?.rememberPending(checkId: checkId, slotId: slotId);
      final raw = await picker.pick(source);
      await lostSource?.clearPending();
      if (raw == null || !ref.mounted) return null;
      _setBusy(key, true);
      final processed = await processor.processPickedPhoto(raw);
      await _repo.addPhoto(
        checkId: checkId,
        slotId: slotId,
        jpegBytes: processed.bytes,
        width: processed.width,
        height: processed.height,
        quality: processed.quality,
      );
      if (replacePhotoId != null) await _repo.removePhoto(replacePhotoId);
      return null;
    } on ImageProcessingException catch (e) {
      return e.message;
    } on PlatformException catch (e) {
      debugPrint('Lỗi chọn ảnh: $e');
      return 'Không mở được camera hoặc thư viện ảnh. Hãy kiểm tra quyền truy cập.';
    } on Object catch (e) {
      debugPrint('Lỗi lưu ảnh: $e');
      return 'Không lưu được ảnh. Hãy thử lại.';
    } finally {
      // Luôn đồng bộ lại danh sách ảnh với DB, kể cả khi một bước phụ lỗi.
      await _reloadPhotos();
      if (ref.mounted) _setBusy(key, false);
    }
  }

  Future<String?> removePhoto(String photoId) async {
    try {
      await _repo.removePhoto(photoId);
      return null;
    } on Object catch (e) {
      debugPrint('Lỗi xoá ảnh: $e');
      return 'Không xoá được ảnh. Hãy thử lại.';
    } finally {
      await _reloadPhotos();
    }
  }

  /// Ghi nốt câu trả lời đang chờ lưu để AI đọc đúng dữ liệu mới nhất từ DB.
  Future<void> flushDraft() async {
    _saveTimer?.cancel();
    if (_dirty) _flushNow();
    await _saveChain;
  }

  /// Bước 1 — nhận dạng. Ném [AiException] (tiếng Việt) khi lỗi/chưa có key.
  Future<IdentifyOutcome> identify({CancelToken? cancelToken}) async {
    await flushDraft();
    _setBusy(identifyKey, true);
    try {
      final outcome = await ref
          .read(analysisServiceProvider)
          .identify(checkId, cancelToken: cancelToken);
      final result = outcome.result;
      final current = state.value;
      if (result != null && current != null && ref.mounted) {
        state = AsyncData(current.copyWith(identify: result));
      }
      return outcome;
    } finally {
      if (ref.mounted) _setBusy(identifyKey, false);
    }
  }

  /// Đổi danh mục của hồ sơ theo nhận dạng của AI, rồi tải lại màn.
  Future<void> changeCategory(String categoryId) async {
    final current = state.value;
    if (current == null) return;
    await _repo.changeCategory(current.item.id, categoryId);
    ref.invalidate(itemListProvider);
    if (ref.mounted) ref.invalidateSelf();
  }

  /// Cập nhật một câu trả lời (null/rỗng = bỏ trả lời) và tự lưu nháp.
  /// [debounce] dùng cho ô nhập chữ để không ghi DB sau mỗi phím.
  void setAnswer(String questionId, Object? value, {bool debounce = false}) {
    final current = state.value;
    if (current == null) return;
    final next = Map<String, Object?>.of(current.answers);
    final empty =
        value == null ||
        (value is String && value.trim().isEmpty) ||
        (value is List && value.isEmpty);
    if (empty) {
      next.remove(questionId);
    } else {
      next[questionId] = value;
    }
    _latestAnswers = next;
    _dirty = true;
    state = AsyncData(current.copyWith(answers: next));
    _saveTimer?.cancel();
    if (debounce) {
      _saveTimer = Timer(const Duration(milliseconds: 600), _flushNow);
    } else {
      _flushNow();
    }
  }

  void _flushNow() {
    _saveTimer?.cancel();
    _dirty = false;
    _enqueueSave(_repo, _latestAnswers);
  }

  void _enqueueSave(ItemRepository repo, Map<String, Object?> answers) {
    _saveChain = _saveChain
        .then((_) => repo.updateContext(checkId, answers))
        .catchError((Object e) => debugPrint('Lỗi lưu nháp: $e'));
  }

  void _setBusy(String key, bool value) {
    final current = state.value;
    if (current == null) return;
    final busy = Set<String>.of(current.busy);
    value ? busy.add(key) : busy.remove(key);
    state = AsyncData(current.copyWith(busy: busy));
  }

  Future<void> _reloadPhotos() async {
    if (!ref.mounted) return;
    try {
      final photos = await _repo.photosOfCheck(checkId);
      final current = state.value;
      if (current != null && ref.mounted) {
        state = AsyncData(current.copyWith(photos: photos));
      }
    } on Object catch (e) {
      debugPrint('Lỗi tải lại ảnh: $e');
    }
  }
}

final captureControllerProvider = AsyncNotifierProvider.autoDispose
    .family<CaptureController, CaptureState, String>(
      CaptureController.new,
      retry: noAutoRetry,
    );
