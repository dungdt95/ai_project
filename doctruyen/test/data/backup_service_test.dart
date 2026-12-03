import 'dart:typed_data';

import 'package:doctruyen/data/dao/book_dao.dart';
import 'package:doctruyen/data/dao/bookmark_dao.dart';
import 'package:doctruyen/data/database/app_database.dart';
import 'package:doctruyen/domain/ai/story_bible.dart';
import 'package:doctruyen/services/backup_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late AppDatabase db;
  late BookDao bookDao;
  late BookmarkDao bookmarkDao;
  late SharedPreferences prefs;
  late BackupService svc;
  final now = DateTime(2026, 12, 3, 16, 5);

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'readingFontSize': 20.0,
      'geminiModel': 'gemini-flash-lite-latest',
      'geminiApiKey': 'SECRET_KEY',
      'driveIgnoredFolders': ['IGNORED_1'],
    });
    prefs = await SharedPreferences.getInstance();
    db = await AppDatabase.openInMemory();
    bookDao = BookDao(db);
    bookmarkDao = BookmarkDao(db);
    svc = BackupService(db, prefs, clock: () => now);
  });

  tearDown(() => db.close());

  test('xuất và phục hồi giữ nguyên truyện AI, Hồ sơ, tiến độ, dấu trang, cài đặt', () async {
    const bible = StoryBible(
      idea: 'Ý tưởng gốc',
      setting: 'Bối cảnh Cửu Châu',
      characters: 'Lâm Phong',
      outline: 'Hồi 1',
      summary: 'Chương 1: Khởi đầu',
    );
    final bookId = await bookDao.createAiBook(
      title: 'Tiên Đạo',
      aiContext: bible.toJsonString(),
      aiStyle: 'Tiên hiệp',
      now: now,
    );
    final ch1Id = await bookDao.saveAiChapter(
      bookId,
      number: 1,
      title: 'Chương 1: Nhập môn',
      content: '# Chương 1: Nhập môn\n\nNội dung chương 1.',
    );
    await bookDao.saveProgress(
      bookId: bookId,
      chapterId: ch1Id,
      paragraph: 2,
      fraction: 0.4,
      now: now,
    );
    await bookmarkDao.add(
      bookId: bookId,
      chapterId: ch1Id,
      paragraph: 1,
      snippet: 'Đoạn hay',
      now: now,
    );
    await bookDao.markFinished(ch1Id, now);

    // Xuất mặc định KHÔNG kèm API key.
    final bytes = await svc.exportBytes();
    final info = BackupService.inspect(bytes);
    expect(info.bookCount, 1);
    expect(info.chapterCount, 1);
    expect(info.bookmarkCount, 1);
    expect(info.statsDayCount, 1);
    expect(info.hasApiKey, isFalse);
    expect(svc.suggestedFileName(), 'doctruyen_20261203_1605.dtbackup');

    // Khôi phục sang một DB trống khác + prefs mới.
    final db2 = await AppDatabase.openInMemory();
    SharedPreferences.setMockInitialValues({'geminiApiKey': 'NEW_DEVICE_KEY'});
    final prefs2 = await SharedPreferences.getInstance();
    final svc2 = BackupService(db2, prefs2, clock: () => now);

    await svc2.restore(bytes);
    final dao2 = BookDao(db2);
    final restoredBook = (await dao2.listBooks()).single;
    expect(restoredBook.title, 'Tiên Đạo');
    expect(restoredBook.lastChapterId, ch1Id);
    expect(restoredBook.lastParagraph, 2);
    expect(StoryBible.parse(restoredBook.aiContext).idea, 'Ý tưởng gốc');
    expect(StoryBible.parse(restoredBook.aiContext).characters, 'Lâm Phong');
    expect(await BookmarkDao(db2).list(restoredBook.id), hasLength(1));
    expect(prefs2.getDouble('readingFontSize'), 20.0);
    expect(prefs2.getStringList('driveIgnoredFolders'), ['IGNORED_1']);
    // Không ghi đè API key trên máy mới nếu bản sao lưu không kèm key.
    expect(prefs2.getString('geminiApiKey'), 'NEW_DEVICE_KEY');

    await db2.close();
  });

  test('tùy chọn includeApiKey = true xuất và khôi phục kèm khóa Gemini', () async {
    final bytes = await svc.exportBytes(includeApiKey: true);
    final info = BackupService.inspect(bytes);
    expect(info.hasApiKey, isTrue);

    final db2 = await AppDatabase.openInMemory();
    SharedPreferences.setMockInitialValues({});
    final prefs2 = await SharedPreferences.getInstance();
    await BackupService(db2, prefs2).restore(bytes);
    expect(prefs2.getString('geminiApiKey'), 'SECRET_KEY');
    await db2.close();
  });

  test('tệp hỏng hoặc sai định dạng ném BackupException dễ hiểu', () {
    expect(
      () => BackupService.inspect(Uint8List.fromList([1, 2, 3])),
      throwsA(isA<BackupException>()),
    );
    expect(
      () => BackupService.inspect(Uint8List(0)),
      throwsA(isA<BackupException>()),
    );
  });
}
