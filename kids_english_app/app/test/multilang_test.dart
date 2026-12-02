import 'dart:async';

import 'package:be_vui_tieng_anh/app/providers.dart';
import 'package:be_vui_tieng_anh/core/media.dart';
import 'package:be_vui_tieng_anh/data/content_repository.dart';
import 'package:be_vui_tieng_anh/data/languages.dart';
import 'package:be_vui_tieng_anh/data/leitner.dart';
import 'package:be_vui_tieng_anh/data/models.dart';
import 'package:be_vui_tieng_anh/data/storage.dart';
import 'package:be_vui_tieng_anh/features/activities/discover_activity.dart';
import 'package:be_vui_tieng_anh/features/activities/tap_find_activity.dart';
import 'package:be_vui_tieng_anh/features/activities/warmup_activity.dart';
import 'package:be_vui_tieng_anh/features/parent/language_section.dart';
import 'package:be_vui_tieng_anh/features/screen_time/screen_time_controller.dart';
import 'package:be_vui_tieng_anh/features/screens.dart';
import 'package:be_vui_tieng_anh/features/songs/song_karaoke_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';

// ---------------------------------------------------------------- fakes

/// Storage trong bộ nhớ (không đụng Hive/đĩa).
class MemStorage extends Storage {
  MemStorage({Map<String, Object>? settings, Map<String, WordStat>? stats})
      : settings = settings ?? {},
        stats = stats ?? {};

  static const p1 = ChildProfile(id: 'p1', nickname: 'Bo', avatarId: 'monkey');

  final Map<String, Object> settings;
  final Map<String, WordStat> stats;

  @override
  List<ChildProfile> profiles() => const [p1];
  @override
  T setting<T>(String key, T fallback) {
    if (key == SettingKeys.activeProfile) return p1.id as T;
    return (settings[key] as T?) ?? fallback;
  }

  @override
  Future<void> putSetting(String key, Object value) async => settings[key] = value;
  @override
  bool isLessonDone(String profileId, String lessonId) => false;
  @override
  WordStat? wordStat(String profileId, String wordId) => stats[wordId];
  @override
  int secondsPlayed(String profileId, DateTime day) => 0;
}

class FakeScreenTime extends ScreenTimeController {
  @override
  ScreenTimeState build() =>
      const ScreenTimeState(playedMinutes: 0, limitMinutes: 20, isTimeUp: false, isWarning: false);
}

/// AudioService giả cho màn Karaoke (không đụng plugin).
class FakeAudio extends Fake implements AudioService {
  @override
  Stream<Duration> get positionStream => const Stream.empty();
  @override
  Stream<PlayerState> get playerStateStream => const Stream.empty();
  @override
  Future<void> play(String? path, String fallbackText, {String? baseDir}) async {}
  @override
  Future<void> stop() async {}
}

/// TTS giả: ghi lại thứ tự lệnh.
class FakeTts implements TtsEngine {
  final calls = <String>[];
  @override
  Future<void> prepare() async => calls.add('prepare');
  @override
  Future<void> setLanguage(String locale) async => calls.add('lang:$locale');
  @override
  Future<void> setSpeechRate(double rate) async => calls.add('rate:$rate');
  @override
  Future<void> setPitch(double pitch) async => calls.add('pitch:$pitch');
  @override
  Future<void> awaitSpeakCompletion(bool value) async {}
  @override
  Future<void> speak(String text) async => calls.add('speak:$text');
  @override
  Future<void> stop() async {}

  List<String> get languages => [for (final c in calls) if (c.startsWith('lang:')) c.substring(5)];
}

// ---------------------------------------------------------------- dữ liệu

Word w(String id, {String? reading}) => Word(
      id: id,
      text: id,
      image: 'images/$id.png',
      audio: 'audio/$id.mp3',
      sentence: '',
      sentenceAudio: '',
      vi: 'vi_$id',
      reading: reading,
    );

Topic topic(String id, List<String> words, {String lang = 'en', Song? song}) => Topic(
      id: id,
      lang: lang,
      level: 1,
      order: 1,
      titleEn: 'T $id',
      titleVi: id,
      mapIcon: '',
      song: song,
      words: [for (final x in words) w(x)],
      sentences: const [],
      lessons: const [],
      commands: const [],
    );

