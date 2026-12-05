import 'dart:async';

import 'package:flutter/foundation.dart' hide Category;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/image/image_picker_service.dart';
import '../../core/image/image_processor.dart';
import '../../data/item_repository.dart';
import '../../data/providers.dart';
import '../../models/category.dart';
import '../../models/check.dart';
import '../../models/check_photo.dart';
import '../../models/item.dart';
import '../../models/json_reader.dart';

/// Trạng thái màn Chụp & ngữ cảnh của một lượt kiểm tra.
class CaptureState {
  const CaptureState({
    required this.item,
    required this.check,
    required this.category,
    required this.photos,
    required this.answers,
    this.busy = const {},
  });

  final Item item;
  final Check check;
  final Category category;
  final List<CheckPhoto> photos;
  final Map<String, Object?> answers;

  /// Khoá ô đang xử lý ảnh (slotId, hoặc [CaptureController.extraKey]).
  final Set<String> busy;

  CheckPhoto? photoForSlot(String slotId) {
    for (final p in photos) {
      if (p.slotId == slotId) return p;
    }
    return null;
  }

  List<CheckPhoto> get extraPhotos => [
    for (final p in photos)
      if (p.slotId == null || category.slotById(p.slotId!) == null) p,
  ];

  /// Số ô bắt buộc chưa có ảnh.
  int get missingRequired =>
      category.requiredSlots.where((s) => photoForSlot(s.id) == null).length;

  int get answeredCount => answers.length;

  CaptureState copyWith({
    List<CheckPhoto>? photos,
    Map<String, Object?>? answers,
    Set<String>? busy,
  }) => CaptureState(
    item: item,
    check: check,
    category: category,
    photos: photos ?? this.photos,
    answers: answers ?? this.answers,
    busy: busy ?? this.busy,
  );
}

class CaptureController extends AsyncNotifier<CaptureState> {
  CaptureController(this.checkId);

  /// Khoá "busy" dùng chung cho các ảnh thêm ngoài ô định sẵn.
  static const String extraKey = '_extra';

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
    return CaptureState(
      item: item,
      check: check,
      category: category,
      photos: await repo.photosOfCheck(checkId),
      answers: check.contextAnswers,
    );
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
    try {
      final raw = await picker.pick(source);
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
      if (ref.mounted) await _reloadPhotos();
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
      if (ref.mounted) _setBusy(key, false);
    }
  }

  Future<String?> removePhoto(String photoId) async {
    try {
      await _repo.removePhoto(photoId);
      if (ref.mounted) await _reloadPhotos();
      return null;
    } on Object catch (e) {
      debugPrint('Lỗi xoá ảnh: $e');
      return 'Không xoá được ảnh. Hãy thử lại.';
    }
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
    final photos = await _repo.photosOfCheck(checkId);
    final current = state.value;
    if (current != null && ref.mounted) {
      state = AsyncData(current.copyWith(photos: photos));
    }
  }
}

final captureControllerProvider = AsyncNotifierProvider.autoDispose
    .family<CaptureController, CaptureState, String>(
      CaptureController.new,
      retry: noAutoRetry,
    );
