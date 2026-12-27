import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kids_video_english/app/app.dart';
import 'package:kids_video_english/app/providers.dart';
import 'package:kids_video_english/app/router.dart';
import 'package:kids_video_english/data/topic_repository.dart';
import 'package:kids_video_english/domain/models/topic_progress.dart';
import 'package:kids_video_english/domain/models/video_topic.dart';

VideoTopic fakeTopic(String id, {int order = 1, String en = 'Hello'}) =>
    VideoTopic(
      schemaVersion: 1,
      id: id,
      order: order,
      titleEn: en,
      titleVi: 'Xin chào $id',
      icon: 'images/map/missing_$id.png',
      stickers: const ['images/stickers/a.png'],
      words: const [],
    );

/// Dựng app với provider giả (không dùng path_provider/Hive).
Future<GoRouter> pumpApp(
  WidgetTester tester, {
  required Future<TopicCatalog> Function() catalog,
  Map<String, TopicProgress> progress = const {},
  String location = '/',
  Size size = const Size(360, 640),
  Brightness brightness = Brightness.light,
  bool settle = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.platformBrightnessTestValue = brightness;
  addTearDown(() {
    tester.view.reset();
    tester.platformDispatcher.clearAllTestValues();
  });
  final router = buildRouter(initialLocation: location);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        topicsProvider.overrideWith((ref) => catalog()),
        allProgressProvider.overrideWith((ref) async => progress),
      ],
      child: KidsVideoEnglishApp(router: router),
    ),
  );
  if (settle) await tester.pumpAndSettle();
  return router;
}

String currentUri(GoRouter router) => router.state.uri.toString();
