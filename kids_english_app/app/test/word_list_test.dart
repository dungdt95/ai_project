import 'dart:async';

import 'package:be_vui_tieng_anh/app/providers.dart';
import 'package:be_vui_tieng_anh/core/media.dart';
import 'package:be_vui_tieng_anh/data/languages.dart';
import 'package:be_vui_tieng_anh/data/models.dart';
import 'package:be_vui_tieng_anh/data/storage.dart';
import 'package:be_vui_tieng_anh/features/screens.dart';
import 'package:be_vui_tieng_anh/features/words/word_list_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'review_ui_test.dart' show FakeStorage, baseOverrides, profile, stub;

/// Âm thanh giả: mỗi lần playWord treo cho tới khi test gọi [finishAll] (mô phỏng "đọc xong").
class WordAudio extends Fake implements AudioService {
  final calls = <(String?, String, String?)>[]; // path, text, baseDir
  final pending = <Completer<void>>[];
  var stops = 0;
  var manual = true;

  @override
  Future<void> playWord(String? path, String enText, {String? viText, String? baseDir}) {
    calls.add((path, enText, baseDir));
    if (!manual) return Future.value();
    final c = Completer<void>();
    pending.add(c);
    return c.future;
  }

  @override
  Future<void> stop() async {
    stops++;
  }

  void finishAll() {
    for (final c in pending) {
      if (!c.isCompleted) c.complete();
    }
    pending.clear();
  }

  List<String> get texts => [for (final c in calls) c.$2];
}

Word w(String id, {String? text, String? reading, String? vi}) => Word(
  id: id,
  text: text ?? id,
  image: 'images/$id.png',
  audio: 'audio/$id.mp3',
  sentence: '',
  sentenceAudio: '',
  vi: vi ?? 'vi_$id',
  reading: reading,
);

Topic mkTopic(List<Word> words, {bool song = false, String id = 't1', String title = 'Wild Animals at the Zoo'}) =>
    Topic(
      id: id,
      level: 1,
      order: 1,
      titleEn: title,
      titleVi: id,
      mapIcon: '',
      song: song ? const Song(id: 's', title: 'Song', audio: '', cover: '', lyrics: []) : null,
      words: words,
      sentences: const [],
      lessons: const [],
      commands: const [],
      baseDir: '/packs/$id',
    );

List<Word> longList(int n) => [for (var i = 1; i <= n; i++) w('w${i.toString().padLeft(2, '0')}')];

const sizes = <Size>[Size(568, 320), Size(640, 360), Size(1280, 800)];

GoRouter wordsRouter() => GoRouter(
  initialLocation: '/home',
  routes: [
    GoRoute(path: '/home', builder: (_, _) => stub('HOME PAGE')),
    GoRoute(
      path: '/words/:topicId',
      builder: (_, s) => WordListScreen(topicId: s.pathParameters['topicId']!),
    ),
  ],
);

Future<GoRouter> pumpWords(
  WidgetTester tester,
  Topic topic,
  WordAudio audio, {
  Size size = const Size(1280, 800),
  LanguageConfig lang = kEnglish,
  bool viHints = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final st = FakeStorage(profileList: [profile]);
  if (viHints) st.settings[SettingKeys.viHints] = true;
  final router = wordsRouter();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...baseOverrides(st, [topic]),
        audioProvider.overrideWithValue(audio),
        activeLanguageConfigProvider.overrideWithValue(lang),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pump();
  router.push('/words/${topic.id}');
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  return router;
}

Color? rowColor(WidgetTester tester, String id) => tester.widget<Material>(find.byKey(Key('word_row_$id'))).color;

/// Cho phát xong từ hiện tại → qua khoảng nghỉ → sang từ kế → cuộn xong.
Future<void> nextWord(WidgetTester tester, WordAudio audio) async {
  audio.finishAll();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 700));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> settle(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 500)); // timer căn lại 380ms
  await tester.pumpWidget(const SizedBox()); // gỡ màn → huỷ các timer còn lại
}

bool inside(Rect r, Size s) =>
    r.left >= -0.5 && r.top >= -0.5 && r.right <= s.width + 0.5 && r.bottom <= s.height + 0.5;

