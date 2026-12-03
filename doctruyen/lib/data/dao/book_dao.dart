import 'package:sqflite/sqflite.dart';

import '../../core/constants/app_constants.dart';
import '../../domain/importers/parsed_book.dart';
import '../../domain/models/book.dart';
import '../../domain/stats/stats_aggregator.dart';
import '../database/app_database.dart';

/// Kết quả nhập/cập nhật một truyện.
class ImportResult {
  const ImportResult({
    required this.bookId,
    required this.isUpdate,
    required this.added,
    required this.updated,
    required this.unchanged,
  });

  final int bookId;
  final bool isUpdate;
  final int added;
  final int updated;
  final int unchanged;
}

/// Chương đã lưu kèm dấu vết nguồn Drive.
class StoredDriveChapter {
  const StoredDriveChapter({
    required this.fileId,
    required this.number,
    required this.hash,
    required this.modified,
    this.downloaded = true,
    this.isDoc = false,
  });

  final String fileId;
  final int number;
  final String hash;
  final String modified;
  final bool downloaded;
  final bool isDoc;
}

class BookDao {
  BookDao(this._database);

  final AppDatabase _database;

  Database get _db => _database.db;

  static const String _bookSelect = '''
SELECT b.*,
  (SELECT COUNT(*) FROM chapters c WHERE c.book_id = b.id) AS chapter_count,
  (SELECT COUNT(*) FROM chapters c WHERE c.book_id = b.id AND c.downloaded = 1) AS downloaded_count,
  CASE WHEN b.last_chapter_id IS NULL THEN 0 ELSE
    ((SELECT COUNT(*) FROM chapters c WHERE c.book_id = b.id AND c.number <
        (SELECT number FROM chapters WHERE id = b.last_chapter_id))
      + b.last_fraction) * 1.0
    / MAX(1, (SELECT COUNT(*) FROM chapters c WHERE c.book_id = b.id))
  END AS progress
FROM books b''';

  Future<List<Book>> listBooks() async {
    final rows = await _db.rawQuery(_bookSelect);
    return rows.map(Book.fromMap).toList();
  }

  Future<Book?> getBook(int id) async {
    final rows = await _db.rawQuery('$_bookSelect WHERE b.id = ?', [id]);
    return rows.isEmpty ? null : Book.fromMap(rows.first);
  }

  /// Truyện nhập từ Drive (có id thư mục).
  Future<List<Book>> listDriveBooks() async {
    final rows = await _db.rawQuery(
      "$_bookSelect WHERE b.drive_folder_id <> ''",
    );
    return rows.map(Book.fromMap).toList();
  }

  /// Dấu vết Drive của từng chương đã lưu (chỉ chương có id tệp).
  Future<List<StoredDriveChapter>> driveChapters(int bookId) async {
    final rows = await _db.query(
      Tables.chapters,
      columns: [
        'number',
        'drive_file_id',
        'content_hash',
        'drive_modified',
        'downloaded',
        'drive_is_doc',
      ],
      where: "book_id = ? AND drive_file_id <> ''",
      whereArgs: [bookId],
    );
    return rows
        .map(
          (r) => StoredDriveChapter(
            fileId: r['drive_file_id']! as String,
            number: r['number']! as int,
            hash: r['content_hash']! as String,
            modified: r['drive_modified']! as String,
            downloaded: (r['downloaded'] as int? ?? 1) == 1,
            isDoc: (r['drive_is_doc'] as int? ?? 0) == 1,
          ),
        )
        .toList();
  }

  /// Mọi số chương hiện có (kể cả chương không còn trên Drive).
  Future<Set<int>> chapterNumbers(int bookId) async {
    final rows = await _db.query(
      Tables.chapters,
      columns: ['number'],
      where: 'book_id = ?',
      whereArgs: [bookId],
    );
    return rows.map((r) => r['number']! as int).toSet();
  }

  Future<void> touchDriveSynced(int bookId, DateTime now) => _db.update(
    Tables.books,
    {'drive_synced_at': now.millisecondsSinceEpoch},
    where: 'id = ?',
    whereArgs: [bookId],
  );

  Future<void> deleteBook(int id) =>
      _db.delete(Tables.books, where: 'id = ?', whereArgs: [id]);

