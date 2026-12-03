import 'dart:async';

import '../data/dao/book_dao.dart';
import '../domain/drive/chapter_normalizer.dart';
import '../domain/drive/drive_models.dart';
import '../domain/drive/drive_plan.dart';
import '../domain/importers/parsed_book.dart';
import '../domain/models/book.dart';

/// Kết quả kiểm tra nhanh (không tải nội dung) xem Drive có gì mới.
class DriveCheck {
  const DriveCheck({
    required this.bookId,
    required this.newChapters,
    required this.changedChapters,
  });

  final int bookId;
  final int newChapters;
  final int changedChapters;

  bool get hasUpdates => newChapters > 0 || changedChapters > 0;
}

/// Kết quả một lần nhập/đồng bộ.
class DriveSyncReport {
  const DriveSyncReport({
    required this.bookId,
    required this.added,
    required this.updated,
    required this.unchanged,
    required this.failed,
    required this.skipped,
    required this.isNewBook,
  });

  final int bookId;
  final int added;
  final int updated;
  final int unchanged;

  /// Số chương tải lỗi (sẽ được thử lại ở lần đồng bộ sau).
  final int failed;

  /// Số tệp bỏ qua vì không phải văn bản.
  final int skipped;
  final bool isNewBook;

  bool get nothingChanged => added == 0 && updated == 0;
}

typedef DriveProgress = void Function(int done, int total);

/// Tiến độ đồng bộ thư viện: đang xử lý truyện thứ [index] (từ 0) trên [total]
/// truyện, tên [title]; trong truyện đó đã tải [done]/[chapters] chương.
typedef LibraryProgress = void Function(
  String title,
  int index,
  int total,
  int done,
  int chapters,
);

/// Kết quả đồng bộ thư mục chung (mỗi thư mục con là một truyện).
class LibrarySyncReport {
  const LibrarySyncReport({
    required this.newBooks,
    required this.addedChapters,
    required this.updatedChapters,
    required this.failedChapters,
    required this.failedBooks,
    required this.syncedBookIds,
  });

  /// Tên các truyện mới được thêm vào thư viện.
  final List<String> newBooks;

  /// Chương mới của các truyện đã có (không tính chương của truyện mới).
  final int addedChapters;
  final int updatedChapters;
  final int failedChapters;

  /// Truyện không đồng bộ được (tên -> lý do).
  final Map<String, String> failedBooks;

  /// Truyện đã đồng bộ xong (để xóa dấu "có cập nhật").
  final List<int> syncedBookIds;

  bool get nothingChanged =>
      newBooks.isEmpty && addedChapters == 0 && updatedChapters == 0;
}

/// Kết quả đồng bộ mục lục một truyện (không tải nội dung chương chưa đọc).
class DriveIndexReport {
  const DriveIndexReport({
    required this.bookId,
    required this.addedStubs,
    required this.updatedDownloaded,
    required this.failedUpdates,
  });

  final int bookId;

  /// Số chương mới được thêm vào mục lục (chưa tải nội dung).
  final int addedStubs;

  /// Số chương đã tải trước đó được cập nhật lại do Drive thay đổi.
  final int updatedDownloaded;
  final int failedUpdates;

  bool get nothingChanged => addedStubs == 0 && updatedDownloaded == 0;
}

/// Kết quả tải offline các chương chưa tải của một truyện.
class DriveOfflineReport {
  const DriveOfflineReport({
    required this.bookId,
    required this.downloaded,
    required this.addedStubs,
    required this.updated,
    required this.failed,
    required this.skipped,
  });

  final int bookId;
  final int downloaded;
  final int addedStubs;
  final int updated;
  final int failed;
  final int skipped;

  bool get nothingChanged =>
      downloaded == 0 && addedStubs == 0 && updated == 0;
}

/// Nhập và đồng bộ truyện từ thư mục Google Drive.
class DriveSyncService {
  DriveSyncService(
    this._source,
    this._dao, {
    DateTime Function()? clock,
    this.concurrency = 4,
  }) : _clock = clock ?? DateTime.now;

  final DriveSource _source;
  final BookDao _dao;
  final DateTime Function() _clock;
  final int concurrency;

  /// Khử trùng lặp khi UI và prefetch cùng yêu cầu tải một chương.
  final Map<int, Future<Chapter?>> _inFlight = {};

  static const List<String> _textExtensions = [
    '.md',
    '.markdown',
    '.txt',
    '.text',
  ];

