import 'dart:async';

import 'package:doctruyen/data/data_providers.dart';
import 'package:doctruyen/data/repositories/library_repository.dart';
import 'package:doctruyen/domain/models/book.dart';
import 'package:doctruyen/domain/stats/activity_accumulator.dart';
import 'package:doctruyen/features/reader/auto_scroll_bar.dart';
import 'package:doctruyen/features/reader/reader_screen.dart';
import 'package:doctruyen/services/activity_tracker.dart';
import 'package:doctruyen/services/tts_audio_handler.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

class _FakeLibraryRepository implements LibraryRepository {
  _FakeLibraryRepository({required this.book, required this.chapter});

  final Book book;
  final Chapter chapter;

  @override
  Future<Book?> getBook(int id) async => id == book.id ? book : null;

  @override
  Future<List<ChapterInfo>> listChapters(int bookId) async =>
      bookId == book.id ? [chapter.info] : const [];

  @override
  Future<List<Arc>> listArcs(int bookId) async => const [];

  @override
  Future<Chapter?> getChapter(int id) async =>
      id == chapter.id ? chapter : null;

  @override
  Future<List<Bookmark>> bookmarks(int bookId) async => const [];

  @override
  Future<void> saveProgress({
    required int bookId,
    required int chapterId,
    required int paragraph,
    required double fraction,
  }) async {}

  @override
  Future<bool> markChapterFinished(int chapterId) async => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeActivityTracker
    with WidgetsBindingObserver
    implements ActivityTracker {
  @override
  final ActivityAccumulator accumulator = ActivityAccumulator();

  @override
  void readerOpened(int bookId) {}

  @override
  void readerClosed() {}

  @override
  void interaction() {}

  @override
  Future<void> flush() async {}

  @override
  void start() {}

  @override
  void dispose() {}

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {}
}

class _FakeTtsHandler extends StoryAudioHandler {
  _FakeTtsHandler(LibraryRepository repo)
    : super(library: repo, activity: ActivityAccumulator(), tts: FlutterTts());

  @override
  TtsUiState get state => const TtsUiState();

  @override
  Stream<TtsUiState> get uiStream => const Stream<TtsUiState>.empty();
}

class _FakeWakelock extends WakelockPlusWindowsPlugin {
  bool isEnabled = false;
  final List<bool> calls = [];

  @override
  Future<void> toggle({required bool enable}) async {
    isEnabled = enable;
    calls.add(enable);
  }