  Future<List<Arc>> listArcs(int bookId) async {
    final rows = await _db.query(
      Tables.arcs,
      where: 'book_id = ?',
      whereArgs: [bookId],
      orderBy: 'from_number',
    );
    return rows
        .map(
          (r) => Arc(
            name: r['name']! as String,
            from: r['from_number']! as int,
            to: r['to_number']! as int,
          ),
        )
        .toList();
  }

  static const _infoColumns = [
    'id',
    'book_id',
    'number',
    'title',
    'finished',
    'word_count',
    'downloaded',
    'drive_file_id',
    'drive_is_doc',
  ];

  Future<List<ChapterInfo>> listChapters(int bookId) async {
    final rows = await _db.query(
      Tables.chapters,
      columns: _infoColumns,
      where: 'book_id = ?',
      whereArgs: [bookId],
      orderBy: 'number',
    );
    return rows.map(ChapterInfo.fromMap).toList();
  }

  Future<Chapter?> getChapter(int id) async {
    final rows = await _db.query(
      Tables.chapters,
      where: 'id = ?',
      whereArgs: [id],
    );
    if (rows.isEmpty) return null;
    return Chapter(
      info: ChapterInfo.fromMap(rows.first),
      content: rows.first['content']! as String,
    );
  }

  Future<ChapterInfo?> firstChapter(int bookId) async {
    final rows = await _db.query(
      Tables.chapters,
      columns: _infoColumns,
      where: 'book_id = ?',
      whereArgs: [bookId],
      orderBy: 'number',
      limit: 1,
    );
    return rows.isEmpty ? null : ChapterInfo.fromMap(rows.first);
  }

  /// Chương liền sau/trước theo số chương ([forward] = true là sau).
  Future<ChapterInfo?> neighbour(int chapterId, {required bool forward}) async {
    final op = forward ? '>' : '<';
    final order = forward ? 'ASC' : 'DESC';
    final rows = await _db.rawQuery(
      'SELECT ${_infoColumns.join(', ')} FROM chapters '
      'WHERE book_id = (SELECT book_id FROM chapters WHERE id = ?) '
      'AND number $op (SELECT number FROM chapters WHERE id = ?) '
      'ORDER BY number $order LIMIT 1',
      [chapterId, chapterId],
    );
    return rows.isEmpty ? null : ChapterInfo.fromMap(rows.first);
  }

  /// Duyệt nội dung từng nhóm chương đã tải (dùng cho tìm kiếm trong truyện).
  Future<List<Chapter>> chaptersWithContent(
    int bookId, {
    int offset = 0,
    int limit = 20,
  }) async {
    final rows = await _db.query(
      Tables.chapters,
      where: 'book_id = ? AND downloaded = 1',
      whereArgs: [bookId],
      orderBy: 'number',
      limit: limit,
      offset: offset,
    );
    return rows
        .map(
          (r) => Chapter(
            info: ChapterInfo.fromMap(r),
            content: r['content']! as String,
          ),
        )
        .toList();
  }

  /// Thêm nhanh các truyện mới từ danh mục Drive (chưa tải mục lục/chương).
  /// Trả về danh sách tên các truyện mới được thêm.
  Future<List<String>> upsertDriveCatalog(
    List<({String id, String title})> folders,
    DateTime now,
  ) {
    return _db.transaction((txn) async {
      final addedNames = <String>[];
      for (final f in folders) {
        final title = f.title.trim().isEmpty
            ? 'Truyện từ Google Drive'
            : f.title.trim();
        var existing = await txn.query(
          Tables.books,
          columns: ['id'],
          where: 'drive_folder_id = ?',
          whereArgs: [f.id],
        );
        if (existing.isEmpty) {
          existing = await txn.query(
            Tables.books,
            columns: ['id'],
            where: "title = ? AND volume = ''",
            whereArgs: [title],
          );
          if (existing.isNotEmpty) {
            await txn.update(
              Tables.books,
              {'drive_folder_id': f.id},
              where: 'id = ?',
              whereArgs: [existing.first['id']],
            );
          }
        }
        if (existing.isEmpty) {
          await txn.insert(Tables.books, {
            'title': title,
            'volume': '',
            'author': '',
            'source_type': SourceType.drive.name,
            'created_at': now.millisecondsSinceEpoch,
            'drive_folder_id': f.id,
          });
          addedNames.add(title);
        }
      }
      return addedNames;
    });
  }

