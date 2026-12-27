import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tqmth_helper/data/database/app_database.dart';
import 'package:tqmth_helper/data/models/meta_team.dart';
import 'package:tqmth_helper/data/models/team_lineup.dart';
import 'package:tqmth_helper/data/repositories/intel_repository.dart';
import 'package:tqmth_helper/data/repositories/inventory_repository.dart';
import 'package:tqmth_helper/data/repositories/seed_loader.dart';
import 'package:tqmth_helper/data/repositories/settings_repository.dart';
import 'package:tqmth_helper/data/repositories/team_repository.dart';
import 'package:tqmth_helper/services/backup_service.dart';
import 'package:tqmth_helper/services/pc_sync_service.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('PcSyncService smart-syncs from PC while preserving local CUSTOM enemies',
      () async {
    final seedJson = File('assets/data/seed_data.json').readAsStringSync();
    final db = AppDatabase.forTesting();
    final seedLoader = SeedLoader(appDb: db);
    final inv = InventoryRepository(appDb: db);
    final teams = TeamRepository(appDb: db);
    final intel = IntelRepository(appDb: db);
    final settings = SettingsRepository(appDb: db);
    final backup = BackupService(
      inventory: inv,
      teams: teams,
      intel: intel,
      seedLoader: seedLoader,
    );

    await seedLoader.ensureSeeded(overrideJson: seedJson);
    await settings.set('ai_enabled', 'true');
    // User scanned a custom enemy on phone
    await intel.saveMetaTeam(
      const MetaTeam(
        name: 'Đối thủ quét trên ĐT',
        category: 'CUSTOM',
        formation: 'Cánh Nhạn',
        units: [
          TeamUnitSlot(
            generalName: 'Gia Cát Lượng',
            pos: 'back',
            tactics: ['Hiền Tài Phò Tá', 'Lửa Rực Đốt Doanh'],
          ),
        ],
      ),
    );

    final mockClient = MockClient((req) async {
      final bytes = utf8.encode(seedJson);
      return http.Response.bytes(bytes, 200);
    });

    final syncService = PcSyncService(
      backup: backup,
      settings: settings,
      client: mockClient,
    );

    final result = await syncService.syncFromPc(preserveLocalCustom: true);
    expect(result.teamsCount, 5);
    expect(result.preservedLocalCount, greaterThanOrEqualTo(1));
    expect(await syncService.getLastSyncedAt(), isNotNull);
    expect(await settings.get('ai_enabled'), 'true');

    final customAfter = await intel.getMetaTeams(category: 'CUSTOM');
    expect(customAfter.any((m) => m.name == 'Đối thủ quét trên ĐT'), isTrue);

    await db.close();
  });
}
