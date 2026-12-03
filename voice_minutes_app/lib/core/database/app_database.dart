import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Quản lý kết nối SQLite cục bộ và schema offline-first cho ứng dụng.
class AppDatabase {
  AppDatabase._(this.db, {required this.hasFts5});

  final Database db;
  final bool hasFts5;

  static const int _dbVersion = 2;
  static const String _dbFileName = 'voice_minutes.db';

  static Future<AppDatabase> open({
    String? dbPath,
    DatabaseFactory? factory,
  }) async {
    final effectiveFactory = factory ?? databaseFactory;
    final resolvedPath =
        dbPath ?? p.join(await getDatabasesPath(), _dbFileName);

    var ftsAvailable = false;

    final database = await effectiveFactory.openDatabase(
      resolvedPath,
      options: OpenDatabaseOptions(
        version: _dbVersion,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (db, version) async {
          await _createTables(db);
          ftsAvailable = await _tryCreateFts5(db);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 2) {
            final cols = await db.rawQuery('PRAGMA table_info(action_items)');
            final hasReminder = cols.any((c) => c['name'] == 'reminder_at');
            if (!hasReminder) {
              await db.execute(
                'ALTER TABLE action_items ADD COLUMN reminder_at INTEGER',
              );
            }
          }
        },
        onOpen: (db) async {
          ftsAvailable = await _checkFts5Exists(db);
        },
      ),
    );

    return AppDatabase._(database, hasFts5: ftsAvailable);
  }

  static Future<void> _createTables(Database db) async {
    await db.execute('''
      CREATE TABLE meetings (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        duration_ms INTEGER NOT NULL,
        audio_path TEXT,
        detected_languages TEXT NOT NULL,
        tags TEXT NOT NULL,
        status TEXT NOT NULL,
        summary_json TEXT,
        is_starred INTEGER NOT NULL DEFAULT 0,
        error_message TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE transcript_segments (
        id TEXT PRIMARY KEY,
        meeting_id TEXT NOT NULL,
        seq INTEGER NOT NULL,
        speaker_label TEXT NOT NULL,
        start_ms INTEGER NOT NULL,
        end_ms INTEGER NOT NULL,
        language_code TEXT NOT NULL,
        original_text TEXT NOT NULL,
        reading TEXT,
        vi_text TEXT NOT NULL,
        FOREIGN KEY (meeting_id) REFERENCES meetings(id) ON DELETE CASCADE
      )
    ''');

    await db.execute(
      'CREATE INDEX idx_segments_meeting_seq '
      'ON transcript_segments(meeting_id, seq)',
    );

    await db.execute('''
      CREATE TABLE action_items (
        id TEXT PRIMARY KEY,
        meeting_id TEXT NOT NULL,
        assignee TEXT NOT NULL,
        task TEXT NOT NULL,
        due_date TEXT,
        is_completed INTEGER NOT NULL DEFAULT 0,
        reminder_at INTEGER,
        FOREIGN KEY (meeting_id) REFERENCES meetings(id) ON DELETE CASCADE
      )
    ''');

    await db.execute(
      'CREATE INDEX idx_action_items_meeting ON action_items(meeting_id)',
    );

    await db.execute('''
      CREATE TABLE meeting_bookmarks (
        id TEXT PRIMARY KEY,
        meeting_id TEXT NOT NULL,
        timestamp_ms INTEGER NOT NULL,
        note TEXT NOT NULL,
        FOREIGN KEY (meeting_id) REFERENCES meetings(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE meeting_chats (
        id TEXT PRIMARY KEY,
        meeting_id TEXT NOT NULL,
        role TEXT NOT NULL,
        content TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        FOREIGN KEY (meeting_id) REFERENCES meetings(id) ON DELETE CASCADE
      )
    ''');
  }

  static Future<bool> _tryCreateFts5(Database db) async {
    try {
      await db.execute('''
        CREATE VIRTUAL TABLE IF NOT EXISTS meetings_fts USING fts5(
          meeting_id UNINDEXED,
          title,
          tags,
          summary_text,
          transcript_text
        )
      ''');
      return true;
    } catch (e) {
      debugPrint('FTS5 không khả dụng trên thiết bị, dùng LIKE fallback: $e');
      return false;
    }
  }

  static Future<bool> _checkFts5Exists(Database db) async {
    try {
      final rows = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name='meetings_fts'",
      );
      return rows.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<void> close() async {
    if (db.isOpen) {
      await db.close();
    }
  }
}