  /// Lưu danh sách chương mới ở dạng mục lục (chưa tải nội dung, `downloaded = 0`).
  /// Không ghi đè nội dung các chương đã tải. Trả về số chương mới thêm.
  Future<int> insertChapterStubs(
    int bookId,
    List<ParsedChapter> stubs,
    DateTime now,
  ) {
    return _db.transaction((txn) async {
      final existing = <int>{};
      for (final r in await txn.query(
        Tables.chapters,
        columns: ['number'],
        where: 'book_id = ?',
        whereArgs: [bookId],
      )) {
        existing.add(r['number']! as int);
      }
      var added = 0;
      for (final c in stubs) {
        if (existing.contains(c.number)) continue;
        await txn.insert(Tables.chapters, {
          'book_id': bookId,
          'number': c.number,
          'title': c.title,
          'content': '',
          'word_count': 0,
          'drive_file_id': c.driveFileId,
          'content_hash': '',
          'drive_modified': c.driveModified,
          'downloaded': 0,
          'drive_is_doc': c.driveIsDoc ? 1 : 0,
        });
        existing.add(c.number);
        added++;
      }
      await txn.update(
        Tables.books,
        {'drive_synced_at': now.millisecondsSinceEpoch},
        where: 'id = ?',
        whereArgs: [bookId],
      );
      return added;
    });
  }

  /// Lưu nội dung vừa tải về cho một chương có sẵn trong DB.
  Future<void> saveChapterContent(
    int chapterId, {
    required String title,
    required String content,
    required int wordCount,
    required String contentHash,
    String? driveModified,
  }) async {
    await _db.update(
      Tables.chapters,
      {
        'title': title,
        'content': content,
        'word_count': wordCount,
        'content_hash': contentHash,
        'drive_modified': ?driveModified,
        'downloaded': 1,
      },
      where: 'id = ?',
      whereArgs: [chapterId],
    );
  }

  /// Các chương Drive chưa tải nội dung, sắp theo số chương tăng dần.
  Future<List<ChapterInfo>> undownloadedDriveChapters(
    int bookId, {
    int? fromNumber,
    int? limit,
  }) async {
    final where = StringBuffer(
      "book_id = ? AND downloaded = 0 AND drive_file_id <> ''",
    );
    final args = <Object?>[bookId];
    if (fromNumber != null) {
      where.write(' AND number >= ?');
      args.add(fromNumber);
    }
    final rows = await _db.query(
      Tables.chapters,
      columns: _infoColumns,
      where: where.toString(),
      whereArgs: args,
      orderBy: 'number ASC',
      limit: limit,
    );
    return rows.map(ChapterInfo.fromMap).toList();
  }

  /// Tạo mới một truyện viết bằng AI (tự thêm hậu tố nếu trùng tên).
  Future<int> createAiBook({
    required String title,
    String author = 'Gemini AI',
    String aiContext = '',
    String aiStyle = '',
    required DateTime now,
  }) {
    return _db.transaction((txn) async {
      final base = title.trim().isEmpty ? 'Truyện AI mới' : title.trim();
      var candidate = base;
      var suffix = 2;
      while (true) {
        final dup = await txn.query(
          Tables.books,
          columns: ['id'],
          where: "title = ? AND volume = ''",
          whereArgs: [candidate],
        );
        if (dup.isEmpty) break;
        candidate = '$base ($suffix)';
        suffix++;
      }
      return txn.insert(Tables.books, {
        'title': candidate,
        'volume': '',
        'author': author,
        'source_type': SourceType.ai.name,
        'created_at': now.millisecondsSinceEpoch,
        'ai_context': aiContext,
        'ai_style': aiStyle,
      });
    });
  }

  /// Cập nhật hồ sơ truyện (Story Bible) và phong cách AI.
  Future<void> updateAiMeta(
    int bookId, {
    String? aiContext,
    String? aiStyle,
  }) async {
    final values = <String, Object?>{
      'ai_context': ?aiContext,
      'ai_style': ?aiStyle,
    };
    if (values.isEmpty) return;
    await _db.update(
      Tables.books,
      values,
      where: 'id = ?',
      whereArgs: [bookId],
    );
  }

