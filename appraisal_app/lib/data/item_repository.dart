import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../core/utils/clock.dart';
import '../core/utils/vi_normalize.dart';
import '../models/ai_validators.dart';
import '../models/check.dart';
import '../models/check_photo.dart';
import '../models/identify_result.dart';
import '../models/image_quality.dart';
import '../models/item.dart';
import '../models/json_reader.dart';
import '../models/status_filter.dart';
import 'photo_store.dart';

/// Hồ sơ kèm lượt kiểm tra mới nhất và ảnh đại diện, dùng cho danh sách.
class ItemSummary {
  const ItemSummary({
    required this.item,
    this.latestCheck,
    this.coverPhoto,
    this.errorMessage,
  });

  /// Dòng DB không đọc được: chỉ còn id + thông báo để người dùng xoá.
  factory ItemSummary.broken({
    required String itemId,
    required String message,
  }) => ItemSummary(
    item: Item(
      id: itemId,
      title: '',
      categoryId: '',
      notes: '',
      tags: const [],
      isFavorite: false,
      searchText: '',
      createdAt: 0,
      updatedAt: 0,
    ),
    errorMessage: message,
  );

  final Item item;
  final Check? latestCheck;
  final CheckPhoto? coverPhoto;

  /// Khác null = hồ sơ bị lỗi dữ liệu (xem [ItemSummary.broken]).
  final String? errorMessage;

  bool get isBroken => errorMessage != null;

  /// Chưa có lần kiểm tra nào hoàn tất.
  bool get isDraft => latestCheck?.isDraftLike ?? true;
}

/// Bộ lọc danh sách hồ sơ. Có `==`/`hashCode` để dùng làm khoá provider.
class ItemFilter {
  const ItemFilter({
    this.query = '',
    this.categoryId,
    this.favoritesOnly = false,
    this.status,
  });

  final String query;
  final String? categoryId;
  final bool favoritesOnly;
  final StatusFilter? status;

  bool get isEmpty =>
      query.trim().isEmpty &&
      categoryId == null &&
      !favoritesOnly &&
      status == null;

  ItemFilter copyWith({
    String? query,
    Object? categoryId = _keep,
    bool? favoritesOnly,
    Object? status = _keep,
  }) => ItemFilter(
    query: query ?? this.query,
    categoryId: identical(categoryId, _keep)
        ? this.categoryId
        : categoryId as String?,
    favoritesOnly: favoritesOnly ?? this.favoritesOnly,
    status: identical(status, _keep) ? this.status : status as StatusFilter?,
  );

  static const Object _keep = Object();

  @override
  bool operator ==(Object other) =>
      other is ItemFilter &&
      other.query == query &&
      other.categoryId == categoryId &&
      other.favoritesOnly == favoritesOnly &&
      other.status == status;

