import 'package:quanlychitieu/data/database/app_database.dart';
import 'package:quanlychitieu/data/database/schema.dart' as schema;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

bool _ffiReady = false;

void initFfi() {
  if (_ffiReady) return;
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  _ffiReady = true;
}

/// Mở DB in-memory mới đã chạy `onCreate` (schema mới nhất + seed), `foreign_keys = ON`.
Future<Database> openTestDb() async {
  initFfi();
  return databaseFactory.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: schema.kDatabaseVersion,
      singleInstance: false,
      onConfigure: schema.onConfigure,
      onCreate: schema.onCreate,
      onUpgrade: schema.onUpgrade,
    ),
  );
}

/// Mở DB test và gắn vào [AppDatabase] để repository dùng.
Future<Database> setUpAppDb() async {
  final db = await openTestDb();
  AppDatabase.useDatabaseForTest(db);
  return db;
}

Future<void> tearDownAppDb() => AppDatabase.resetForTest();
