import 'dart:convert';
import 'dart:typed_data';

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../core/utils/clock.dart';
import '../core/utils/vi_normalize.dart';
import '../models/check.dart';
import '../models/check_photo.dart';
import '../models/image_quality.dart';
import '../models/item.dart';
import 'photo_store.dart';

/// Hồ sơ kèm lượt kiểm tra mới nhất và ảnh đại diện, dùng cho danh sách.
class ItemSummary {
  const ItemSummary({required this.item, this.latestCheck, this.coverPhoto});

  final Item item;
  final Check? latestCheck;
  final CheckPhoto? coverPhoto;
}

/// Bộ lọc danh sách hồ sơ. Có `==`/`hashCode` để dùng làm khoá provider.
class ItemFilter {
  const ItemFilter({
    this.query = '',
    this.categoryId,
    this.favoritesOnly = false,
  });

  final String query;
  final String? categoryId;
  final bool favoritesOnly;

  bool get isEmpty =>
      query.trim().isEmpty && categoryId == null && !favoritesOnly;

  ItemFilter copyWith({
    String? query,
    Object? categoryId = _keep,
    bool? favoritesOnly,
  }) => ItemFilter(
    query: query ?? this.query,
    categoryId: identical(categoryId, _keep)
        ? this.categoryId
        : categoryId as String?,
    favoritesOnly: favoritesOnly ?? this.favoritesOnly,
  );

  static const Object _keep = Object();

  @override
  bool operator ==(Object other) =>
      other is ItemFilter &&
      other.query == query &&
      other.categoryId == categoryId &&
      other.favoritesOnly == favoritesOnly;

  @override
  int get hashCode => Object.hash(query, categoryId, favoritesOnly);
}

/// Thao tác dữ liệu hồ sơ / lượt kiểm tra / ảnh. Ghi nhiều bước dùng transaction.
class ItemRepository {
  ItemRepository({
    required this._db,
    required this._photos,
    this._clock = const SystemClock(),
    String Function()? newId,
  }) : _newId = newId ?? (() => const Uuid().v4());

  final Database _db;
  final PhotoStore _photos;
  final Clock _clock;
  final String Function() _newId;

  /// Tạo hồ sơ mới + lượt kiểm tra nháp trong một transaction.
  Future<({Item item, Check check})> createDraft(String categoryId) async {
    final now = _clock.nowMs();
    final item = Item(
      id: _newId(),
      title: '',
      categoryId: categoryId,
      notes: '',
      tags: const [],
      isFavorite: false,
      searchText: '',
      createdAt: now,
      updatedAt: now,
    );
    final check = Check(
      id: _newId(),
      itemId: item.id,
      state: CheckState.draft,
      contextAnswers: const {},
      createdAt: now,
      updatedAt: now,
    );
    await _db.transaction((txn) async {
      await txn.insert('items', {...item.toRow(), 'latest_check_id': check.id});
      await txn.insert('checks', check.toRow());
    });
    return (item: item, check: check);
  }

  Future<Item?> getItem(String itemId) async {
    final rows = await _db.query('items', where: 'id = ?', whereArgs: [itemId]);
    return rows.isEmpty ? null : Item.fromRow(rows.first);
  }

  Future<Check?> getCheck(String checkId) async {
    final rows = await _db.query(
      'checks',
      where: 'id = ?',
      whereArgs: [checkId],
    );
    return rows.isEmpty ? null : Check.fromRow(rows.first);
  }

  /// Lưu câu trả lời ngữ cảnh (ghi đè toàn bộ) và đánh dấu hồ sơ vừa cập nhật.
  Future<void> updateContext(
    String checkId,
    Map<String, Object?> answers,
  ) async {
    final clean = validateContextAnswers(answers);
    final now = _clock.nowMs();
    await _db.transaction((txn) async {
      final n = await txn.update(
        'checks',
        {'context_json': jsonEncode(clean), 'updated_at': now},
        where: 'id = ?',
        whereArgs: [checkId],
      );
      if (n == 0) return;
      await _touchItemOfCheck(txn, checkId, now);
    });
  }

  /// Sửa tên / ghi chú / thẻ và tính lại `search_text` (bỏ dấu).
  Future<void> updateInfo(
    String itemId, {
    required String title,
    String notes = '',
    List<String> tags = const [],
  }) async {
    await _db.update(
      'items',
      {
        'title': title.trim(),
        'notes': notes,
        'tags': jsonEncode(tags),
        'search_text': foldVietnamese([title, ...tags].join(' ')),
        'updated_at': _clock.nowMs(),
      },
      where: 'id = ?',
      whereArgs: [itemId],
    );
  }

  Future<void> setFavorite(String itemId, bool value) async {
    await _db.update(
      'items',
      {'is_favorite': value ? 1 : 0},
      where: 'id = ?',
      whereArgs: [itemId],
    );
  }

