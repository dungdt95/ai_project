import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'schema.dart';

class AppDatabase {
  static AppDatabase? _instance;
  Database? _db;
  final String? _customPath;

  AppDatabase._([this._customPath]);

  factory AppDatabase() => _instance ??= AppDatabase._();

  /// Dùng cho unit test (in-memory DB với `sqflite_common_ffi`).
  factory AppDatabase.forTesting({String path = inMemoryDatabasePath}) {
    return AppDatabase._(path);
  }

  Future<Database> get database async {
    if (_db != null && _db!.isOpen) return _db!;
    final dbPath = _customPath ?? p.join(await getDatabasesPath(), kDbFileName);
    _db = await openDatabase(
      dbPath,
      version: kDbVersion,
      onCreate: createDatabaseSchema,
    );
    return _db!;
  }

  Future<void> close() async {
    if (_db != null && _db!.isOpen) {
      await _db!.close();
    }
    _db = null;
  }
}