  /// Số chương tiếp theo để viết thêm cho truyện.
  Future<int> nextChapterNumber(int bookId) async {
    final rows = await _db.rawQuery(
      'SELECT MAX(number) AS m FROM chapters WHERE book_id = ?',
      [bookId],
    );
    final m = rows.first['m'] as int?;
    return (m ?? 0) + 1;
  }

  /// Lấy [limit] chương gần nhất đã tải (sắp theo thứ tự chương tăng dần)
  /// để cung cấp ngữ cảnh viết tiếp cho AI.
  Future<List<Chapter>> recentChapters(int bookId, {int limit = 2}) async {
    final rows = await _db.query(
      Tables.chapters,
      where: 'book_id = ? AND downloaded = 1',
      whereArgs: [bookId],
      orderBy: 'number DESC',
      limit: limit,
    );
    return rows
        .map(
          (r) => Chapter(
            info: ChapterInfo.fromMap(r),
            content: r['content']! as String,
          ),
        )
        .toList()
        .reversed
        .toList();
  }

  /// Lưu một chương do AI viết (thêm mới hoặc ghi đè nếu cùng số chương).
  /// Trả về `chapterId`.
  Future<int> saveAiChapter(
    int bookId, {
    required int number,
    required String title,
    required String content,
  }) {
    final wordCount = content
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .length;
    return _db.transaction((txn) async {
      final existing = await txn.query(
        Tables.chapters,
        columns: ['id'],
        where: 'book_id = ? AND number = ?',
        whereArgs: [bookId, number],
      );
      if (existing.isNotEmpty) {
        final id = existing.first['id']! as int;
        await txn.update(
          Tables.chapters,
          {
            'title': title,
            'content': content,
            'word_count': wordCount,
            'downloaded': 1,
          },
          where: 'id = ?',
          whereArgs: [id],
        );
        return id;
      }
      return txn.insert(Tables.chapters, {
        'book_id': bookId,
        'number': number,
        'title': title,
        'content': content,
        'word_count': wordCount,
        'downloaded': 1,
      });
    });
  }