  /// Lưu ảnh đã xử lý (file + dòng DB). Lỗi ghi DB thì xoá file vừa ghi.
  Future<CheckPhoto> addPhoto({
    required String checkId,
    String? slotId,
    required Uint8List jpegBytes,
    required int width,
    required int height,
    required ImageQuality quality,
  }) async {
    final check = await getCheck(checkId);
    if (check == null) {
      throw StateError('Không tìm thấy lượt kiểm tra để thêm ảnh.');
    }
    final photoId = _newId();
    final now = _clock.nowMs();
    final fileName = await _photos.save(
      itemId: check.itemId,
      photoId: photoId,
      bytes: jpegBytes,
    );
    try {
      return await _db.transaction((txn) async {
        final maxRow = await txn.rawQuery(
          'SELECT COALESCE(MAX(sort_order), -1) AS m FROM check_photos WHERE check_id = ?',
          [checkId],
        );
        final maxOrder = maxRow.first['m'];
        final photo = CheckPhoto(
          id: photoId,
          checkId: checkId,
          slotId: slotId,
          fileName: fileName,
          width: width,
          height: height,
          quality: quality,
          sortOrder: (maxOrder is int ? maxOrder : -1) + 1,
          createdAt: now,
        );
        await txn.insert('check_photos', photo.toRow());
        await txn.update(
          'checks',
          {'updated_at': now},
          where: 'id = ?',
          whereArgs: [checkId],
        );
        await _touchItemOfCheck(txn, checkId, now);
        return photo;
      });
    } on Object {
      await _photos.deletePhoto(check.itemId, fileName);
      rethrow;
    }
  }

  /// Xoá ảnh: DB trước, file sau.
  Future<void> removePhoto(String photoId) async {
    final rows = await _db.rawQuery(
      'SELECT p.file_name AS file_name, c.item_id AS item_id, p.check_id AS check_id '
      'FROM check_photos p JOIN checks c ON c.id = p.check_id WHERE p.id = ?',
      [photoId],
    );
    if (rows.isEmpty) return;
    final fileName = rows.first['file_name'];
    final itemId = rows.first['item_id'];
    final checkId = rows.first['check_id'];
    final now = _clock.nowMs();
    await _db.transaction((txn) async {
      await txn.delete('check_photos', where: 'id = ?', whereArgs: [photoId]);
      if (checkId is String) await _touchItemOfCheck(txn, checkId, now);
    });
    if (fileName is String && itemId is String) {
      await _photos.deletePhoto(itemId, fileName);
    }
  }

  Future<List<CheckPhoto>> photosOfCheck(String checkId) async {
    final rows = await _db.query(
      'check_photos',
      where: 'check_id = ?',
      whereArgs: [checkId],
      orderBy: 'sort_order ASC, created_at ASC',
    );
    return [for (final r in rows) CheckPhoto.fromRow(r)];
  }

  /// Danh sách hồ sơ (mới cập nhật trước), lọc theo từ khoá bỏ dấu / danh mục / yêu thích.
  Future<List<ItemSummary>> listItems([
    ItemFilter filter = const ItemFilter(),
  ]) async {
    final where = <String>[];
    final args = <Object?>[];
    for (final token in foldVietnamese(filter.query).split(' ')) {
      if (token.isEmpty) continue;
      where.add("search_text LIKE ? ESCAPE '\\'");
      args.add('%${_escapeLike(token)}%');
    }
    if (filter.categoryId != null) {
      where.add('category_id = ?');
      args.add(filter.categoryId);
    }
    if (filter.favoritesOnly) where.add('is_favorite = 1');

    final rows = await _db.query(
      'items',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args,
      orderBy: 'updated_at DESC, created_at DESC',
    );
    final result = <ItemSummary>[];
    for (final row in rows) {
      final item = Item.fromRow(row);
      final checkRows = await _db.query(
        'checks',
        where: 'item_id = ?',
        whereArgs: [item.id],
        orderBy: 'created_at DESC, rowid DESC',
        limit: 1,
      );
      final photoRows = await _db.rawQuery(
        'SELECT p.* FROM check_photos p JOIN checks c ON c.id = p.check_id '
        'WHERE c.item_id = ? ORDER BY c.created_at DESC, p.sort_order ASC LIMIT 1',
        [item.id],
      );
      result.add(
        ItemSummary(
          item: item,
          latestCheck: checkRows.isEmpty
              ? null
              : Check.fromRow(checkRows.first),
          coverPhoto: photoRows.isEmpty
              ? null
              : CheckPhoto.fromRow(photoRows.first),
        ),
      );
    }
    return result;
  }

  /// Xoá hồ sơ: transaction DB (cascade check/ảnh/chat) rồi mới xoá thư mục ảnh.
  Future<void> deleteItem(String itemId) async {
    await _db.transaction((txn) async {
      await txn.delete('items', where: 'id = ?', whereArgs: [itemId]);
    });
    await _photos.deleteItemDir(itemId);
  }

  Future<void> _touchItemOfCheck(
    DatabaseExecutor txn,
    String checkId,
    int now,
  ) async {
    await txn.rawUpdate(
      'UPDATE items SET updated_at = ? '
      'WHERE id = (SELECT item_id FROM checks WHERE id = ?)',
      [now, checkId],
    );
  }

  static String _escapeLike(String s) =>
      s.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_');
}
