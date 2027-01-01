import 'package:sqflite/sqflite.dart';
import '../database/app_database.dart';
import '../models/gear_item.dart';
import '../models/general.dart';
import '../models/horse_item.dart';
import '../models/tactic.dart';

class InventoryRepository {
  final AppDatabase _appDb;

  InventoryRepository({AppDatabase? appDb}) : _appDb = appDb ?? AppDatabase();

  Future<List<General>> getGenerals({bool? isOwned}) async {
    final db = await _appDb.database;
    final rows = await db.query(
      'generals',
      where: isOwned == null ? null : 'is_owned = ?',
      whereArgs: isOwned == null ? null : [isOwned ? 1 : 0],
      orderBy: 'is_owned DESC, level DESC, name ASC',
    );
    return rows.map((r) => General.fromJson(r)).toList();
  }

  Future<void> upsertGeneral(General item) async {
    final db = await _appDb.database;
    await db.insert(
      'generals',
      item.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteGeneral(int id) async {
    final db = await _appDb.database;
    await db.delete('generals', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Tactic>> getTactics({bool? isOwned}) async {
    final db = await _appDb.database;
    final rows = await db.query(
      'tactics',
      where: isOwned == null ? null : 'is_owned = ?',
      whereArgs: isOwned == null ? null : [isOwned ? 1 : 0],
      orderBy: 'is_owned DESC, rarity ASC, name ASC',
    );
    return rows.map((r) => Tactic.fromJson(r)).toList();
  }

  Future<void> upsertTactic(Tactic item) async {
    final db = await _appDb.database;
    await db.insert(
      'tactics',
      item.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteTactic(int id) async {
    final db = await _appDb.database;
    await db.delete('tactics', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<GearItem>> getGears() async {
    final db = await _appDb.database;
    final rows = await db.query('gears', orderBy: 'rarity ASC, name ASC');
    return rows.map((r) => GearItem.fromJson(r)).toList();
  }

  Future<void> upsertGear(GearItem item) async {
    final db = await _appDb.database;
    await db.insert(
      'gears',
      item.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteGear(int id) async {
    final db = await _appDb.database;
    await db.delete('gears', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<HorseItem>> getHorses() async {
    final db = await _appDb.database;
    final rows = await db.query('horses', orderBy: 'rarity ASC, name ASC');
    return rows.map((r) => HorseItem.fromJson(r)).toList();
  }

  Future<void> upsertHorse(HorseItem item) async {
    final db = await _appDb.database;
    await db.insert(
      'horses',
      item.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteHorse(int id) async {
    final db = await _appDb.database;
    await db.delete('horses', where: 'id = ?', whereArgs: [id]);
  }
}
