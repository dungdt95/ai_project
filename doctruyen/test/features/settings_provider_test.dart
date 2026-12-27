import 'package:doctruyen/data/data_providers.dart';
import 'package:doctruyen/domain/reader/auto_scroll_logic.dart';
import 'package:doctruyen/features/settings/settings_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<ProviderContainer> createContainer(
    Map<String, Object> initialPrefs,
  ) async {
    SharedPreferences.setMockInitialValues(initialPrefs);
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);
    return container;
  }

  group('SettingsNotifier autoScrollSpeed', () {
    test('dùng defaultSpeed khi SharedPreferences chưa có khóa', () async {
      final container = await createContainer(const {});
      final settings = container.read(settingsProvider);
      expect(settings.autoScrollSpeed, AutoScrollLogic.defaultSpeed);
    });

    test('đọc giá trị hợp lệ và lưu lại khi update', () async {
      final container = await createContainer({'autoScrollSpeed': 120.0});
      expect(container.read(settingsProvider).autoScrollSpeed, 120.0);

      final current = container.read(settingsProvider);
      container
          .read(settingsProvider.notifier)
          .update(current.copyWith(autoScrollSpeed: 80.0));

      expect(container.read(settingsProvider).autoScrollSpeed, 80.0);
      final prefs = container.read(sharedPreferencesProvider);
      expect(prefs.getDouble('autoScrollSpeed'), 80.0);
    });

    test(
      'kẹp giá trị ngoài biên khi đọc từ SharedPreferences và khi update',
      () async {
        final lowContainer = await createContainer({'autoScrollSpeed': -5.0});
        expect(
          lowContainer.read(settingsProvider).autoScrollSpeed,
          AutoScrollLogic.minSpeed,
        );

        final highContainer = await createContainer({'autoScrollSpeed': 999.0});
        expect(
          highContainer.read(settingsProvider).autoScrollSpeed,
          AutoScrollLogic.maxSpeed,
        );

        final current = highContainer.read(settingsProvider);
        highContainer
            .read(settingsProvider.notifier)
            .update(current.copyWith(autoScrollSpeed: double.nan));
        expect(
          highContainer.read(settingsProvider).autoScrollSpeed,
          AutoScrollLogic.defaultSpeed,
        );
        expect(
          highContainer
              .read(sharedPreferencesProvider)
              .getDouble('autoScrollSpeed'),
          AutoScrollLogic.defaultSpeed,
        );
      },
    );
  });
}