  @override
  int get hashCode => Object.hash(query, categoryId, favoritesOnly, status);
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
    final extra = await _identifyTerms(_db, itemId);
    await _db.update(
      'items',
      {
        'title': title.trim(),
        'notes': notes,
        'tags': jsonEncode(tags),
        'search_text': foldVietnamese([title, extra, ...tags].join(' ')),
        'updated_at': _clock.nowMs(),
      },
      where: 'id = ?',
      whereArgs: [itemId],
    );
  }

  /// Tên/khoa học/giống/hãng của lần nhận dạng mới nhất, để giữ trong `search_text`.
  Future<String> _identifyTerms(DatabaseExecutor db, String itemId) async {
    final rows = await db.query(
      'checks',
      columns: ['identify_json'],
      where: 'item_id = ? AND identify_json IS NOT NULL',
      whereArgs: [itemId],
      orderBy: 'created_at DESC, rowid DESC',
      limit: 1,
    );
    if (rows.isEmpty) return '';
    final raw = rows.first['identify_json'];
    if (raw is! String) return '';
    try {
      return identifySearchTerms(jsonDecode(raw));
    } on FormatException {
      return '';
    }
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
      await _tryDeleteFile(() => _photos.deletePhoto(check.itemId, fileName));
      rethrow;
    }
  }

  /// Lưu nhiều ảnh (ảnh bổ sung, không ô) trong MỘT transaction: hoặc đủ hết hoặc không
  /// ảnh nào; lỗi thì xoá mọi file đã ghi.
  Future<List<CheckPhoto>> addPhotos({
    required String checkId,
    required List<
      ({Uint8List bytes, int width, int height, ImageQuality quality})
    >
    photos,
  }) async {
    final check = await getCheck(checkId);
    if (check == null) {
      throw StateError('Không tìm thấy lượt kiểm tra để thêm ảnh.');
    }
    final now = _clock.nowMs();
    final written = <String>[];
    try {
      final ids = <String>[];
      for (final p in photos) {
        final id = _newId();
        written.add(
          await _photos.save(itemId: check.itemId, photoId: id, bytes: p.bytes),
        );
        ids.add(id);
      }
      return await _db.transaction((txn) async {
        final maxRow = await txn.rawQuery(
          'SELECT COALESCE(MAX(sort_order), -1) AS m FROM check_photos WHERE check_id = ?',
          [checkId],
        );
        final maxOrder = maxRow.first['m'];
        var order = (maxOrder is int ? maxOrder : -1) + 1;
        final out = <CheckPhoto>[];
        for (final (i, p) in photos.indexed) {
          final photo = CheckPhoto(
            id: ids[i],
            checkId: checkId,
            fileName: written[i],
            width: p.width,
            height: p.height,
            quality: p.quality,
            sortOrder: order++,
            createdAt: now,
          );
          await txn.insert('check_photos', photo.toRow());
          out.add(photo);
        }
        await txn.update(
          'checks',
          {'updated_at': now},
          where: 'id = ?',
          whereArgs: [checkId],
        );
        await _touchItemOfCheck(txn, checkId, now);
        return out;
      });
    } on Object {
      for (final f in written) {
        await _tryDeleteFile(() => _photos.deletePhoto(check.itemId, f));
      }
      rethrow;
    }
  }

  /// Xoá ảnh: DB trước, file sau. Lỗi xoá file là lỗi phụ (file mồ côi), không ném ra.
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
      await _tryDeleteFile(() => _photos.deletePhoto(itemId, fileName));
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
      try {
        result.add(await _summaryOf(row));
      } on DataFormatException catch (e) {
        // Một dòng hỏng không được làm mất cả danh sách.
        debugPrint('Hồ sơ lỗi dữ liệu: ${e.message}');
        result.add(
          ItemSummary.broken(
            itemId: '${row['id']}',
            message: 'Dữ liệu hồ sơ này bị hỏng và không đọc được.',
          ),
        );
      }
    }
    final status = filter.status;
    if (status == null) return result;
    return [
      for (final s in result)
        if (!s.isBroken &&
            status.matches(statusLabel: s.item.statusLabel, isDraft: s.isDraft))
          s,
    ];
  }

  /// Lượt kiểm tra đại diện: `latest_check_id` nếu đã xong (một bản nháp "kiểm tra lại"
  /// đang dở không được che kết quả cũ), ngược lại là lượt mới nhất.
  Future<ItemSummary> _summaryOf(Map<String, Object?> row) async {
    final item = Item.fromRow(row);
    final latestId = item.latestCheckId;
    Check? latest;
    if (latestId != null) {
      final c = await getCheck(latestId);
      if (c != null && c.state == CheckState.done && c.itemId == item.id) {
        latest = c;
      }
    }
    if (latest == null) {
      final checkRows = await _db.query(
        'checks',
        where: 'item_id = ?',
        whereArgs: [item.id],
        orderBy: 'created_at DESC, rowid DESC',
        limit: 1,
      );
      if (checkRows.isNotEmpty) latest = Check.fromRow(checkRows.first);
    }
    var photoRows = latest == null
        ? const <Map<String, Object?>>[]
        : await _db.query(
            'check_photos',
            where: 'check_id = ?',
            whereArgs: [latest.id],
            orderBy: 'sort_order ASC, created_at ASC',
            limit: 1,
          );
    if (photoRows.isEmpty) {
      photoRows = await _db.rawQuery(
        'SELECT p.* FROM check_photos p JOIN checks c ON c.id = p.check_id '
        'WHERE c.item_id = ? ORDER BY c.created_at DESC, p.sort_order ASC LIMIT 1',
        [item.id],
      );
    }
    return ItemSummary(
      item: item,
      latestCheck: latest,
      coverPhoto: photoRows.isEmpty
          ? null
          : CheckPhoto.fromRow(photoRows.first),
    );
  }

  /// Đổi trạng thái lượt kiểm tra (analyzing/failed/draft…).
  Future<void> setCheckState(String checkId, CheckState state) async {
    await _db.update(
      'checks',
      {'state': state.name, 'updated_at': _clock.nowMs()},
      where: 'id = ?',
      whereArgs: [checkId],
    );
  }

  /// Lưu kết quả nhận dạng (bước 1); trạng thái lượt kiểm tra không đổi.
  Future<void> saveIdentify(
    String checkId, {
    required Map<String, Object?> identifyJson,
    required String model,
    required String promptVersion,
  }) async {
    await _db.update(
      'checks',
      {
        'identify_json': jsonEncode(identifyJson),
        'model': model,
        'prompt_version': promptVersion,
        'updated_at': _clock.nowMs(),
      },
      where: 'id = ?',
      whereArgs: [checkId],
    );
  }

  /// Lưu kết quả phân tích đã qua policy và cập nhật tóm tắt của hồ sơ, trong một transaction.
  /// Tên hồ sơ chỉ được gán bằng [identifiedName] khi người dùng chưa tự đặt tên.
  Future<void> saveAnalysis({
    required String checkId,
    required Map<String, Object?> identifyJson,
    required Map<String, Object?> resultJson,
    required List<String> policyNotes,
    required String model,
    required String promptVersion,
    String? identifiedName,
    String? statusLabel,
    String searchTerms = '',
  }) async {
    final now = _clock.nowMs();
    await _db.transaction((txn) async {
      final n = await txn.update(
        'checks',
        {
          'state': CheckState.done.name,
          'identify_json': jsonEncode(identifyJson),
          'result_json': jsonEncode(resultJson),
          'policy_notes': jsonEncode(policyNotes),
          'model': model,
          'prompt_version': promptVersion,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [checkId],
      );
      if (n == 0) {
        throw StateError('Không tìm thấy lượt kiểm tra để lưu kết quả.');
      }
      final rows = await txn.rawQuery(
        'SELECT i.* FROM items i JOIN checks c ON c.item_id = i.id WHERE c.id = ?',
        [checkId],
      );
      if (rows.isEmpty) return;
      final item = Item.fromRow(rows.first);
      final name = identifiedName?.trim() ?? '';
      final title = item.title.trim().isEmpty && name.isNotEmpty
          ? name
          : item.title;
      await txn.update(
        'items',
        {
          'title': title,
          'status_label': statusLabel,
          'latest_check_id': checkId,
          'search_text': foldVietnamese(
            [title, searchTerms, ...item.tags].join(' '),
          ),
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [item.id],
      );
    });
  }

  /// Đổi danh mục của hồ sơ (sau khi AI nhận ra danh mục khác và người dùng đồng ý).
  Future<void> changeCategory(String itemId, String categoryId) async {
    await _db.update(
      'items',
      {'category_id': categoryId, 'updated_at': _clock.nowMs()},
      where: 'id = ?',
      whereArgs: [itemId],
    );
  }

  // ---- theo dõi theo thời gian (M3) ----

  /// Mọi lượt kiểm tra của hồ sơ, cũ → mới.
  Future<List<Check>> checksOfItem(String itemId) async {
    final rows = await _db.query(
      'checks',
      where: 'item_id = ?',
      whereArgs: [itemId],
      orderBy: 'created_at ASC, rowid ASC',
    );
    return [for (final r in rows) Check.fromRow(r)];
  }

  /// Mọi ảnh của hồ sơ, theo thứ tự lượt kiểm tra cũ → mới.
  Future<List<CheckPhoto>> photosOfItem(String itemId) async {
    final rows = await _db.rawQuery(
      'SELECT p.* FROM check_photos p JOIN checks c ON c.id = p.check_id '
      'WHERE c.item_id = ? ORDER BY c.created_at ASC, c.rowid ASC, p.sort_order ASC',
      [itemId],
    );
    return [for (final r in rows) CheckPhoto.fromRow(r)];
  }

  /// Lượt kiểm tra đang dở (nháp / đang phân tích / lỗi) mới nhất, nếu có.
  Future<Check?> pendingCheckOf(String itemId) async {
    final rows = await _db.query(
      'checks',
      where: 'item_id = ? AND state != ?',
      whereArgs: [itemId, CheckState.done.name],
      orderBy: 'created_at DESC, rowid DESC',
      limit: 1,
    );
    return rows.isEmpty ? null : Check.fromRow(rows.first);
  }

  /// Lượt đã xong ngay trước [checkId] (cùng hồ sơ), dùng cho so sánh.
  Future<Check?> previousDoneCheck(String checkId) async {
    final current = await getCheck(checkId);
    if (current == null) return null;
    final rows = await _db.query(
      'checks',
      where:
          'item_id = ? AND id != ? AND state = ? AND result_json IS NOT NULL '
          'AND created_at <= ?',
      whereArgs: [
        current.itemId,
        checkId,
        CheckState.done.name,
        current.createdAt,
      ],
      orderBy: 'created_at DESC, rowid DESC',
      limit: 1,
    );
    return rows.isEmpty ? null : Check.fromRow(rows.first);
  }

  /// "Kiểm tra lại" (PLAN §4.8): mở lại lượt đang dở nếu có; không thì tạo lượt nháp
  /// mới chép câu trả lời ngữ cảnh của lượt gần nhất, và nhận dạng cũ nếu cùng danh mục.
  Future<Check> startRecheck(String itemId) {
    // Đọc nháp dở + tạo nháp mới nằm cùng một transaction (được sqflite xếp hàng),
    // nên bấm đôi chỉ ra đúng một lượt nháp.
    return _db.transaction((txn) async {
      final pendingRows = await txn.query(
        'checks',
        where: 'item_id = ? AND state != ?',
        whereArgs: [itemId, CheckState.done.name],
        orderBy: 'created_at DESC, rowid DESC',
        limit: 1,
      );
      if (pendingRows.isNotEmpty) return Check.fromRow(pendingRows.first);
      final itemRows = await txn.query(
        'items',
        where: 'id = ?',
        whereArgs: [itemId],
      );
      if (itemRows.isEmpty) {
        throw const DataFormatException(
          'Không tìm thấy hồ sơ này. Có thể hồ sơ đã bị xoá.',
        );
      }
      final item = Item.fromRow(itemRows.first);
      final doneRows = await txn.query(
        'checks',
        where: 'item_id = ? AND state = ?',
        whereArgs: [itemId, CheckState.done.name],
        orderBy: 'created_at DESC, rowid DESC',
        limit: 1,
      );
      if (doneRows.isEmpty) {
        throw const DataFormatException(
          'Hồ sơ này chưa có kết quả để kiểm tra lại.',
        );
      }
      final base = Check.fromRow(doneRows.first);
      Map<String, Object?>? identifyJson;
      final stored = base.identifyJson;
      if (stored != null) {
        try {
          final id = parseIdentify(stored, fallbackCategoryId: item.categoryId);
          if (id.categoryId == item.categoryId) identifyJson = stored;
        } on FormatException {
          identifyJson = null; // nhận dạng cũ hỏng: để AI nhận dạng lại
        }
      }
      final now = _clock.nowMs();
      final check = Check(
        id: _newId(),
        itemId: itemId,
        state: CheckState.draft,
        contextAnswers: base.contextAnswers,
        identifyJson: identifyJson,
        createdAt: now,
        updatedAt: now,
      );
      await txn.insert('checks', check.toRow());
      await _touchItemOfCheck(txn, check.id, now);
      return check;
    });
  }

  /// Xoá một lượt kiểm tra (không phải lượt duy nhất): DB trước, file ảnh sau commit.
  /// Cập nhật `latest_check_id`, `status_label` và `search_text` của hồ sơ.
  Future<void> deleteCheck(String checkId) async {
    final check = await getCheck(checkId);
    if (check == null) return;
    final photos = await photosOfCheck(checkId);
    final now = _clock.nowMs();
    await _db.transaction((txn) async {
      final count = Sqflite.firstIntValue(
        await txn.rawQuery('SELECT COUNT(*) FROM checks WHERE item_id = ?', [
          check.itemId,
        ]),
      );
      if ((count ?? 0) <= 1) {
        throw const DataFormatException(
          'Không thể xoá lần kiểm tra duy nhất của hồ sơ. Hãy xoá cả hồ sơ.',
        );
      }
      await txn.delete(
        'check_photos',
        where: 'check_id = ?',
        whereArgs: [checkId],
      );
      await txn.delete('checks', where: 'id = ?', whereArgs: [checkId]);
      final rows = await txn.query(
        'checks',
        where: 'item_id = ?',
        whereArgs: [check.itemId],
        orderBy: 'created_at DESC, rowid DESC',
      );
      final remaining = [for (final r in rows) Check.fromRow(r)];
      final latest =
          remaining.where((c) => c.state == CheckState.done).firstOrNull ??
          remaining.first;
      String? label;
      final resultJson = latest.resultJson;
      if (latest.state == CheckState.done && resultJson != null) {
        try {
          label = parseAnalysis(resultJson).statusLabel;
        } on FormatException {
          label = null;
        }
      }
      final itemRows = await txn.query(
        'items',
        where: 'id = ?',
        whereArgs: [check.itemId],
      );
      if (itemRows.isEmpty) return;
      final item = Item.fromRow(itemRows.first);
      final terms = await _identifyTerms(txn, item.id);
      await txn.update(
        'items',
        {
          'latest_check_id': latest.id,
          'status_label': label,
          'search_text': foldVietnamese(
            [item.title, terms, ...item.tags].join(' '),
          ),
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [item.id],
      );
    });
    for (final p in photos) {
      await _tryDeleteFile(() => _photos.deletePhoto(check.itemId, p.fileName));
    }
  }

  /// Lưu kết quả ước giá (`price_json`) của lượt kiểm tra.
  Future<void> savePrice(String checkId, Map<String, Object?> priceJson) async {
    await _db.update(
      'checks',
      {'price_json': jsonEncode(priceJson), 'updated_at': _clock.nowMs()},
      where: 'id = ?',
      whereArgs: [checkId],
    );
  }

  /// Giá mua của quần áo; [price] null = xoá giá.
  Future<void> setPurchase(
    String itemId, {
    int? price,
    String? currency,
  }) async {
    await _db.update(
      'items',
      {
        'purchase_price': price,
        'purchase_currency': price == null ? null : currency,
        'updated_at': _clock.nowMs(),
      },
      where: 'id = ?',
      whereArgs: [itemId],
    );
  }

  /// Xoá hồ sơ: transaction DB (cascade check/ảnh/chat) rồi mới xoá thư mục ảnh.
  Future<void> deleteItem(String itemId) async {
    await _db.transaction((txn) async {
      await txn.delete('items', where: 'id = ?', whereArgs: [itemId]);
    });
    await _tryDeleteFile(() => _photos.deleteItemDir(itemId));
  }

  /// DB đã commit nên thất bại ở bước xoá file chỉ để lại file mồ côi, không làm hỏng thao tác.
  Future<void> _tryDeleteFile(Future<void> Function() delete) async {
    try {
      await delete();
    } on PhotoStoreException {
      rethrow; // đường dẫn ngoài thư mục ảnh là dấu hiệu dữ liệu bị xáo trộn, không nuốt
    } on Object catch (e) {
      debugPrint('Không xoá được file ảnh (bỏ qua): $e');
    }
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
