import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kids_video_english/app/app.dart';
import 'package:kids_video_english/app/providers.dart';
import 'package:kids_video_english/app/router.dart';
import 'package:kids_video_english/data/progress_storage.dart';
import 'package:kids_video_english/data/topic_repository.dart';
import 'package:kids_video_english/domain/models/video_topic.dart';
import 'package:kids_video_english/features/game_quiz/quiz_providers.dart';
import 'package:kids_video_english/services/audio_service.dart';

/// Âm thanh giả: chỉ ghi lại các lệnh gọi.
class FakeAudioService implements AudioService {
  final List<String> calls = [];

  @override
  Future<void> playSource(MediaSource source) async =>
      calls.add('source:$source');
  @override
  Future<void> speakWord(TopicWord word, MediaSource? audio) async =>
      calls.add('speak:${word.id}');
  @override
  Future<void> playInstruction(String name) async =>
      calls.add('instruction:$name');
  @override
  Future<void> playSfx(String name) async => calls.add('sfx:$name');
  @override
  Future<void> praise() async => calls.add('praise');
  @override
  Future<void> tryAgain() async => calls.add('tryAgain');
  @override
  Future<void> celebrate() async => calls.add('celebrate');
  @override
  Future<void> stop() async => calls.add('stop');
  @override
  Future<void> dispose() async {}

  int count(String call) => calls.where((c) => c == call).length;
}

VideoTopic quizTopic({String id = 't_quiz', int words = 6, int stickers = 4}) =>
    VideoTopic(
      schemaVersion: 1,
      id: id,
      order: 1,
      titleEn: 'Quiz',
      titleVi: 'Thử tài',
      icon: 'images/map/missing.png',
      stickers: [for (var i = 1; i <= stickers; i++) 'images/stickers/s$i.png'],
      words: [
        for (var i = 0; i < words; i++)
          TopicWord(
            id: 'w$i',
            text: 'Word$i',
            vi: 'Từ $i',
            image: 'images/words/w$i.png',
          ),
      ],
    );

class QuizHarness {
  QuizHarness(this.router, this.audio, this.storage);
  final GoRouter router;
  final FakeAudioService audio;
  final InMemoryProgressStorage storage;
}

/// Dựng toàn app với provider giả để chạy route play/result.
Future<QuizHarness> pumpQuizApp(
  WidgetTester tester, {
  String location = '/',
  Size size = const Size(360, 640),
  Brightness brightness = Brightness.light,
  List<VideoTopic>? topics,
  int seed = 7,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.platformBrightnessTestValue = brightness;
  addTearDown(() {
    tester.view.reset();
    tester.platformDispatcher.clearAllTestValues();
  });
  final audio = FakeAudioService();
  final storage = InMemoryProgressStorage();
  final router = buildRouter(initialLocation: location);
  final list = topics ?? [quizTopic()];
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        topicsProvider.overrideWith((ref) async => TopicCatalog(topics: list)),
        allProgressProvider.overrideWith((ref) async => {}),
        progressStorageProvider.overrideWith((ref) async => storage),
        audioServiceProvider.overrideWithValue(audio),
        quizRandomProvider.overrideWithValue(Random(seed)),
      ],
      child: KidsVideoEnglishApp(router: router),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  return QuizHarness(router, audio, storage);
}

/// Dựng riêng một widget game (không router).
Future<void> pumpGameWidget(
  WidgetTester tester,
  Widget game, {
  Size size = const Size(360, 640),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: SafeArea(child: game)),
    ),
  );
  await tester.pump(const Duration(milliseconds: 100));
}

Finder choice(String wordId) => find.byKey(ValueKey('choice_$wordId'));
Finder glow(String wordId) => find.byKey(ValueKey('glow_$wordId'));

const afterWrong = Duration(milliseconds: 500);
const afterCorrect = Duration(milliseconds: 1200);

/// flutter_animate tạo `Future.delayed` không hủy được: chạy hết rồi mới gỡ cây
/// để không còn Timer treo khi test kết thúc.
Future<void> disposeTree(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pumpWidget(const SizedBox.shrink());
}
