import 'dart:io';

import 'package:app_updater/app_updater.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('app_updater_store_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('returns empty state when file does not exist', () async {
    final store = FileUpdateStateStore(tempDir);
    final state = await store.read();

    expect(state.lastCheckAt, isNull);
    expect(state.skippedBuild, isNull);
  });

  test('saves and preserves lastCheck and skippedBuild independently',
      () async {
    final store = FileUpdateStateStore(tempDir);
    final checkedAt = DateTime.utc(2026, 12, 11, 8, 30);

    await store.saveLastCheck(checkedAt);
    await store.saveSkippedBuild(7);

    var state = await store.read();
    expect(state.lastCheckAt, checkedAt);
    expect(state.skippedBuild, 7);

    await store.clearSkippedBuild();
    state = await store.read();
    expect(state.lastCheckAt, checkedAt);
    expect(state.skippedBuild, isNull);
  });

  test('handles corrupted json gracefully without throwing', () async {
    final stateFile =
        File('${tempDir.path}${Platform.pathSeparator}app_updater_state.json');
    await stateFile.writeAsString('{not valid json');

    final store = FileUpdateStateStore(tempDir);
    final state = await store.read();
    expect(state.lastCheckAt, isNull);
    expect(state.skippedBuild, isNull);
  });
}
