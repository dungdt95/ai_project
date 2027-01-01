import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;
import 'package:sqflite/sqflite.dart';
import '../../core/utils/json_helpers.dart';
import '../database/app_database.dart';
import '../models/battle_report.dart';
import '../models/gear_item.dart';
import '../models/general.dart';
import '../models/horse_item.dart';
import '../models/meta_team.dart';
import '../models/tactic.dart';
import '../models/tactical_note.dart';
import '../models/team_lineup.dart';

class SeedLoader {
  static const _seedKey = 'seed_loaded_v1';
  final AppDatabase _appDb;

  SeedLoader({AppDatabase? appDb}) : _appDb = appDb ?? AppDatabase();

  Future<bool> ensureSeeded({String? overrideJson}) async {
    final db = await _appDb.database;
    final rows = await db.query(
      'settings',
      where: 'key = ?',
      whereArgs: [_seedKey],
      limit: 1,
    );
    if (rows.isNotEmpty) return false;

    final raw = overrideJson ??
        await rootBundle.loadString('assets/data/seed_data.json');
    await loadFromJsonString(raw, replaceExisting: false);
    return true;
  }

  Future<void> loadFromJsonString(
    String rawJson, {
    bool replaceExisting = true,
  }) async {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map) {
      throw const FormatException('Dữ liệu JSON không hợp lệ.');
    }
    final data = Map<String, dynamic>.from(decoded);
    final db = await _appDb.database;

    await db.transaction((txn) async {
      if (replaceExisting) {
        await txn.delete('generals');
        await txn.delete('tactics');
        await txn.delete('gears');
        await txn.delete('horses');
        await txn.delete('teams');
        await txn.delete('meta_teams');
        await txn.delete('tactical_notes');
        await txn.delete('battle_reports');
      }

      for (final m in readMapList(data, 'generals')) {
        await txn.insert(
          'generals',
          General.fromJson(m).toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final m in readMapList(data, 'tactics')) {
        await txn.insert(
          'tactics',
          Tactic.fromJson(m).toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final m in readMapList(data, 'gears')) {
        await txn.insert(
          'gears',
          GearItem.fromJson(m).toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final m in readMapList(data, 'horses')) {
        await txn.insert(
          'horses',
          HorseItem.fromJson(m).toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final m in readMapList(data, 'teams')) {
        await txn.insert(
          'teams',
          TeamLineup.fromJson(m).toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final m in readMapList(data, 'meta_teams')) {
        await txn.insert(
          'meta_teams',
          MetaTeam.fromJson(m).toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final m in readMapList(data, 'tactical_notes')) {
        await txn.insert(
          'tactical_notes',
          TacticalNote.fromJson(m).toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final m in readMapList(data, 'battle_reports')) {
        await txn.insert(
          'battle_reports',
          BattleReport.fromJson(m).toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      await txn.insert(
        'settings',
        {'key': _seedKey, 'value': 'true'},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
  }
}