  /// Kiểm tra nhẹ: chỉ tải danh sách thư mục, không tải chương.
  Future<DriveCheck> check(Book book) async {
    final listing = await _source.listFolder(book.driveFolderId);
    final plan = DrivePlan.compute(
      listing.entries,
      await _stored(book.id),
      existingNumbers: await _dao.chapterNumbers(book.id),
    );
    return DriveCheck(
      bookId: book.id,
      newChapters: plan.added.length,
      changedChapters: plan.changed.length,
    );
  }

  /// Nhập thư mục lần đầu; nếu thư mục đã có trong thư viện thì đồng bộ.
  Future<DriveSyncReport> importFolder(
    String folderId, {
    DriveProgress? onProgress,
    CancelToken? cancel,
  }) async {
    final books = await _dao.listDriveBooks();
    final existing = books.where((b) => b.driveFolderId == folderId);
    return _run(
      folderId,
      existing.isEmpty ? null : existing.first.id,
      onProgress,
      cancel,
    );
  }

  /// Đồng bộ thư mục chung: mỗi thư mục con là một truyện. Thư mục mới được
  /// nhập thành truyện mới; truyện đã có được thêm chương mới, cập nhật chương
  /// đã sửa. Tệp nằm thẳng trong thư mục chung bị bỏ qua.
  ///
  /// [ignoredFolderIds]: thư mục truyện người dùng đã xóa khỏi thư viện.
  /// [thorough] = `false` (tự động khi mở app): chỉ tải chương chắc chắn mới
  /// hoặc đã sửa, bỏ qua chương có nhãn thời gian không chắc để tiết kiệm mạng.
  Future<LibrarySyncReport> syncLibrary(
    String rootFolderId, {
    Set<String> ignoredFolderIds = const {},
    bool thorough = true,
    LibraryProgress? onProgress,
    CancelToken? cancel,
  }) async {
    final root = await _source.listFolder(rootFolderId);
    cancel?.throwIfCancelled();
    final folders = root.entries
        .where((e) => e.isFolder && !ignoredFolderIds.contains(e.id))
        .toList();
    final byFolder = {
      for (final b in await _dao.listDriveBooks()) b.driveFolderId: b,
    };

    final newBooks = <String>[];
    final failedBooks = <String, String>{};
    final synced = <int>[];
    var added = 0, updated = 0, failedChapters = 0;
    for (var i = 0; i < folders.length; i++) {
      cancel?.throwIfCancelled();
      final folder = folders[i];
      final existing = byFolder[folder.id];
      final title = existing?.title ?? folder.title;
      onProgress?.call(title, i, folders.length, 0, 0);
      try {
        final r = await _run(
          folder.id,
          existing?.id,
          (d, t) => onProgress?.call(title, i, folders.length, d, t),
          cancel,
          includeAmbiguous: thorough,
        );
        synced.add(r.bookId);
        if (r.isNewBook) {
          newBooks.add(folder.title);
        } else {
          added += r.added;
        }
        updated += r.updated;
        failedChapters += r.failed;
      } on DriveCancelledException {
        rethrow;
      } on DriveEmptyFolderException {
        // Thư mục truyện chưa có chương: bỏ qua, lần sau xét lại.
      } catch (e) {
        failedBooks[title] = e.toString();
      }
    }
    return LibrarySyncReport(
      newBooks: newBooks,
      addedChapters: added,
      updatedChapters: updated,
      failedChapters: failedChapters,
      failedBooks: failedBooks,
      syncedBookIds: synced,
    );
  }