  @override
  Future<bool> get enabled async => isEnabled;
}

void main() {
  late _FakeWakelock fakeWakelock;
  late WakelockPlusWindowsPlugin? prevWakelock;

  setUp(() {
    fakeWakelock = _FakeWakelock();
    final current = wakelockPlusPlatformInstance;
    prevWakelock = current is WakelockPlusWindowsPlugin ? current : null;
    wakelockPlusPlatformInstance = fakeWakelock;
  });

  tearDown(() {
    if (prevWakelock != null) {
      wakelockPlusPlatformInstance = prevWakelock!;
    }
  });

  Future<void> pumpReader(
    WidgetTester tester, {
    Map<String, Object> prefsValues = const {},
  }) async {
    SharedPreferences.setMockInitialValues({
      'keepScreenOn': false,
      ...prefsValues,
    });
    final prefs = await SharedPreferences.getInstance();

    final now = DateTime(2026, 4, 1);
    const chapterInfo = ChapterInfo(
      id: 10,
      bookId: 1,
      number: 1,
      title: 'Chương 1: Khởi đầu',
      finished: false,
      wordCount: 800,
    );
    final longBody = List.generate(
      60,
      (i) =>
          'Đây là đoạn văn số ${i + 1} có nội dung dài để màn hình đọc có thể cuộn dọc tự do.',
    ).join('\n\n');
    final book = Book(
      id: 1,
      title: 'Truyện thử nghiệm',
      volume: '',
      author: 'Tác giả',
      sourceType: SourceType.txt,
      createdAt: now,
      lastReadAt: now,
      lastChapterId: 10,
      lastParagraph: 0,
      progress: 0,
      chapterCount: 1,
    );
    final repo = _FakeLibraryRepository(
      book: book,
      chapter: Chapter(info: chapterInfo, content: longBody),
    );
    final ttsHandler = _FakeTtsHandler(repo);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          libraryRepositoryProvider.overrideWithValue(repo),
          activityTrackerProvider.overrideWithValue(_FakeActivityTracker()),
          ttsHandlerProvider.overrideWithValue(ttsHandler),
        ],
        child: const MaterialApp(home: ReaderScreen(bookId: 1)),
      ),
    );
    // Đợi _bootstrap() đọc truyện & chương xong.
    await tester.pump();
    await tester.pump();
  }

  /// Thực hiện cử chỉ chạm 2 lần vào chính giữa vùng nội dung.
  Future<void> doubleTapCenter(WidgetTester tester) async {
    final center = tester.getCenter(find.byType(ReaderScreen));
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tapAt(center);
    await tester.pump();
  }

  group('ReaderScreen scroll gestures', () {
    testWidgets(
      'chạm 2 lần bật tự động cuộn và chạm 1 lần dừng ngay không trễ 300ms',
      (tester) async {
        await pumpReader(tester);

        expect(find.byType(AutoScrollBar), findsNothing);
        expect(find.byKey(const ValueKey('reader-bottom-bar')), findsOneWidget);

        await doubleTapCenter(tester);

        expect(find.byType(AutoScrollBar), findsOneWidget);
        expect(find.byIcon(Icons.pause), findsOneWidget);
        expect(find.byType(Slider), findsNothing);
        expect(fakeWakelock.isEnabled, isTrue);

        // Kiểm tra GestureDetector của chế độ cuộn đã bỏ onDoubleTap khi đang cuộn.
        final scrollGesture = tester.widget<GestureDetector>(
          find
              .ancestor(
                of: find.byKey(const ValueKey('scroll-10')),
                matching: find.byType(GestureDetector),
              )
              .first,
        );
        expect(scrollGesture.onDoubleTap, isNull);

        // Chạm 1 lần và chỉ pump 1 frame (không chờ kDoubleTapTimeout 300ms):
        // phải dừng tự động cuộn tức thì.
        await tester.tapAt(tester.getCenter(find.byType(ReaderScreen)));
        await tester.pump();

        expect(find.byType(AutoScrollBar), findsNothing);
        expect(fakeWakelock.isEnabled, isFalse);

        // Xả timer kDoubleTapMinTime (40ms) của DoubleTapGestureRecognizer trước khi unmount.
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'khi đang tạm dừng: chạm 1 lần ẩn/hiện thanh điều khiển, chạm 2 lần tiếp tục cuộn',
      (tester) async {
        await pumpReader(tester);

        await doubleTapCenter(tester);
        expect(find.byType(AutoScrollBar), findsOneWidget);

        // Bấm nút Tạm dừng trên AutoScrollBar.
        await tester.tap(find.byTooltip('Tạm dừng cuộn'));
        await tester.pump();

        expect(find.byIcon(Icons.play_arrow), findsOneWidget);
        expect(find.byIcon(Icons.pause), findsNothing);
        expect(fakeWakelock.isEnabled, isFalse);

        // Khi đang tạm dừng, onDoubleTap được gắn lại để hỗ trợ chạm 2 lần tiếp tục.
        final pausedGesture = tester.widget<GestureDetector>(
          find
              .ancestor(
                of: find.byKey(const ValueKey('scroll-10')),
                matching: find.byType(GestureDetector),
              )
              .first,
        );
        expect(pausedGesture.onDoubleTap, isNotNull);

        // Chạm 1 lần (chờ quá kDoubleTapTimeout) -> hiện thanh công cụ, KHÔNG tắt auto-scroll.
        await tester.tapAt(tester.getCenter(find.byType(ReaderScreen)));
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pump(const Duration(milliseconds: 150));

        expect(find.byType(AutoScrollBar), findsOneWidget);
        expect(find.byType(Slider), findsOneWidget);
        expect(find.byKey(const ValueKey('reader-bottom-bar')), findsOneWidget);

        // Chạm 2 lần -> tiếp tục tự động cuộn.
        await doubleTapCenter(tester);

        expect(find.byIcon(Icons.pause), findsOneWidget);
        expect(find.byIcon(Icons.play_arrow), findsNothing);
        expect(fakeWakelock.isEnabled, isTrue);

        // Tắt gọn trước khi kết thúc test.
        await tester.tap(find.byTooltip('Tắt tự động cuộn'));
        await tester.pump();
        expect(find.byType(AutoScrollBar), findsNothing);

        // Xả timer kDoubleTapMinTime (40ms) của DoubleTapGestureRecognizer trước khi unmount.
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'chạm 1 lần khi chưa bật tự động cuộn sẽ ẩn/hiện thanh công cụ',
      (tester) async {
        await pumpReader(tester);

        expect(find.byKey(const ValueKey('reader-bottom-bar')), findsOneWidget);

        // Chạm 1 lần vào chính giữa để ẩn thanh công cụ.
        await tester.tapAt(tester.getCenter(find.byType(ReaderScreen)));
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('reader-bottom-bar')), findsNothing);
        expect(find.byType(AutoScrollBar), findsNothing);

        // Chạm 1 lần nữa để hiện lại.
        await tester.tapAt(tester.getCenter(find.byType(ReaderScreen)));
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('reader-bottom-bar')), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'chế độ lật trang (pageMode = true): chạm 2 lần không kích hoạt tự động cuộn',
      (tester) async {
        await pumpReader(tester, prefsValues: {'pageMode': true});

        await doubleTapCenter(tester);
        await tester.pump(const Duration(milliseconds: 350));

        expect(find.byType(AutoScrollBar), findsNothing);
        expect(fakeWakelock.isEnabled, isFalse);

        // Xả timer kDoubleTapMinTime (40ms) của DoubleTapGestureRecognizer trước khi unmount.
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  });
}
