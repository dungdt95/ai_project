import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jpstudy/app/app_env.dart';
import 'package:jpstudy/app/providers.dart';
import 'package:jpstudy/core/widgets/ruby_text.dart';
import 'package:jpstudy/data/settings/settings_repository.dart';

import 'support/pack_fixtures.dart';

Future<ProviderContainer> pumpRuby(WidgetTester tester, TestEnv env, Widget child, {bool furigana = true}) async {
  final appEnv = AppEnv(
    clock: env.clock,
    content: env.content,
    progress: env.progress,
    storage: env.storage,
    initialSettings: AppSettingsData(showFurigana: furigana),
  );
  final container = ProviderContainer(overrides: [appEnvProvider.overrideWithValue(appEnv)]);
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp(home: Scaffold(body: Center(child: child))),
  ));
  return container;
}

void main() {
  late TestEnv env;
  setUp(() => env = TestEnv.create());
  tearDown(() => env.dispose());

  testWidgets('furigana hiện phía TRÊN chữ Hán, chữ thường không có furigana', (tester) async {
    await pumpRuby(tester, env, const RubyText('{毎朝|まいあさ}パンを{食|た}べます。', style: TextStyle(fontSize: 24)));

    final kanji = tester.getTopLeft(find.text('毎朝'));
    final ruby = tester.getTopLeft(find.text('まいあさ'));
    expect(ruby.dy, lessThan(kanji.dy), reason: 'furigana nằm trên chữ gốc');
    expect(tester.getSize(find.text('まいあさ')).height, lessThan(tester.getSize(find.text('毎朝')).height));
    expect(find.text('た'), findsOneWidget);
    expect(find.text('食'), findsOneWidget);
    // Phần không phải chữ Hán không bị gắn ruby: 'パ' đứng một mình.
    expect(find.text('パ'), findsOneWidget);
    expect(find.text('ます'), findsNothing); // tách theo ký tự, không có furigana cho 'ます'
  });

  testWidgets('tắt furigana toàn cục: chỉ còn chuỗi đã bỏ ruby', (tester) async {
    await pumpRuby(tester, env, const RubyText('{毎朝|まいあさ}パンを{食|た}べます。'), furigana: false);
    expect(find.text('毎朝パンを食べます。'), findsOneWidget);
    expect(find.text('まいあさ'), findsNothing);
  });

  testWidgets('đổi cài đặt furigana → widget cập nhật và lưu vào app_settings', (tester) async {
    final c = await pumpRuby(tester, env, const RubyText('{食|た}べる'));
    expect(find.text('た'), findsOneWidget);

    await tester.runAsync(() => c.read(settingsProvider.notifier).setShowFurigana(false));
    await tester.pump();
    expect(find.text('た'), findsNothing);
    expect(find.text('食べる'), findsOneWidget);
    expect(await tester.runAsync(() => env.progress.getSetting(SettingKeys.showFurigana)), '0');

    await tester.runAsync(() => c.read(settingsProvider.notifier).setShowFurigana(true));
    await tester.pump();
    expect(find.text('た'), findsOneWidget);
  });

  testWidgets('tham số showFurigana ghi đè cài đặt toàn cục', (tester) async {
    await pumpRuby(tester, env, const RubyText('{食|た}べる', showFurigana: true), furigana: false);
    expect(find.text('た'), findsOneWidget);
  });

  testWidgets('chuỗi không có ruby hiển thị bình thường; chuỗi ruby lỗi hiển thị nguyên văn', (tester) async {
    await pumpRuby(tester, env, const Column(children: [RubyText('おはよう'), RubyText('{食|た べる')]));
    expect(find.text('おはよう'), findsOneWidget);
    expect(find.text('{食|た べる'), findsOneWidget);
  });
}

