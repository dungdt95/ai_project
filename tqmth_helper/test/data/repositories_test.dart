import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tqmth_helper/data/database/app_database.dart';
import 'package:tqmth_helper/data/models/meta_team.dart';
import 'package:tqmth_helper/data/models/tactical_note.dart';
import 'package:tqmth_helper/data/models/team_lineup.dart';
import 'package:tqmth_helper/data/repositories/intel_repository.dart';
import 'package:tqmth_helper/data/repositories/inventory_repository.dart';
import 'package:tqmth_helper/data/repositories/seed_loader.dart';
import 'package:tqmth_helper/data/repositories/settings_repository.dart';
import 'package:tqmth_helper/data/repositories/team_repository.dart';
import 'package:tqmth_helper/services/backup_service.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late AppDatabase db;
  late SeedLoader seedLoader;
  late InventoryRepository invRepo;
  late TeamRepository teamRepo;
  late IntelRepository intelRepo;
  late SettingsRepository settingsRepo;
  late String seedJson;

  setUp(() async {
    seedJson = File('assets/data/seed_data.json').readAsStringSync();
    db = AppDatabase.forTesting();
    seedLoader = SeedLoader(appDb: db);
    invRepo = InventoryRepository(appDb: db);
    teamRepo = TeamRepository(appDb: db);
    intelRepo = IntelRepository(appDb: db);
    settingsRepo = SettingsRepository(appDb: db);
  });

  tearDown(() async {
    await db.close();
  });

  test('SeedLoader populates full zDiepMan inventory and is idempotent',
      () async {
    final seeded1 = await seedLoader.ensureSeeded(overrideJson: seedJson);
    final seeded2 = await seedLoader.ensureSeeded(overrideJson: seedJson);
    expect(seeded1, isTrue);
    expect(seeded2, isFalse);

    final ownedGenerals = await invRepo.getGenerals(isOwned: true);
    final ownedTactics = await invRepo.getTactics(isOwned: true);
    final gears = await invRepo.getGears();
    final horses = await invRepo.getHorses();
    final teams = await teamRepo.getAllTeams();
    final pvpMeta = await intelRepo.getMetaTeams(category: 'PVP');
    final npcMeta = await intelRepo.getMetaTeams(category: 'NPC');
    final notes = await intelRepo.getNotes();

    expect(ownedGenerals.length, 25);
    expect(ownedTactics.length, 45); // 17 Cam + 28 Tím
    expect(gears.length, 26);
    expect(horses.length, 24);
    expect(teams.length, 5);
    expect(pvpMeta.length, 7);
    expect(npcMeta.length, 3);
    expect(notes.length, 9);
  });

  test('IntelRepository enforces max 8 PVP meta teams limit', () async {
    await seedLoader.ensureSeeded(overrideJson: seedJson);
    // Currently 7 PVP meta teams -> adding 8th succeeds
    await intelRepo.saveMetaTeam(
      const MetaTeam(
        name: 'Meta #8: Test Team',
        category: 'PVP',
        units: [TeamUnitSlot(generalName: 'Tào Tháo', pos: 'front')],
      ),
    );
    // Adding 9th throws FormatException
    await expectLater(
      intelRepo.saveMetaTeam(
        const MetaTeam(
          name: 'Meta #9: Overflow Team',
          category: 'PVP',
          units: [TeamUnitSlot(generalName: 'Tào Tháo', pos: 'front')],
        ),
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test('BackupService exports/imports JSON without exposing settings/secrets',
      () async {
    await seedLoader.ensureSeeded(overrideJson: seedJson);
    await settingsRepo.set('ai_enabled', 'true');
    await intelRepo.saveNote(
      const TacticalNote(title: 'Ghi chú tùy chỉnh', content: 'Test backup'),
    );

    final backup = BackupService(
      inventory: invRepo,
      teams: teamRepo,
      intel: intelRepo,
      seedLoader: seedLoader,
    );
    final exported = await backup.exportBackupJson();
    final decoded = jsonDecode(exported) as Map<String, dynamic>;

    expect(decoded.containsKey('settings'), isFalse);
    expect(exported.contains('gemini_api_key'), isFalse);
    expect((decoded['teams'] as List).length, 5);

    await teamRepo.replaceAllTeams(const []);
    expect((await teamRepo.getAllTeams()).length, 0);

    await backup.importBackupJson(exported);
    expect((await teamRepo.getAllTeams()).length, 5);
  });
}