  Future<void> saveProgress({
    required int bookId,
    required int chapterId,
    required int paragraph,
    required double fraction,
    required DateTime now,
  }) async {
    await _db.update(
      Tables.books,
      {
        'last_chapter_id': chapterId,
        'last_paragraph': paragraph,
        'last_fraction': fraction.clamp(0.0, 1.0),
        'last_read_at': now.millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [bookId],
    );
  }

  /// Đánh dấu đã đọc xong; lần đầu thì cộng vào thống kê của ngày [now].
  Future<bool> markFinished(int chapterId, DateTime now) {
    return _db.transaction((txn) async {
      final n = await txn.update(
        Tables.chapters,
        {'finished': 1},
        where: 'id = ? AND finished = 0',
        whereArgs: [chapterId],
      );
      if (n == 0) return false;
      final rows = await txn.query(
        Tables.chapters,
        columns: ['book_id'],
        where: 'id = ?',
        whereArgs: [chapterId],
      );
      final bookId = rows.first['book_id']! as int;
      final day = StatsAggregator.dayKey(now);
      final u = await txn.rawUpdate(
        'UPDATE reading_stats SET chapters_finished = chapters_finished + 1 '
        'WHERE day = ? AND book_id = ?',
        [day, bookId],
      );
      if (u == 0) {
        await txn.insert(Tables.readingStats, {
          'day': day,
          'book_id': bookId,
          'chapters_finished': 1,
        });
      }
      return true;
    });
  }

  /// Thêm mới hoặc cập nhật truyện (khớp theo tiêu đề + quyển).
  ///
  /// Cập nhật: thêm chương mới, sửa chương đổi nội dung (giữ nguyên `id` chương
  /// nên tiến độ, dấu trang, thống kê vẫn còn). Chương không còn trong gói mới
  /// được giữ lại. Danh sách hồi (arc) được thay mới.
  Future<ImportResult> upsertParsed(ParsedBook parsed, DateTime now) {
    return _db.transaction((txn) async {
      final isDrive = parsed.driveFolderId.isNotEmpty;
      // Truyện Drive khớp theo id thư mục trước (đổi tên thư mục vẫn đúng truyện).
      var existing = isDrive
          ? await txn.query(
              Tables.books,
              columns: ['id'],
              where: 'drive_folder_id = ?',
              whereArgs: [parsed.driveFolderId],
            )
          : <Map<String, Object?>>[];
      if (existing.isEmpty) {
        existing = await txn.query(
          Tables.books,
          columns: ['id'],
          where: 'title = ? AND volume = ?',
          whereArgs: [parsed.title, parsed.volume],
        );
      }
      final isUpdate = existing.isNotEmpty;
      final int bookId;
      if (isUpdate) {
        bookId = existing.first['id']! as int;
        if (isDrive) {
          await txn.update(
            Tables.books,
            {
              'drive_folder_id': parsed.driveFolderId,
              'drive_synced_at': now.millisecondsSinceEpoch,
            },
            where: 'id = ?',
            whereArgs: [bookId],
          );
        }
        if (parsed.author.isNotEmpty) {
          await txn.update(
            Tables.books,
            {'author': parsed.author},
            where: 'id = ?',
            whereArgs: [bookId],
          );
        }
      } else {
        bookId = await txn.insert(Tables.books, {
          'title': parsed.title,
          'volume': parsed.volume,
          'author': parsed.author,
          'source_type': parsed.sourceType.name,
          'created_at': now.millisecondsSinceEpoch,
          if (isDrive) 'drive_folder_id': parsed.driveFolderId,
          if (isDrive) 'drive_synced_at': now.millisecondsSinceEpoch,
        });
      }

      final old = <int, Map<String, Object?>>{};
      for (final r in await txn.query(
        Tables.chapters,
        columns: [
          'id',
          'number',
          'title',
          'content',
          'drive_file_id',
          'content_hash',
          'drive_modified',
          'downloaded',
          'drive_is_doc',
        ],
        where: 'book_id = ?',
        whereArgs: [bookId],
      )) {
        old[r['number']! as int] = r;
      }

      var added = 0;
      var updated = 0;
      var unchanged = 0;
      for (final c in parsed.chapters) {
        final o = old[c.number];
        final isDocInt = c.driveIsDoc ? 1 : 0;
        final dlInt = c.downloaded ? 1 : 0;
        if (o == null) {
          await txn.insert(Tables.chapters, {
            'book_id': bookId,
            'number': c.number,
            'title': c.title,
            'content': c.content,
            'word_count': c.wordCount,
            'drive_file_id': c.driveFileId,
            'content_hash': c.contentHash,
            'drive_modified': c.driveModified,
            'downloaded': dlInt,
            'drive_is_doc': isDocInt,
          });
          added++;
        } else if ((o['downloaded'] as int? ?? 1) == 0 && c.downloaded ||
            o['content'] != c.content ||
            o['title'] != c.title) {
          await txn.update(
            Tables.chapters,
            {
              'title': c.title,
              'content': c.content,
              'word_count': c.wordCount,
              'drive_file_id': c.driveFileId,
              'content_hash': c.contentHash,
              'drive_modified': c.driveModified,
              'downloaded': dlInt,
              'drive_is_doc': isDocInt,
            },
            where: 'id = ?',
            whereArgs: [o['id']],
          );
          updated++;
        } else {
          // Nội dung không đổi: chỉ làm mới dấu vết Drive (nhãn sửa, băm).
          if (c.driveFileId.isNotEmpty &&
              (o['drive_file_id'] != c.driveFileId ||
                  o['content_hash'] != c.contentHash ||
                  o['drive_modified'] != c.driveModified ||
                  (o['drive_is_doc'] as int? ?? 0) != isDocInt)) {
            await txn.update(
              Tables.chapters,
              {
                'drive_file_id': c.driveFileId,
                'content_hash': c.contentHash,
                'drive_modified': c.driveModified,
                'drive_is_doc': isDocInt,
              },
              where: 'id = ?',
              whereArgs: [o['id']],
            );
          }
          unchanged++;
        }
      }

      if (parsed.arcs.isNotEmpty || !isUpdate) {
        await txn.delete(
          Tables.arcs,
          where: 'book_id = ?',
          whereArgs: [bookId],
        );
        for (final a in parsed.arcs) {
          await txn.insert(Tables.arcs, {
            'book_id': bookId,
            'name': a.name,
            'from_number': a.from,
            'to_number': a.to,
          });
        }
      }
      return ImportResult(
        bookId: bookId,
        isUpdate: isUpdate,
        added: added,
        updated: updated,
        unchanged: unchanged,
      );
    });
  }
}