final en1 = topic('t01_hello', ['t01_a', 't01_b', 't01_c', 't01_d']);
final ja1 = topic('ja_t01_hello', ['ja_t01_a', 'ja_t01_b', 'ja_t01_c', 'ja_t01_d'], lang: 'ja');

Map<String, dynamic> topicJson(Map<String, dynamic> extra) => {
      'id': 'x',
      'title_en': 'X',
      'words': [
        {'id': 'w1', 'text': 'A', 'image': 'i.png', 'audio': 'a.mp3'},
      ],
      'lessons': [],
      ...extra,
    };

ProviderContainer container(MemStorage st, List<Topic> topics) => ProviderContainer(overrides: [
      storageProvider.overrideWithValue(st),
      allTopicsProvider.overrideWith((ref) async => topics),
    ]);

List<Override> widgetOverrides(MemStorage st, List<Topic> topics) => [
      storageProvider.overrideWithValue(st),
      allTopicsProvider.overrideWith((ref) async => topics),
      screenTimeProvider.overrideWith(FakeScreenTime.new),
      audioProvider.overrideWithValue(FakeAudio()),
    ];

Future<void> pump(WidgetTester tester, Widget child, List<Override> overrides) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(overrides: overrides, child: MaterialApp(home: child)));
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  // ============================================================ Models
  group('Models', () {
    test('JSON không có lang → en; có lang → giữ nguyên', () {
      expect(Topic.fromJson(topicJson({})).lang, 'en');
      expect(Topic.fromJson(topicJson({'lang': ''})).lang, 'en');
      expect(Topic.fromJson(topicJson({'lang': 'ja', 'id': 'ja_x'})).lang, 'ja');
    });

    test('title_en ưu tiên, thiếu thì dùng title', () {
      expect(Topic.fromJson(topicJson({'title': 'T'})).titleEn, 'X');
      final j = topicJson({'title': 'こんにちは！'})..remove('title_en');
      expect(Topic.fromJson(j).titleEn, 'こんにちは！');
    });

    test('Word.reading ← reading ?? romaji ?? pinyin; không có → null', () {
      Word parse(Map<String, dynamic> extra) =>
          Word.fromJson({'id': 'w', 'text': 'いぬ', 'image': 'i', 'audio': 'a', ...extra});
      expect(parse({'reading': 'inu', 'romaji': 'x'}).reading, 'inu');
      expect(parse({'romaji': 'inu'}).reading, 'inu');
      expect(parse({'pinyin': 'gǒu'}).reading, 'gǒu');
      expect(parse({}).reading, isNull);
    });

    test('LyricLine.reading tuỳ chọn', () {
      final s = Song.fromJson({
        'id': 's',
        'title': 'S',
        'audio': 'a',
        'lyrics': [
          {'t': 1, 'text': 'いぬ', 'reading': 'inu'},
          {'t': 2, 'text': 'ねこ'},
        ],
      });
      expect(s.lyrics[0].reading, 'inu');
      expect(s.lyrics[1].reading, isNull);
    });

    test('validateTopic bắt thiếu tiền tố <lang>_; en không bắt buộc', () {
      expect(validateTopic(topic('t01_x', ['a'])), isEmpty);
      expect(validateTopic(topic('ja_t01_x', ['a'], lang: 'ja')), isEmpty);
      final errs = validateTopic(topic('t01_x', ['a'], lang: 'ja'));
      expect(errs, hasLength(1));
      expect(errs.first, contains('ja_'));
    });
  });

  // ============================================================ LanguageConfig
  group('LanguageConfig', () {
    test("LanguageRegistry.of('xx') / null → en; mã hỗ trợ → đúng cấu hình", () {
      expect(LanguageRegistry.of('xx').code, 'en');
      expect(LanguageRegistry.of(null).code, 'en');
      expect(LanguageRegistry.of('ja').ttsLocale, 'ja-JP');
      expect(kSupportedLanguages.map((l) => l.code), ['en', 'ja']);
    });

    test('prompt en khớp từng ký tự chuỗi cũ', () {
      final p = kEnglish.prompts;
      expect(p.instructionDir, 'audio/instructions');
      expect(p.instructionPath('warmup_start.mp3'), 'audio/instructions/warmup_start.mp3');
      expect(p.warmupSpeech, "Hello! Are you ready? Let's start!");
      expect(p.readyButton, "I'm Ready!");
      expect(p.fill(p.tapFindSpeech, 'dog'), 'Where is dog?');
      expect(p.fill(p.tapFindLabel, 'dog'), 'Find: dog');
      expect(p.fill(p.dragTitle, 'dog'), 'Drag dog into the box!');
      expect(p.fill(p.dragSpeech, 'dog'), 'Put dog into the magic box!');
      expect(p.fill(p.balloonLabel, 'dog'), 'Pop: dog');
      expect(p.fill(p.feedSpeech, 'dog'), 'Give me... dog!');
      expect(p.fill(p.repeatTitle, 'dog'), 'Say it loud: dog!');
      expect(p.cantHearSpeech, "I can't hear you! Let's try again!");
      expect(p.tryAgainTapToSpeakHint, 'Try again! Tap to Speak');
      expect(p.reviewCelebrateTitle, 'You are a Review Super Star!');
      expect(p.introCountdown(5), 'Music Intro... Ready to sing in 5s! 🎵');
      expect(kEnglish.flag, '🇬🇧');
      expect(kEnglish.showReading, isFalse);
    });

    test('prompt ja: hướng dẫn nằm thư mục ja, có reading, câu có {word} được điền', () {
      final p = kJapanese.prompts;
      expect(p.instructionDir, 'audio/instructions/ja');
      expect(p.instructionPath('warmup_start.mp3'), 'audio/instructions/ja/warmup_start.mp3');
      expect(kJapanese.showReading, isTrue);
      expect(p.fill(p.tapFindSpeech, 'いぬ'), 'いぬは どこかな？');
      for (final t in [p.dragSpeech, p.dragTitle, p.balloonSpeech, p.feedSpeech, p.tapFindLabel]) {
        expect(t, contains('{word}'));
      }
      expect(p.introCountdown(3), contains('3'));
    });

    test('mọi ngôn ngữ hỗ trợ có chuỗi không rỗng + cùng bộ mẫu {word}', () {
      for (final l in kSupportedLanguages) {
        final p = l.prompts;
        for (final t in [p.warmupTitle, p.readyButton, p.celebrateTitle, p.reviewButton, p.singSongButton, p.emptyMapTitle, p.sleepBody]) {
          expect(t.trim(), isNotEmpty, reason: l.code);
        }
        for (final t in [p.tapFindSpeech, p.dragTitle, p.balloonCorrect, p.feedCorrect, p.memoryMatch, p.repeatSpeech]) {
          expect(t, contains('{word}'), reason: l.code);
        }
      }
    });
  });

  // ============================================================ TTS
  group('TtsSpeaker', () {
    test('ngôn ngữ ja → TTS ja-JP; chỉ đặt locale 1 lần khi không đổi', () async {
      final tts = FakeTts();
      final sp = TtsSpeaker(tts, () => 'ja');
      await sp.speak('いぬ');
      await sp.speak('ねこ');
      expect(tts.languages, ['ja-JP']);
      expect(tts.calls.where((c) => c.startsWith('speak:')), ['speak:いぬ', 'speak:ねこ']);
    });

    test('sau gợi ý tiếng Việt, lần đọc kế tự về locale ngôn ngữ học', () async {
      final tts = FakeTts();
      final sp = TtsSpeaker(tts, () => 'ja');
      await sp.speak('いぬ');
      await sp.speakVietnamese('Con chó');
      expect(sp.activeLocale, 'vi-VN');
      await sp.speak('ねこ');
      expect(tts.languages, ['ja-JP', 'vi-VN', 'ja-JP']);
    });

    test('đổi ngôn ngữ học giữa chừng → đặt lại locale; mã lạ → en-US', () async {
      final tts = FakeTts();
      var code = 'en';
      final sp = TtsSpeaker(tts, () => code);
      await sp.speak('dog');
      code = 'ja';
      await sp.speak('いぬ');
      code = 'xx';
      await sp.speak('dog');
      expect(tts.languages, ['en-US', 'ja-JP', 'en-US']);
    });
  });

  // ============================================================ Providers
  group('Providers', () {
    test('topicsProvider lọc theo activeLanguage; đổi ngôn ngữ → danh sách đổi; allTopics giữ đủ', () async {
      final c = container(MemStorage(), [en1, ja1]);
      addTearDown(c.dispose);
      expect((await c.read(topicsProvider.future)).map((t) => t.id), ['t01_hello']);
      expect((await c.read(allTopicsProvider.future)), hasLength(2));

      await c.read(settingsProvider.notifier).setActiveLanguage('ja');
      expect((await c.read(topicsProvider.future)).map((t) => t.id), ['ja_t01_hello']);
      expect(c.read(activeLanguageConfigProvider).code, 'ja');
      expect(c.read(storageProvider).setting<String>(SettingKeys.activeLanguage, 'en'), 'ja');
    });

    test('reviewSummaryProvider tách biệt en / ja', () async {
      final yesterday = DateTime.now().subtract(const Duration(days: 1));
      final st = MemStorage(stats: {
        for (final t in [en1, ja1])
          for (final x in t.words) x.id: WordStat(exposures: 2, nextReview: yesterday),
      });
      final c = container(st, [en1, ja1]);
      addTearDown(c.dispose);
      await c.read(topicsProvider.future);
      var s = c.read(reviewSummaryProvider);
      expect(s.learnedWords.map((x) => x.id), everyElement(startsWith('t01_')));
      expect(s.learnedWords, hasLength(4));

      await c.read(settingsProvider.notifier).setActiveLanguage('ja');
      await c.read(topicsProvider.future);
      s = c.read(reviewSummaryProvider);
      expect(s.learnedWords.map((x) => x.id), everyElement(startsWith('ja_t01_')));
      expect(s.learnedWords, hasLength(4));
    });

    test('đọc cài đặt phòng thủ: giá trị hỏng → mặc định', () {
      var c = container(MemStorage(), const []);
      expect(c.read(settingsProvider).activeLanguage, 'en');
      expect(c.read(settingsProvider).enabledSyncLanguages, ['en', 'ja']);
      c.dispose();

      c = container(
        MemStorage(settings: {SettingKeys.activeLanguage: 'zz', SettingKeys.enabledSyncLanguages: 'ja'}),
        const [],
      );
      expect(c.read(settingsProvider).activeLanguage, 'en');
      expect(c.read(settingsProvider).enabledSyncLanguages, ['en', 'ja']);
      c.dispose();

      c = container(
        MemStorage(settings: {SettingKeys.activeLanguage: 5, SettingKeys.enabledSyncLanguages: ['ja', 'xx']}),
        const [],
      );
      expect(c.read(settingsProvider).activeLanguage, 'en');
      expect(c.read(settingsProvider).enabledSyncLanguages, ['ja']);
      c.dispose();
    });

    test('lưu & đọc lại activeLanguage / enabledSyncLanguages', () async {
      final st = MemStorage();
      var c = container(st, const []);
      await c.read(settingsProvider.notifier).setActiveLanguage('ja');
      await c.read(settingsProvider.notifier).setEnabledSyncLanguages(['ja']);
      c.dispose();
      c = container(st, const []);
      addTearDown(c.dispose);
      expect(c.read(settingsProvider).activeLanguage, 'ja');
      expect(c.read(settingsProvider).enabledSyncLanguages, ['ja']);
    });
  });

  // ============================================================ Widgets
  group('Widgets', () {
    testWidgets('bản đồ rỗng khi ngôn ngữ chưa có chủ đề: thân thiện, không nút Review, không lỗi', (tester) async {
      final st = MemStorage(settings: {SettingKeys.activeLanguage: 'ja'});
      await pump(tester, const KidHomeScreen(), widgetOverrides(st, [en1]));
      expect(find.byKey(const Key('empty_map')), findsOneWidget);
      expect(find.text(kJapanese.prompts.emptyMapTitle), findsOneWidget);
      expect(find.byType(ReviewStarButton), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('🇯🇵'), findsOneWidget); // huy hiệu cờ
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('bản đồ en vẫn hiện chủ đề en + cờ 🇬🇧', (tester) async {
      await pump(tester, const KidHomeScreen(), widgetOverrides(MemStorage(), [en1, ja1]));
      expect(find.byKey(const Key('empty_map')), findsNothing);
      expect(find.text('T t01_hello'), findsWidgets);
      expect(find.text('T ja_t01_hello'), findsNothing);
      expect(find.text('🇬🇧'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('Discover hiện reading khi showReading; en / thiếu reading thì không', (tester) async {
      Future<void> show(LanguageConfig lang, Word word) async {
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: DiscoverActivity(
              words: [word],
              baseDir: null,
              lang: lang,
              onFinished: () {},
              playAudio: (path, text, {viText}) {},
            ),
          ),
        ));
        await tester.pump();
        await tester.pump();
      }

      await show(kJapanese, w('inu', reading: 'inu-yomi'));
      expect(find.text('inu-yomi'), findsOneWidget);
      await show(kJapanese, w('inu'));
      expect(find.byKey(const Key('word_reading')), findsNothing);
      await show(kEnglish, w('inu', reading: 'inu-yomi'));
      expect(find.byKey(const Key('word_reading')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('Karaoke hiện reading từng dòng khi showReading', (tester) async {
      final song = Song(
        id: 's',
        title: 'うた',
        audio: 'a.mp3',
        cover: '',
        lyrics: const [
          LyricLine(1, 'いぬ', reading: 'inu'),
          LyricLine(2, 'ねこ', reading: 'neko'),
          LyricLine(3, 'とり'),
        ],
      );
      final st = MemStorage(settings: {SettingKeys.activeLanguage: 'ja'});
      await pump(tester, SongKaraokeScreen(song: song, baseDir: null), widgetOverrides(st, const []));
      expect(find.byKey(const Key('lyric_reading')), findsNWidgets(2));
      expect(find.text('inu'), findsOneWidget);
      expect(find.text(kJapanese.prompts.replayButton), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('Warmup phát file hướng dẫn đúng thư mục theo ngôn ngữ (ja không dùng mp3 tiếng Anh)', (tester) async {
      final played = <(String?, String)>[];
      Future<void> show(LanguageConfig lang) async {
        played.clear();
        await tester.pumpWidget(const SizedBox()); // buộc dựng State mới (initState chạy lại)
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: WarmupActivity(
              lesson: const Lesson(id: 'l', order: 1, newWords: [], sentenceId: null, steps: [], parentTip: null),
              lang: lang,
              onFinished: () {},
              playAudio: (path, text, {viText}) => played.add((path, text)),
            ),
          ),
        ));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1)); // cho hoạt ảnh có delay chạy hết
      }

      await show(kEnglish);
      expect(played.single, ('audio/instructions/warmup_start.mp3', "Hello! Are you ready? Let's start!"));
      expect(find.text('Hello! Are you ready?'), findsOneWidget);
      await show(kJapanese);
      expect(played.single.$1, 'audio/instructions/ja/warmup_start.mp3');
      expect(played.single.$2, kJapanese.prompts.warmupSpeech);
      expect(find.text(kJapanese.prompts.readyButton), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('TapFind đọc câu theo ngôn ngữ (ja)', (tester) async {
      final said = <String>[];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: TapFindActivity(
            words: [w('いぬ')],
            allTopicWords: [w('いぬ'), w('ねこ')],
            rounds: 1,
            baseDir: null,
            lang: kJapanese,
            onWordAttempt: (_, _) {},
            onFinished: () {},
            playAudio: (path, text) => said.add(text),
          ),
        ),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(said.first, 'いぬは どこかな？');
      expect(find.text('さがそう：いぬ'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('LanguageSection: chọn ja → lưu; chưa có chủ đề ja → thẻ gợi ý + nút nhảy tab Gói chủ đề', (tester) async {
      final st = MemStorage();
      late BuildContext ctx;
      await pump(
        tester,
        DefaultTabController(
          length: 4,
          child: Scaffold(
            body: Builder(builder: (c) {
              ctx = c;
              return const SingleChildScrollView(child: LanguageSection());
            }),
          ),
        ),
        widgetOverrides(st, [en1]),
      );
      expect(find.byKey(const Key('language_no_topics_hint')), findsNothing); // en có chủ đề
      await tester.tap(find.byKey(const Key('language_card_ja')));
      await tester.pump();
      await tester.pump();
      expect(st.settings[SettingKeys.activeLanguage], 'ja');
      expect(find.byKey(const Key('language_no_topics_hint')), findsOneWidget);

      await tester.tap(find.text('Mở tab Gói chủ đề'));
      await tester.pump();
      expect(DefaultTabController.of(ctx).index, kTopicPacksTabIndex);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