void main() {
  group('Nút Words trên TopicScreen', () {
    Future<GoRouter> pumpTopic(
      WidgetTester tester,
      Topic topic, {
      Size size = const Size(1280, 800),
      LanguageConfig lang = kEnglish,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = GoRouter(
        initialLocation: '/topic/${topic.id}',
        routes: [
          GoRoute(
            path: '/topic/:id',
            builder: (_, s) => TopicScreen(topicId: s.pathParameters['id']!),
          ),
          GoRoute(path: '/words/:topicId', builder: (_, s) => stub('WORDS ${s.pathParameters['topicId']}')),
          GoRoute(path: '/song/:topicId', builder: (_, s) => stub('SONG')),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...baseOverrides(FakeStorage(profileList: [profile]), [topic]),
            audioProvider.overrideWithValue(WordAudio()),
            activeLanguageConfigProvider.overrideWithValue(lang),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      return router;
    }

    for (final withSong in [true, false]) {
      testWidgets('hiện khi ${withSong ? 'có' : 'không có'} bài hát; chạm → /words/t1', (tester) async {
        await pumpTopic(tester, mkTopic(longList(3), song: withSong));
        expect(find.text('Words'), findsOneWidget);
        expect(find.text('Sing Song'), findsNWidgets(withSong ? 1 : 0));
        await tester.tap(find.byKey(const Key('topic_words_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('WORDS t1'), findsOneWidget);
      });
    }

    testWidgets('tiếng Nhật: nhãn ことば', (tester) async {
      await pumpTopic(tester, mkTopic(longList(3)), lang: kJapanese);
      expect(find.text('ことば'), findsOneWidget);
    });

    for (final size in sizes) {
      testWidgets('AppBar ${size.width.toInt()}x${size.height.toInt()}: tên + 2 nút vừa, không tràn', (tester) async {
        await pumpTopic(tester, mkTopic(longList(3), song: true), size: size);
        expect(tester.takeException(), isNull);
        final song = tester.getRect(find.byKey(const Key('topic_song_button')));
        final words = tester.getRect(find.byKey(const Key('topic_words_button')));
        expect(inside(song, size) && inside(words, size), isTrue, reason: '$song $words');
        expect(song.overlaps(words), isFalse);
        expect(song.height >= 44 && words.height >= 44, isTrue);
        final title = tester.getRect(find.text('Wild Animals at the Zoo'));
        expect(title.right <= song.left + 0.5, isTrue, reason: 'tên chủ đề đè nút: $title / $song');
        expect(title.width > 0, isTrue);
      });
    }
  });

  group('WordListScreen - nội dung', () {
    testWidgets('mỗi từ một dòng có ảnh + chữ; en: không romaji, không nghĩa Việt khi viHints tắt', (tester) async {
      final audio = WordAudio();
      final t = mkTopic([w('cat', reading: 'kyatto'), w('dog')]);
      await pumpWords(tester, t, audio);
      expect(find.byType(MediaImage), findsNWidgets(2));
      expect(tester.widgetList<MediaImage>(find.byType(MediaImage)).every((m) => m.baseDir == '/packs/t1'), isTrue);
      expect(find.text('cat'), findsOneWidget);
      expect(find.text('dog'), findsOneWidget);
      expect(find.byKey(const Key('word_reading')), findsNothing);
      expect(find.byKey(const Key('word_vi')), findsNothing);
      expect(find.byIcon(Icons.volume_up_rounded), findsNWidgets(2));
    });

    testWidgets('ja: có romaji; nghĩa Việt chỉ hiện khi viHints bật', (tester) async {
      final t = mkTopic([w('a', text: 'ねこ', reading: 'neko'), w('b', text: 'いぬ')]);
      await pumpWords(tester, t, WordAudio(), lang: kJapanese);
      expect(find.text('neko'), findsOneWidget);
      expect(find.byKey(const Key('word_reading')), findsOneWidget); // từ b không có reading
      expect(find.byKey(const Key('word_vi')), findsNothing);
    });

    testWidgets('viHints bật → hiện nghĩa tiếng Việt', (tester) async {
      await pumpWords(tester, mkTopic([w('a'), w('b')]), WordAudio(), viHints: true);
      expect(find.text('vi_a'), findsOneWidget);
      expect(find.text('vi_b'), findsOneWidget);
    });

    testWidgets('chủ đề không có từ → câu báo thân thiện, nút Play all tắt', (tester) async {
      await pumpWords(tester, mkTopic(const []), WordAudio());
      expect(find.text(kEnglish.prompts.wordListEmpty), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byKey(const Key('words_play_all'))).onPressed, isNull);
    });

    testWidgets('chủ đề không tồn tại → thông báo, không văng lỗi', (tester) async {
      final audio = WordAudio();
      final router = await pumpWords(tester, mkTopic([w('a')]), audio);
      router.pushReplacement('/words/nope');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text(kEnglish.prompts.wordListEmpty), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('WordListScreen - đọc', () {
    testWidgets('chạm một dòng: playWord đúng 1 lần với đúng từ + sáng dòng đó', (tester) async {
      final audio = WordAudio();
      await pumpWords(tester, mkTopic([w('a'), w('b'), w('c')]), audio);
      final before = rowColor(tester, 'b');
      await tester.tap(find.byKey(const Key('word_row_b')));
      await tester.pump();
      expect(audio.calls, [('audio/b.mp3', 'b', '/packs/t1')]);
      expect(rowColor(tester, 'b'), isNot(before));
      expect(rowColor(tester, 'a'), before);
      await settle(tester);
    });

    testWidgets('Play all: đọc lần lượt từ đầu, sáng dòng hiện tại, hết thì quay về nút Play', (tester) async {
      final audio = WordAudio();
      await pumpWords(tester, mkTopic([w('a'), w('b'), w('c')]), audio);
      expect(find.text('Play all'), findsOneWidget);
      await tester.tap(find.byKey(const Key('words_play_all')));
      await tester.pump();
      expect(find.text('Stop'), findsOneWidget);
      expect(audio.texts, ['a']);
      final plain = rowColor(tester, 'b');
      expect(rowColor(tester, 'a'), isNot(plain));
      await nextWord(tester, audio);
      expect(audio.texts, ['a', 'b']);
      expect(rowColor(tester, 'b'), isNot(rowColor(tester, 'a')));
      await nextWord(tester, audio);
      expect(audio.texts, ['a', 'b', 'c']);
      audio.finishAll();
      await tester.pump();
      await tester.pump();
      expect(find.text('Play all'), findsOneWidget, reason: 'hết danh sách → về nút Play');
      await tester.pump(const Duration(milliseconds: 2000));
      expect(audio.texts.length, 3);
      await settle(tester);
    });

    testWidgets('Play all 12 từ ở 568x320: dòng hiện tại luôn nằm trong khung danh sách', (tester) async {
      final audio = WordAudio();
      await pumpWords(tester, mkTopic(longList(12)), audio, size: const Size(568, 320));
      await tester.tap(find.byKey(const Key('words_play_all')));
      await tester.pump();
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 400)); // cuộn xong
        final id = 'w${(i + 1).toString().padLeft(2, '0')}';
        final list = tester.getRect(find.byKey(const Key('words_list')));
        final row = tester.getRect(find.byKey(Key('word_row_$id')));
        expect(
          row.top >= list.top - 8 && row.bottom <= list.bottom + 8,
          isTrue,
          reason: '$id ngoài khung: $row / $list',
        );
        expect(audio.texts.last, id);
        if (i < 11) await nextWord(tester, audio);
      }
      expect(audio.texts, [for (var i = 1; i <= 12; i++) 'w${i.toString().padLeft(2, '0')}']);
      expect(tester.takeException(), isNull);
      audio.finishAll();
      await tester.pump();
      await settle(tester);
    });

    testWidgets('Stop: dừng ngay, không đọc thêm dù future cũ hoàn tất; giữ sáng dòng cuối; Play tiếp từ dòng đó', (
      tester,
    ) async {
      final audio = WordAudio();
      await pumpWords(tester, mkTopic(longList(5)), audio);
      await tester.tap(find.byKey(const Key('words_play_all')));
      await tester.pump();
      await nextWord(tester, audio);
      expect(audio.texts, ['w01', 'w02']);
      final stopsBefore = audio.stops;
      await tester.tap(find.byKey(const Key('words_play_all'))); // đang là Stop
      await tester.pump();
      expect(audio.stops, stopsBefore + 1);
      expect(find.text('Play all'), findsOneWidget);
      audio.finishAll();
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(audio.texts, ['w01', 'w02']);
      expect(rowColor(tester, 'w02'), isNot(rowColor(tester, 'w04')), reason: 'giữ sáng dòng cuối');
      // Play lại: tiếp tục từ dòng đang sáng.
      await tester.tap(find.byKey(const Key('words_play_all')));
      await tester.pump();
      expect(audio.texts.last, 'w02');
      await tester.tap(find.byKey(const Key('words_play_all')));
      await tester.pump();
      audio.finishAll();
      await settle(tester);
    });

    testWidgets('chạm dòng khi đang Play all: huỷ vòng lặp, chỉ đọc dòng đã chạm', (tester) async {
      final audio = WordAudio();
      await pumpWords(tester, mkTopic(longList(5)), audio);
      await tester.tap(find.byKey(const Key('words_play_all')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('word_row_w04')));
      await tester.pump();
      expect(audio.texts, ['w01', 'w04']);
      expect(find.text('Play all'), findsOneWidget);
      audio.finishAll(); // cả future cũ lẫn mới hoàn tất
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(audio.texts, ['w01', 'w04']);
      await settle(tester);
    });

    testWidgets('rời màn (back): dừng âm thanh và vòng lặp', (tester) async {
      final audio = WordAudio();
      await pumpWords(tester, mkTopic(longList(5)), audio);
      await tester.tap(find.byKey(const Key('words_play_all')));
      await tester.pump();
      final stopsBefore = audio.stops;
      await tester.tap(find.byKey(const Key('words_back')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('HOME PAGE'), findsOneWidget);
      expect(audio.stops, greaterThan(stopsBefore));
      audio.finishAll();
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(audio.texts, ['w01']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('gỡ màn hình khi đang Play all (dispose): không đọc thêm, không lỗi', (tester) async {
      final audio = WordAudio();
      await pumpWords(tester, mkTopic(longList(5)), audio);
      await tester.tap(find.byKey(const Key('words_play_all')));
      await tester.pump();
      final stopsBefore = audio.stops;
      await tester.pumpWidget(const SizedBox());
      expect(audio.stops, greaterThan(stopsBefore));
      audio.finishAll();
      await tester.pump(const Duration(seconds: 3));
      expect(audio.texts, ['w01']);
      expect(tester.takeException(), isNull);
    });
  });

  group('WordListScreen - bố cục', () {
    final longWords = [
      w('a', text: 'アイスクリーム', reading: 'aisukuriimu', vi: 'Kem lạnh rất là ngon và mát'),
      w('b', text: 'Strawberry', vi: 'Dâu tây'),
      w('c', text: 'Ice cream', vi: 'Kem'),
    ];
    for (final lang in [kEnglish, kJapanese]) {
      for (final size in sizes) {
        testWidgets('${lang.code} ${size.width.toInt()}x${size.height.toInt()}: không tràn, nút Back/Play trong màn', (
          tester,
        ) async {
          final audio = WordAudio()..manual = false;
          await pumpWords(
            tester,
            mkTopic(longWords, title: 'Wild Animals at the Zoo Park'),
            audio,
            size: size,
            lang: lang,
            viHints: true,
          );
          expect(tester.takeException(), isNull);
          expect(inside(tester.getRect(find.byKey(const Key('words_back'))), size), isTrue);
          final play = tester.getRect(find.byKey(const Key('words_play_all')));
          expect(inside(play, size), isTrue, reason: '$play');
          expect(play.height >= 44 && play.width >= 80, isTrue, reason: '$play');
          final title = tester.getRect(find.byKey(const Key('words_title')));
          expect(title.right <= play.left + 0.5, isTrue, reason: 'tên đè nút Play: $title / $play');
          // Bật Play all → nút Stop vẫn nằm trong màn; không tràn khi dòng sáng + phóng to.
          await tester.tap(find.byKey(const Key('words_play_all')));
          await tester.pump(const Duration(milliseconds: 400));
          expect(tester.takeException(), isNull);
          expect(inside(tester.getRect(find.byKey(const Key('words_play_all'))), size), isTrue);
          await settle(tester);
        });
      }
    }
  });
}
