import 'package:appraisal_app/core/ai/secure_key_store.dart';
import 'package:appraisal_app/data/providers.dart';
import 'package:appraisal_app/features/settings/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _ThrowingStore implements SecureKeyStore {
  @override
  Future<String?> read() async => null;

  @override
  Future<void> write(String key) async =>
      throw StateError('chứa-nội-dung-bí-mật-$key');

  @override
  Future<void> delete() async {}
}

void main() {
  testWidgets('lỗi lưu key chỉ log runtimeType, không log nội dung exception', (
    tester,
  ) async {
    final logs = <String>[];
    final original = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) => logs.add(message ?? '');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [secureKeyStoreProvider.overrideWithValue(_ThrowingStore())],
        child: const MaterialApp(home: Scaffold(body: SettingsScreen())),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('api_key_field')), 'KEY-XYZ');
    await tester.tap(find.text('Lưu key'));
    await tester.pumpAndSettle();
    debugPrint = original;
    expect(find.text('Không lưu được API key. Hãy thử lại.'), findsOneWidget);
    expect(logs.join('\n'), contains('StateError'));
    expect(logs.join('\n'), isNot(contains('KEY-XYZ')));
    expect(logs.join('\n'), isNot(contains('bí-mật')));
  });
}
