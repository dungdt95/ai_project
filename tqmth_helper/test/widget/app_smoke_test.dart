import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tqmth_helper/app.dart';
import 'package:tqmth_helper/core/providers/app_providers.dart';
import 'package:tqmth_helper/core/utils/json_helpers.dart';
import 'package:tqmth_helper/data/models/battle_report.dart';
import 'package:tqmth_helper/data/models/gear_item.dart';
import 'package:tqmth_helper/data/models/general.dart';
import 'package:tqmth_helper/data/models/horse_item.dart';
import 'package:tqmth_helper/data/models/meta_team.dart';
import 'package:tqmth_helper/data/models/tactic.dart';
import 'package:tqmth_helper/data/models/tactical_note.dart';
import 'package:tqmth_helper/data/models/team_lineup.dart';
import 'package:tqmth_helper/data/repositories/settings_repository.dart';
import 'package:tqmth_helper/services/ai/ai_config_service.dart';
import 'package:tqmth_helper/services/ai/gemini_client.dart';

class _MemSecretStore implements SecretStore {
  final Map<String, String> _m = {};
  @override
  Future<String?> read(String key) async => _m[key];
  @override
  Future<void> write(String key, String value) async => _m[key] = value;
  @override
  Future<void> delete(String key) async => _m.remove(key);
}

class _FakeSettingsRepo extends SettingsRepository {
  final Map<String, String> _m = {};
  @override
  Future<String?> get(String key) async => _m[key];
  @override
  Future<void> set(String key, String value) async => _m[key] = value;
  @override
  Future<void> remove(String key) async => _m.remove(key);
}

void main() {
  testWidgets('Renders all 5 tabs cleanly on 360x640 viewport without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final raw =
        jsonDecode(File('assets/data/seed_data.json').readAsStringSync())
            as Map<String, dynamic>;
    final generals = [
      for (final m in readMapList(raw, 'generals')) General.fromJson(m),
    ];
    final tactics = [
      for (final m in readMapList(raw, 'tactics')) Tactic.fromJson(m),
    ];
    final gears = [
      for (final m in readMapList(raw, 'gears')) GearItem.fromJson(m),
    ];
    final horses = [
      for (final m in readMapList(raw, 'horses')) HorseItem.fromJson(m),
    ];
    final teams = [
      for (final m in readMapList(raw, 'teams')) TeamLineup.fromJson(m),
    ];
    final metas = [
      for (final m in readMapList(raw, 'meta_teams')) MetaTeam.fromJson(m),
    ];
    final notes = [
      for (final m in readMapList(raw, 'tactical_notes'))
        TacticalNote.fromJson(m),
    ];
    final reports = [
      for (final m in readMapList(raw, 'battle_reports'))
        BattleReport.fromJson(m),
    ];
    final fakeSettings = _FakeSettingsRepo();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsRepoProvider.overrideWithValue(fakeSettings),
          aiConfigServiceProvider.overrideWithValue(
            AiConfigService(
              settings: fakeSettings,
              secrets: _MemSecretStore(),
            ),
          ),
          teamsProvider.overrideWith((_) async => teams),
          allGeneralsProvider.overrideWith((_) async => generals),
          ownedGeneralsProvider.overrideWith(
            (_) async => generals.where((g) => g.isOwned).toList(),
          ),
          allTacticsProvider.overrideWith((_) async => tactics),
          ownedTacticsProvider.overrideWith(
            (_) async => tactics.where((t) => t.isOwned).toList(),
          ),
          gearsProvider.overrideWith((_) async => gears),
          horsesProvider.overrideWith((_) async => horses),
          metaTeamsProvider.overrideWith((_) async => metas),
          tacticalNotesProvider.overrideWith((_) async => notes),
          battleReportsProvider.overrideWith((_) async => reports),
          aiStatusProvider.overrideWith(
            (_) async => const AiStatusSnapshot(
              enabled: false,
              hasKey: false,
              model: kDefaultGeminiModel,
            ),
          ),
        ],
        child: const TqmthHelperApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Tab 1: Đội Hình
    expect(find.text('Đội Hình (5 Đạo)'), findsOneWidget);
    expect(find.textContaining('Đào Viên Bùng Nổ'), findsOneWidget);

    // Tab 2: Mô Phỏng
    await tester.tap(find.text('Mô Phỏng'));
    await tester.pumpAndSettle();
    expect(find.text('Mô Phỏng Monte Carlo 8 Hiệp'), findsOneWidget);

    // Tab 3: Quét AI
    await tester.tap(find.text('Quét AI'));
    await tester.pumpAndSettle();
    expect(find.text('Quét Ảnh AI & Nhập Dữ Liệu'), findsOneWidget);

    // Tab 4: Kho Đồ
    await tester.tap(find.text('Kho Đồ'));
    await tester.pumpAndSettle();
    expect(find.text('Kho Đồ & Từ Điển'), findsOneWidget);

    // Tab 5: Chiến Báo & Cài đặt
    await tester.tap(find.text('Chiến Báo'));
    await tester.pumpAndSettle();
    expect(find.text('Chiến Báo & Cài Đặt'), findsOneWidget);
  });
}
