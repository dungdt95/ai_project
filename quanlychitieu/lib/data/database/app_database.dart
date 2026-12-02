import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'schema.dart' as schema;

class AppDatabase {
  static final AppDatabase _instance = AppDatabase._();
  static Database? _db;

  AppDatabase._();
  factory AppDatabase() => _instance;

  Future<Database> get database async {
    _db ??= await _initDb();
    return _db!;
  }

  Future<Database> _initDb() async {
    final dbPath = await getDatabasesPath();
    return openDatabase(
      join(dbPath, schema.kDatabaseName),
      version: schema.kDatabaseVersion,
      onConfigure: schema.onConfigure,
      onCreate: schema.onCreate,
      onUpgrade: schema.onUpgrade,
    );
  }

  /// Cho test: dùng DB (thường in-memory) thay cho DB trên máy.
  @visibleForTesting
  static void useDatabaseForTest(Database db) => _db = db;

  @visibleForTesting
  static Future<void> resetForTest() async {
    await _db?.close();
    _db = null;
  }
}