  /// Đồng bộ nhẹ thư mục chung (Đề xuất 1):
  /// - Chỉ đọc danh sách thư mục gốc (1 request) để thêm truyện mới dạng danh
  ///   mục (chưa tải chương nào).
  /// - Với các truyện đã có mục lục (`chapterCount > 0`), chỉ cập nhật mục lục
  ///   (thêm chương mới chưa tải) và cập nhật chương đã tải bị sửa.
  ///
  /// Nhờ đó khi cài mới app chỉ mất ~1 request và không tải toàn bộ chương.
  Future<LibrarySyncReport> syncCatalog(
    String rootFolderId, {
    Set<String> ignoredFolderIds = const {},
    bool checkExistingIndex = true,
    LibraryProgress? onProgress,
    CancelToken? cancel,
  }) async {
    final root = await _source.listFolder(rootFolderId);
    cancel?.throwIfCancelled();
    final folders = root.entries
        .where((e) => e.isFolder && !ignoredFolderIds.contains(e.id))
        .toList();

    final newBooks = await _dao.upsertDriveCatalog(
      [for (final f in folders) (id: f.id, title: f.title)],
      _clock(),
    );

    if (!checkExistingIndex) {
      return LibrarySyncReport(
        newBooks: newBooks,
        addedChapters: 0,
        updatedChapters: 0,
        failedChapters: 0,
        failedBooks: const {},
        syncedBookIds: const [],
      );
    }

    // Chỉ kiểm tra mục lục các truyện người dùng đã từng mở (đã có mục lục).
    final activeBooks = (await _dao.listDriveBooks())
        .where(
          (b) =>
              b.chapterCount > 0 && !ignoredFolderIds.contains(b.driveFolderId),
        )
        .toList();

    final failedBooks = <String, String>{};
    final synced = <int>[];
    var added = 0;
    var updated = 0;
    var failedChapters = 0;
    for (var i = 0; i < activeBooks.length; i++) {
      cancel?.throwIfCancelled();
      final book = activeBooks[i];
      onProgress?.call(book.title, i, activeBooks.length, 0, 0);
      try {
        final r = await syncBookIndex(book, cancel: cancel);
        synced.add(book.id);
        added += r.addedStubs;
        updated += r.updatedDownloaded;
        failedChapters += r.failedUpdates;
      } on DriveCancelledException {
        rethrow;
      } on DriveEmptyFolderException {
        // Bỏ qua thư mục trống.
      } catch (e) {
        failedBooks[book.title] = e.toString();
      }
    }
    return LibrarySyncReport(
      newBooks: newBooks,
      addedChapters: added,
      updatedChapters: updated,
      failedChapters: failedChapters,
      failedBooks: failedBooks,
      syncedBookIds: synced,
    );
  }

  /// Đồng bộ mục lục một truyện Drive (chỉ 1 request `listFolder`):
  /// thêm chương mới ở trạng thái chưa tải (`downloaded = 0`), và tải lại các
  /// chương đã tải nếu nhãn sửa trên Drive thay đổi chắc chắn.
  Future<DriveIndexReport> syncBookIndex(
    Book book, {
    CancelToken? cancel,
  }) async {
    final listing = await _source.listFolder(book.driveFolderId);
    cancel?.throwIfCancelled();
    final plan = DrivePlan.compute(
      listing.entries,
      await _stored(book.id),
      existingNumbers: await _dao.chapterNumbers(book.id),
    );
    if (plan.numbers.isEmpty) {
      throw const DriveEmptyFolderException();
    }

    final stubs = <ParsedChapter>[];
    for (final entry in plan.added) {
      if (!entry.isDoc && !isTextFileName(entry.title)) continue;
      stubs.add(
        ParsedChapter(
          number: plan.numbers[entry.id]!,
          title: ChapterNormalizer.stripExtension(entry.title),
          content: '',
          driveFileId: entry.id,
          driveModified: entry.modified,
          downloaded: false,
          driveIsDoc: entry.isDoc,
        ),
      );
    }
    final addedStubs = await _dao.insertChapterStubs(book.id, stubs, _clock());

    // Chỉ tải lại những chương đã tải nhưng bị sửa chắc chắn trên Drive.
    var updated = 0;
    var failed = 0;
    if (plan.changed.isNotEmpty) {
      final fetched = <ParsedChapter>[];
      await _forEachLimited(plan.changed, cancel, (entry) async {
        try {
          final file = await _source.fetchChapter(entry);
          cancel?.throwIfCancelled();
          final name = file.fileName;
          if (name.isNotEmpty && !isTextFileName(name)) return;
          final fallback = ChapterNormalizer.stripExtension(
            name.isEmpty ? entry.title : name,
          );
          final n = ChapterNormalizer.fromBytes(file.bytes, fallback);
          fetched.add(
            ParsedChapter(
              number: plan.numbers[entry.id]!,
              title: n.title,
              content: n.content,
              driveFileId: entry.id,
              contentHash: n.hash,
              driveModified: entry.modified,
              downloaded: true,
              driveIsDoc: entry.isDoc,
            ),
          );
        } on DriveCancelledException {
          rethrow;
        } catch (_) {
          failed++;
        }
      });
      if (fetched.isNotEmpty) {
        final r = await _dao.upsertParsed(
          ParsedBook(
            title: book.title,
            sourceType: SourceType.drive,
            driveFolderId: book.driveFolderId,
            chapters: fetched,
          ),
          _clock(),
        );
        updated = r.updated;
      }
    }

    return DriveIndexReport(
      bookId: book.id,
      addedStubs: addedStubs,
      updatedDownloaded: updated,
      failedUpdates: failed,
    );
  }

