import 'dart:typed_data';

import '../core/services/image_service.dart';
import '../core/services/journal_photo_store.dart';
import '../models/family_profile.dart';
import '../models/journal_entry.dart';
import 'journal_repository.dart';
import 'recipe_ai_service.dart';

/// Nghiệp vụ nhật ký bếp: ghi DB + file ảnh + nhờ AI nhận xét.
class JournalService {
  JournalService({
    required this._repo,
    required this._photos,
    required this._ai,
    required this._images,
  });

  final JournalRepository _repo;
  final JournalPhotoStore _photos;
  final RecipeAiService _ai;
  final ImageService _images;

  Future<JournalEntry?> get(int id) => _repo.getById(id);

  /// Cập nhật nhật ký của lần nấu [id]. [newPhoto]: ảnh mới (đã nén sơ bộ);
  /// [removePhoto]: bỏ ảnh hiện có. Trả bản ghi sau khi lưu, null nếu bản ghi không còn.
  Future<JournalEntry?> save(
    int id, {
    Uint8List? newPhoto,
    bool removePhoto = false,
    int? rating,
    String note = '',
    String? aiFeedback,
  }) async {
    final current = await _repo.getById(id);
    if (current == null) return null;
    var path = current.photoPath;
    if (newPhoto != null) {
      path = await _photos.save(id, newPhoto);
    } else if (removePhoto) {
      await _photos.delete(path);
      path = null;
    }
    final trimmed = note.trim();
    final feedback = aiFeedback?.trim();
    final ok = await _repo.saveDetails(
      id,
      photoPath: path,
      rating: rating != null && rating >= 1 && rating <= 5 ? rating : null,
      note: trimmed.length > JournalEntry.maxNoteLength
          ? trimmed.substring(0, JournalEntry.maxNoteLength)
          : trimmed,
      aiFeedback: feedback == null || feedback.isEmpty ? null : feedback,
    );
    return ok ? _repo.getById(id) : null;
  }

  /// Xoá bản ghi nhật ký và file ảnh của nó.
  Future<void> delete(int id) async {
    final entry = await _repo.getById(id);
    if (entry == null) return;
    await _repo.delete(id);
    await _photos.delete(entry.photoPath);
  }

  /// AI nhận xét (≤ 80 từ). Ảnh: [newPhoto] hoặc ảnh đã lưu của [storedPath];
  /// luôn nén lại ≤ 1024px, JPEG 75 trước khi gửi (DEV_RULES §4.5).
  Future<String> requestFeedback({
    required String dishName,
    required int? rating,
    required String note,
    required FamilyProfile profile,
    Uint8List? newPhoto,
    String? storedPath,
  }) async {
    final raw = newPhoto ?? await _photos.read(storedPath);
    final photo = raw == null ? null : await _images.compress(raw);
    return _ai.journalFeedback(
      dishName: dishName,
      rating: rating,
      note: note,
      profile: profile,
      photo: photo,
    );
  }
}
