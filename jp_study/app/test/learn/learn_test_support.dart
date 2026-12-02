import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jpstudy/app/app_env.dart';
import 'package:jpstudy/app/m6_providers.dart';
import 'package:jpstudy/app/providers.dart';
import 'package:jpstudy/data/audio/audio_player_service.dart';
import 'package:jpstudy/data/settings/settings_repository.dart';

import '../support/fake_feedback.dart';
import '../support/pack_fixtures.dart';

/// Bản giả của AudioPlayerService: ghi lại các file được yêu cầu phát.
class FakeAudioService implements AudioPlayerService {
  final played = <String>[];
  Object? failWith;

  @override
  Future<void> playFile(String absolutePath) async {
    if (failWith != null) throw failWith!;
    played.add(absolutePath);
  }

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {}
}

AppEnv appEnvFor(TestEnv env, {AppSettingsData settings = const AppSettingsData()}) => AppEnv(
  clock: env.clock,
  content: env.content,
  progress: env.progress,
  storage: env.storage,
  initialSettings: settings,
);

/// Cài gói mẫu vào [env] (chạy trong runAsync vì sqlite/IO thật).
Future<void> installSample(WidgetTester tester, TestEnv env) async {
  await tester.runAsync(() async => env.importer.install(await env.buildSample()));
}

Widget providerScope(AppEnv appEnv, FakeAudioService audio, Widget child, {FakeFeedbackService? feedback}) =>
    ProviderScope(
      overrides: [
        appEnvProvider.overrideWithValue(appEnv),
        audioPlayerServiceProvider.overrideWithValue(audio),
        feedbackServiceProvider.overrideWithValue(feedback ?? FakeFeedbackService()),
      ],
      child: child,
    );

/// Chờ tới khi [finder] xuất hiện (DB/stream chạy bất đồng bộ thật nên cần runAsync).
Future<void> pumpUntil(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 60 && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(finder, findsWidgets);
}
