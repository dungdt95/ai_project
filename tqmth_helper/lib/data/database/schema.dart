import 'package:sqflite/sqflite.dart';

const int kDbVersion = 1;
const String kDbFileName = 'tqmth_helper.db';

Future<void> createDatabaseSchema(Database db, int version) async {
  await db.execute('''
    CREATE TABLE generals (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL UNIQUE,
      faction TEXT NOT NULL,
      troop_type TEXT NOT NULL,
      gender TEXT NOT NULL DEFAULT 'M',
      level INTEGER NOT NULL DEFAULT 50,
      stars INTEGER NOT NULL DEFAULT 0,
      role TEXT NOT NULL DEFAULT '',
      stat_focus TEXT NOT NULL DEFAULT 'vo',
      signature_tactic TEXT NOT NULL DEFAULT '',
      signature_desc TEXT NOT NULL DEFAULT '',
      is_owned INTEGER NOT NULL DEFAULT 1
    )
  ''');

  await db.execute('''
    CREATE TABLE tactics (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL UNIQUE,
      rarity TEXT NOT NULL DEFAULT 'Cam',
      type TEXT NOT NULL DEFAULT 'Chủ Động',
      category TEXT NOT NULL DEFAULT 'Binh Đao',
      rate TEXT NOT NULL DEFAULT '50%',
      effect TEXT NOT NULL DEFAULT '',
      is_owned INTEGER NOT NULL DEFAULT 1
    )
  ''');

  await db.execute('''
    CREATE TABLE gears (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL UNIQUE,
      rarity TEXT NOT NULL DEFAULT 'Cam',
      stat1_name TEXT NOT NULL DEFAULT 'Võ',
      stat1_value REAL NOT NULL DEFAULT 0,
      stat2_name TEXT NOT NULL DEFAULT 'Thống',
      stat2_value REAL NOT NULL DEFAULT 0,
      special TEXT NOT NULL DEFAULT '',
      equipped_by TEXT NOT NULL DEFAULT ''
    )
  ''');

  await db.execute('''
    CREATE TABLE horses (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL UNIQUE,
      rarity TEXT NOT NULL DEFAULT 'Cam',
      stat1_name TEXT NOT NULL DEFAULT 'Võ',
      stat1_value REAL NOT NULL DEFAULT 0,
      stat2_name TEXT NOT NULL DEFAULT 'CĐ',
      stat2_value REAL NOT NULL DEFAULT 0,
      special TEXT NOT NULL DEFAULT '',
      equipped_by TEXT NOT NULL DEFAULT ''
    )
  ''');

  await db.execute('''
    CREATE TABLE teams (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      slot_index INTEGER NOT NULL,
      name TEXT NOT NULL,
      role TEXT NOT NULL DEFAULT '',
      formation TEXT NOT NULL DEFAULT 'Cánh Cung',
      is_locked INTEGER NOT NULL DEFAULT 0,
      win_matchups TEXT NOT NULL DEFAULT '',
      avoid_matchups TEXT NOT NULL DEFAULT '',
      notes TEXT NOT NULL DEFAULT '',
      units_json TEXT NOT NULL DEFAULT '[]'
    )
  ''');

  await db.execute('''
    CREATE TABLE meta_teams (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL UNIQUE,
      category TEXT NOT NULL DEFAULT 'PVP',
      formation TEXT NOT NULL DEFAULT 'Cánh Cung',
      troops_per_unit INTEGER NOT NULL DEFAULT 10000,
      units_json TEXT NOT NULL DEFAULT '[]'
    )
  ''');

  await db.execute('''
    CREATE TABLE tactical_notes (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      title TEXT NOT NULL,
      category TEXT NOT NULL DEFAULT 'Khắc Chế',
      content TEXT NOT NULL DEFAULT '',
      is_pinned INTEGER NOT NULL DEFAULT 0
    )
  ''');

  await db.execute('''
    CREATE TABLE battle_reports (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      date TEXT NOT NULL,
      my_team TEXT NOT NULL,
      enemy_team TEXT NOT NULL,
      enemy_player TEXT NOT NULL DEFAULT '',
      result TEXT NOT NULL DEFAULT 'win',
      my_troops_left INTEGER NOT NULL DEFAULT 0,
      enemy_troops_left INTEGER NOT NULL DEFAULT 0,
      merit INTEGER NOT NULL DEFAULT 0,
      lesson TEXT NOT NULL DEFAULT ''
    )
  ''');

  await db.execute('''
    CREATE TABLE settings (
      key TEXT PRIMARY KEY,
      value TEXT NOT NULL
    )
  ''');
}
