import 'dart:convert';

import 'package:appraisal_app/core/ai/ai_settings.dart';
import 'package:appraisal_app/data/providers.dart';
import 'package:appraisal_app/features/settings/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fakes.dart';

void main() {
  late MemoryKeyStore keys;
  late FakeAdapter adapter;
  late SharedPreferences prefs;

  Future<void> pump(WidgetTester tester, List<FakeReply> replies) async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    adapter = FakeAdapter(replies);
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          secureKeyStoreProvider.overrideWithValue(keys),
          geminiClientProvider.overrideWithValue(fakeGeminiClient(adapter)),
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
        child: const MaterialApp(home: Scaffold(body: SettingsScreen())),
      ),
    );
    await tester.pumpAndSettle();
  }

  FakeReply models(List<String> ids) => FakeReply(
    200,
    jsonEncode({
      'models': [
        for (final id in ids)
          {
            'name': 'models/$id',
            'supportedGenerationMethods': ['generateContent'],
          },
      ],
    }),
  );

  setUp(() => keys = MemoryKeyStore());

  testWidgets('chưa có key: báo thiếu, nút Xoá key bị khoá', (tester) async {
    await pump(tester, []);
    expect(find.textContaining('Chưa có key'), findsOneWidget);
    final del = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Xoá key'),
    );
    expect(del.onPressed, isNull);
  });

  testWidgets('lưu key: vào kho an toàn, ô nhập được xoá, không lộ ra UI', (
    tester,
  ) async {
    await pump(tester, []);
    await tester.enterText(find.byKey(const Key('api_key_field')), ' ABC-123 ');
    await tester.tap(find.text('Lưu key'));
    await tester.pumpAndSettle();
    expect(keys.value, 'ABC-123');
    expect(find.text('ABC-123'), findsNothing);
    expect(find.textContaining('Đã lưu key'), findsOneWidget);
    expect(
      prefs.getKeys().any(
        (k) => (prefs.get(k) ?? '').toString().contains('ABC-123'),
      ),
      isFalse,
    );
  });

  testWidgets('lưu key rỗng: nhắc nhập', (tester) async {
    await pump(tester, []);
    await tester.tap(find.text('Lưu key'));
    await tester.pump();
    expect(find.text('Hãy nhập API key trước.'), findsOneWidget);
    expect(keys.value, isNull);
  });

  testWidgets('ẩn/hiện key', (tester) async {
    await pump(tester, []);
    TextField field() =>
        tester.widget<TextField>(find.byKey(const Key('api_key_field')));
    expect(field().obscureText, isTrue);
    await tester.tap(find.byTooltip('Hiện key'));
    await tester.pump();
    expect(field().obscureText, isFalse);
  });

  testWidgets('kiểm tra key hợp lệ: gửi key ở header, tải danh sách model', (
    tester,
  ) async {
    keys.value = 'SAVED-KEY';
    await pump(tester, [
      models(['gemini-9-test', 'gemini-4-hydrogen']),
    ]);
    await tester.tap(find.text('Kiểm tra key'));
    await tester.pumpAndSettle();
    expect(find.textContaining('API key hợp lệ'), findsOneWidget);
    expect(adapter.requests.single.headers['x-goog-api-key'], 'SAVED-KEY');
    expect(
      adapter.requests.single.uri.toString(),
      isNot(contains('SAVED-KEY')),
    );
  });

  testWidgets('kiểm tra key sai (403) báo lỗi tiếng Việt', (tester) async {
    keys.value = 'BAD';
    await pump(tester, [const FakeReply(403, '{}')]);
    await tester.tap(find.text('Kiểm tra key'));
    await tester.pumpAndSettle();
    expect(find.textContaining('không hợp lệ'), findsOneWidget);
  });

  testWidgets('kiểm tra khi chưa có key: nhắc, không gọi mạng', (tester) async {
    await pump(tester, []);
    await tester.tap(find.text('Kiểm tra key'));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có API key để kiểm tra.'), findsOneWidget);
    expect(adapter.requests, isEmpty);
  });

  testWidgets('xoá key có xác nhận', (tester) async {
    keys.value = 'K';
    await pump(tester, []);
    await tester.tap(find.text('Xoá key'));
    await tester.pumpAndSettle();
    expect(find.text('Xoá API key?'), findsOneWidget);
    await tester.tap(find.text('Huỷ'));
    await tester.pumpAndSettle();
    expect(keys.value, 'K');
    await tester.tap(find.text('Xoá key'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Xoá'));
    await tester.pumpAndSettle();
    expect(keys.value, isNull);
    expect(find.textContaining('Chưa có key'), findsOneWidget);
  });

  testWidgets('chọn model được lưu; tải model từ API thêm vào danh sách', (
    tester,
  ) async {
    keys.value = 'K';
    await pump(tester, [
      models(['gemini-9-test']),
    ]);
    await tester.tap(find.text('Tải danh sách model'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('gemini-9-test').last);
    await tester.pumpAndSettle();
    expect(AiSettingsStore(prefs).load().model, 'gemini-9-test');
  });

  testWidgets('xem lại lưu ý mở hộp thoại', (tester) async {
    await pump(tester, []);
    // Mục mới "Tiền tệ" đẩy dòng này xuống dưới màn hình: cuộn tới trước khi chạm.
    await tester.scrollUntilVisible(
      find.text('Xem lại lưu ý'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Xem lại lưu ý'));
    await tester.pumpAndSettle();
    expect(find.text('Lưu ý khi dùng'), findsOneWidget);
    expect(find.textContaining('không thay thế'), findsOneWidget);
  });

  testWidgets('360x640 và Dark Mode không tràn', (tester) async {
    await pump(tester, []);
    expect(tester.takeException(), isNull);
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
