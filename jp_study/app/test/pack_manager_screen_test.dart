import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jpstudy/app/app_env.dart';
import 'package:jpstudy/app/providers.dart';
import 'package:jpstudy/data/progress_db/progress_database.dart';
import 'package:jpstudy/data/settings/settings_repository.dart';
import 'package:jpstudy/features/pack_manager/pack_manager_screen.dart';

import 'support/pack_fixtures.dart';

void main() {
  testWidgets('Pack Manager: hiển thị gói, bật/tắt, xoá (giữ tiến độ)', (tester) async {
    final env = TestEnv.create();
    addTearDown(() async => tester.runAsync(env.dispose));

    await tester.runAsync(() async {
      await env.importer.install(await env.buildSample());
      await env.progress.addSrsCardIfAbsent(
        SrsCardsCompanion.insert(itemUid: 'n5s_v_0001', itemType: 'vocab', dueAt: 1, createdAt: 1),
      );
    });

    final appEnv = AppEnv(
      clock: env.clock,
      content: env.content,
      progress: env.progress,
      storage: env.storage,
      initialSettings: const AppSettingsData(),
    );
    await tester.pumpWidget(ProviderScope(
      overrides: [appEnvProvider.overrideWithValue(appEnv)],
      child: const MaterialApp(home: PackManagerScreen()),
    ));
    // Cho stream của Drift phát dữ liệu (sqlite chạy bất đồng bộ thật).
    for (var i = 0; i < 10 && find.byKey(const ValueKey('pack_n5_sample')).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }

    final tile = find.byKey(const ValueKey('pack_n5_sample'));
    expect(tile, findsOneWidget);
    expect(find.textContaining('JLPT N5'), findsOneWidget);
    expect(find.textContaining('v1.1.0'), findsOneWidget);
    expect(find.textContaining('Khoá học'), findsOneWidget);
    expect(find.textContaining('N5'), findsWidgets);
    expect(find.textContaining('KB').evaluate().length + find.textContaining('MB').evaluate().length, greaterThan(0));
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);

    // Tắt gói.
    await tester.tap(find.byType(Switch));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    expect(await tester.runAsync(() => env.content.enabledPackIds()), isEmpty);

    // Xoá gói: hộp thoại xác nhận nói rõ tiến độ được giữ.
    await tester.tap(find.byTooltip('Xoá gói'));
    await tester.pumpAndSettle();
    expect(find.textContaining('GIỮ NGUYÊN'), findsOneWidget);
    await tester.tap(find.text('Xoá'));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pumpAndSettle();

    expect(tile, findsNothing);
    expect(find.textContaining('Chưa có gói nào'), findsOneWidget);
    expect(await tester.runAsync(() => env.content.allPacks()), isEmpty);
    expect(env.packsRootEntries(), isEmpty);
    expect(await tester.runAsync(() => env.progress.countSrsCards()), 1, reason: 'tiến độ học còn nguyên');

    // Gỡ widget để huỷ stream trước khi đóng DB.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
  });
}