  /// Đảm bảo nội dung một chương đã có trên máy; nếu chưa tải thì tải ngay từ Drive.
  Future<Chapter?> ensureChapterDownloaded(
    ChapterInfo chapter, {
    CancelToken? cancel,
  }) async {
    if (chapter.downloaded || chapter.driveFileId.isEmpty) {
      return _dao.getChapter(chapter.id);
    }
    final pending = _inFlight[chapter.id];
    if (pending != null) return pending;

    final future = _inFlight.putIfAbsent(
      chapter.id,
      () => _fetchAndSaveSingle(chapter, cancel: cancel),
    );
    try {
      return await future;
    } finally {
      if (identical(_inFlight[chapter.id], future)) {
        unawaited(_inFlight.remove(chapter.id));
      }
    }
  }

  /// Phiên bản nhận [chapterId] (dùng cho TTS khi tự chuyển chương).
  Future<Chapter?> ensureChapterById(
    int chapterId, {
    CancelToken? cancel,
  }) async {
    final chapter = await _dao.getChapter(chapterId);
    if (chapter == null) return null;
    if (chapter.info.downloaded || chapter.info.driveFileId.isEmpty) {
      return chapter;
    }
    return ensureChapterDownloaded(chapter.info, cancel: cancel);
  }

  Future<Chapter?> _fetchAndSaveSingle(
    ChapterInfo chapter, {
    CancelToken? cancel,
  }) async {
    final entry = DriveEntry(
      id: chapter.driveFileId,
      title: chapter.title,
      isDoc: chapter.driveIsDoc,
    );
    final file = await _source.fetchChapter(entry);
    cancel?.throwIfCancelled();
    final name = file.fileName;
    if (name.isNotEmpty && !isTextFileName(name)) {
      throw DriveException('Tệp "$name" không phải văn bản chương.');
    }
    final fallback = ChapterNormalizer.stripExtension(
      name.isEmpty ? chapter.title : name,
    );
    final n = ChapterNormalizer.fromBytes(file.bytes, fallback);
    final wordCount = n.content
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .length;
    await _dao.saveChapterContent(
      chapter.id,
      title: n.title,
      content: n.content,
      wordCount: wordCount,
      contentHash: n.hash,
    );
    return _dao.getChapter(chapter.id);
  }

  /// Tải ngầm trước tối đa [count] chương kế tiếp chưa tải để đọc/TTS mượt mà.
  /// Lỗi mạng được bỏ qua để không gián đoạn việc đọc.
  Future<void> prefetchAround(
    int bookId,
    int currentChapterNumber, {
    int count = 4,
  }) async {
    if (count <= 0) return;
    final next = await _dao.undownloadedDriveChapters(
      bookId,
      fromNumber: currentChapterNumber + 1,
      limit: count,
    );
    for (final c in next) {
      try {
        await ensureChapterDownloaded(c);
      } catch (_) {
        // Mất mạng hoặc Drive giới hạn: dừng prefetch, lần sau tải tiếp.
        break;
      }
    }
  }

  /// Tải offline các chương chưa tải của một truyện (có lưu từng chương ngay
  /// khi tải xong để nếu hủy hoặc mất mạng giữa chừng không phải tải lại).
  Future<DriveOfflineReport> downloadOffline(
    Book book, {
    int? fromChapterNumber,
    int? limit,
    DriveProgress? onProgress,
    CancelToken? cancel,
  }) async {
    final idx = await syncBookIndex(book, cancel: cancel);
    cancel?.throwIfCancelled();

    final queue = await _dao.undownloadedDriveChapters(
      book.id,
      fromNumber: fromChapterNumber,
      limit: limit,
    );
    var downloaded = 0;
    var failed = 0;
    var skipped = 0;
    var done = 0;
    onProgress?.call(0, queue.length);

    await _forEachLimited(queue, cancel, (chapter) async {
      try {
        await ensureChapterDownloaded(chapter, cancel: cancel);
        downloaded++;
      } on DriveCancelledException {
        rethrow;
      } on DriveException catch (e) {
        if (e.message.contains('không phải văn bản')) {
          skipped++;
        } else {
          failed++;
        }
      } catch (_) {
        failed++;
      }
      done++;
      onProgress?.call(done, queue.length);
    });

    return DriveOfflineReport(
      bookId: book.id,
      downloaded: downloaded,
      addedStubs: idx.addedStubs,
      updated: idx.updatedDownloaded,
      failed: failed + idx.failedUpdates,
      skipped: skipped,
    );
  }

