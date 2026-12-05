import 'package:appraisal_app/data/providers.dart';
import 'package:appraisal_app/root_app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import 'helpers/m4_fakes.dart';

void main() {
  testWidgets(
    'databaseSwapper dựng lại ProviderScope với DB mới (mọi provider được làm mới)',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final first = FakeDatabase();
      final second = FakeDatabase();

      await tester.pumpWidget(RootApp(database: first, prefs: prefs));
      await tester.pumpAndSettle();

      ProviderContainer container() =>
          ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
      final oldContainer = container();
      expect(oldContainer.read(databaseProvider), same(first));
      final oldRepo = oldContainer.read(itemRepositoryProvider);

      oldContainer.read(databaseSwapperProvider)(second as Database);
      await tester.pumpAndSettle();

      final newContainer = container();
      expect(newContainer, isNot(same(oldContainer)));
      expect(newContainer.read(databaseProvider), same(second));
      expect(newContainer.read(itemRepositoryProvider), isNot(same(oldRepo)));
      expect(newContainer.read(sharedPreferencesProvider), same(prefs));
    },
  );
}