  /// Đồng bộ ngay: thêm chương mới, cập nhật chương đổi nội dung.
  Future<DriveSyncReport> syncBook(
    Book book, {
    DriveProgress? onProgress,
    CancelToken? cancel,
  }) => _run(book.driveFolderId, book.id, onProgress, cancel);

  Future<List<StoredChapterRef>> _stored(int bookId) async => [
    for (final c in await _dao.driveChapters(bookId))
      StoredChapterRef(
        fileId: c.fileId,
        number: c.number,
        modified: c.modified,
        hash: c.hash,
        downloaded: c.downloaded,
      ),
  ];

  Future<DriveSyncReport> _run(
    String folderId,
    int? bookId,
    DriveProgress? onProgress,
    CancelToken? cancel, {
    bool includeAmbiguous = true,
  }) async {
    final listing = await _source.listFolder(folderId);
    cancel?.throwIfCancelled();
    final plan = DrivePlan.compute(
      listing.entries,
      bookId == null ? const [] : await _stored(bookId),
      existingNumbers: bookId == null
          ? const {}
          : await _dao.chapterNumbers(bookId),
    );
    if (bookId == null && plan.numbers.isEmpty) {
      throw const DriveEmptyFolderException();
    }

    final toFetch = plan.toFetch(includeAmbiguous: includeAmbiguous);
    final chapters = <ParsedChapter>[];
    var failed = 0;
    var skipped = 0;
    var done = 0;
    Object? firstError;
    onProgress?.call(0, toFetch.length);

    await _forEachLimited(toFetch, cancel, (entry) async {
      try {
        final file = await _source.fetchChapter(entry);
        cancel?.throwIfCancelled();
        final name = file.fileName;
        if (name.isNotEmpty && !isTextFileName(name)) {
          skipped++;
        } else {
          final fallback = ChapterNormalizer.stripExtension(
            name.isEmpty ? entry.title : name,
          );
          final n = ChapterNormalizer.fromBytes(file.bytes, fallback);
          chapters.add(
            ParsedChapter(
              number: plan.numbers[entry.id]!,
              title: n.title,
              content: n.content,
              driveFileId: entry.id,
              contentHash: n.hash,
              driveModified: entry.modified,
              downloaded: true,
              driveIsDoc: entry.isDoc,
            ),
          );
        }
      } on DriveCancelledException {
        rethrow;
      } catch (e) {
        failed++;
        firstError ??= e;
      }
      done++;
      onProgress?.call(done, toFetch.length);
    });
    cancel?.throwIfCancelled();

    if (chapters.isEmpty && bookId == null) {
      final err = firstError;
      if (err is DriveException) throw err;
      if (err == null) throw const DriveEmptyFolderException();
      throw DriveException('Không tải được chương nào: $err');
    }
    if (chapters.isEmpty) {
      if (bookId != null) await _dao.touchDriveSynced(bookId, _clock());
      return DriveSyncReport(
        bookId: bookId!,
        added: 0,
        updated: 0,
        unchanged: plan.unchanged.length,
        failed: failed,
        skipped: skipped,
        isNewBook: false,
      );
    }

    chapters.sort((a, b) => a.number.compareTo(b.number));
    final result = await _dao.upsertParsed(
      ParsedBook(
        title: listing.folderName.isEmpty
            ? 'Truyện từ Google Drive'
            : listing.folderName,
        sourceType: SourceType.drive,
        driveFolderId: folderId,
        chapters: chapters,
      ),
      _clock(),
    );
    return DriveSyncReport(
      bookId: result.bookId,
      added: result.added,
      updated: result.updated,
      unchanged: result.unchanged + plan.unchanged.length,
      failed: failed,
      skipped: skipped,
      isNewBook: !result.isUpdate,
    );
  }

  static bool isTextFileName(String name) {
    final lower = name.toLowerCase();
    final dot = lower.lastIndexOf('.');
    if (dot < 0 || lower.length - dot > 10) return true;
    return _textExtensions.contains(lower.substring(dot));
  }

  Future<void> _forEachLimited<T>(
    List<T> items,
    CancelToken? cancel,
    Future<void> Function(T item) action,
  ) async {
    var next = 0;
    Future<void> worker() async {
      while (next < items.length) {
        cancel?.throwIfCancelled();
        final item = items[next++];
        await action(item);
      }
    }

    final n = concurrency.clamp(1, items.isEmpty ? 1 : items.length);
    await Future.wait([for (var i = 0; i < n; i++) worker()]);
  }
}
