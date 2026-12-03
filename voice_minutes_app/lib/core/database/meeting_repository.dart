import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../../models/action_item.dart';
import '../../models/meeting.dart';
import '../../models/meeting_analysis_result.dart';
import '../../models/meeting_bookmark.dart';
import '../../models/meeting_chat_message.dart';
import '../../models/meeting_status.dart';
import '../../models/transcript_segment.dart';
import 'app_database.dart';

/// Repository thao tác toàn bộ dữ liệu cuộc họp trên SQLite cục bộ.
class MeetingRepository {
  MeetingRepository(this._appDb);

  final AppDatabase _appDb;

  Database get _db => _appDb.db;

  Future<List<Meeting>> getMeetings({
    String? query,
    String? tag,
    bool starredOnly = false,
    MeetingStatus? status,
  }) async {
    final trimmedQuery = query?.trim() ?? '';
    final whereClauses = <String>[];
    final args = <Object?>[];

    if (starredOnly) {
      whereClauses.add('m.is_starred = 1');
    }

    if (status != null) {
      whereClauses.add('m.status = ?');
      args.add(status.dbValue);
    }

    if (tag != null && tag.trim().isNotEmpty) {
      whereClauses.add("m.tags LIKE ? ESCAPE '\\'");
      args.add('%"${_escapeLike(tag.trim())}"%');
    }

    if (trimmedQuery.isNotEmpty) {
      final ftsIds = await _tryFtsSearchIds(trimmedQuery);
      final pattern = '%${_escapeLike(trimmedQuery)}%';
      final ftsClause = (ftsIds != null && ftsIds.isNotEmpty)
          ? 'm.id IN (${List.filled(ftsIds.length, '?').join(', ')}) OR '
          : '';
      if (ftsIds != null && ftsIds.isNotEmpty) {
        args.addAll(ftsIds);
      }
      whereClauses.add('''
        (
          $ftsClause
          m.title LIKE ? ESCAPE '\\'
          OR m.tags LIKE ? ESCAPE '\\'
          OR COALESCE(m.summary_json, '') LIKE ? ESCAPE '\\'
          OR EXISTS (
            SELECT 1 FROM transcript_segments s
            WHERE s.meeting_id = m.id
              AND (
                s.original_text LIKE ? ESCAPE '\\'
                OR s.vi_text LIKE ? ESCAPE '\\'
                OR COALESCE(s.reading, '') LIKE ? ESCAPE '\\'
                OR s.speaker_label LIKE ? ESCAPE '\\'
              )
          )
        )
      ''');
      args.addAll([
        pattern,
        pattern,
        pattern,
        pattern,
        pattern,
        pattern,
        pattern,
      ]);
    }

    final whereSql =
        whereClauses.isEmpty ? '' : 'WHERE ${whereClauses.join(' AND ')}';

    final rows = await _db.rawQuery(
      'SELECT m.* FROM meetings m $whereSql ORDER BY m.created_at DESC',
      args,
    );

    return rows.map(Meeting.fromMap).toList();
  }

  Future<Meeting?> getMeetingById(String id) async {
    final rows = await _db.query(
      'meetings',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Meeting.fromMap(rows.first);
  }

  Future<void> createMeeting(
    Meeting meeting, {
    List<MeetingBookmark> bookmarks = const [],
    List<TranscriptSegment> segments = const [],
    List<ActionItem> actionItems = const [],
  }) async {
    await _db.transaction((txn) async {
      await txn.insert(
        'meetings',
        meeting.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      for (final bookmark in bookmarks) {
        await txn.insert(
          'meeting_bookmarks',
          bookmark.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      for (final seg in segments) {
        await txn.insert(
          'transcript_segments',
          seg.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      for (final item in actionItems) {
        await txn.insert(
          'action_items',
          item.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      await _syncFtsRowTxn(txn, meeting.id);
    });
  }

  Future<void> updateMeeting(Meeting meeting) async {
    await _db.transaction((txn) async {
      await txn.update(
        'meetings',
        meeting.toMap(),
        where: 'id = ?',
        whereArgs: [meeting.id],
      );
      await _syncFtsRowTxn(txn, meeting.id);
    });
  }

  Future<void> updateMeetingStatus(
    String id,
    MeetingStatus status, {
    String? errorMessage,
  }) async {
    await _db.update(
      'meetings',
      {
        'status': status.dbValue,
        'error_message': errorMessage,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> updateMeetingTitle(String id, String title) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return;
    await _db.transaction((txn) async {
      await txn.update(
        'meetings',
        {'title': trimmed},
        where: 'id = ?',
        whereArgs: [id],
      );
      await _syncFtsRowTxn(txn, id);
    });
  }

  Future<void> updateMeetingTags(String id, List<String> tags) async {
    await _db.transaction((txn) async {
      await txn.update(
        'meetings',
        {'tags': jsonEncode(tags)},
        where: 'id = ?',
        whereArgs: [id],
      );
      await _syncFtsRowTxn(txn, id);
    });
  }

  Future<bool> toggleStar(String id) async {
    final meeting = await getMeetingById(id);
    if (meeting == null) return false;
    final nextValue = !meeting.isStarred;
    await _db.update(
      'meetings',
      {'is_starred': nextValue ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
    return nextValue;
  }

  /// Lưu toàn bộ kết quả AI (tóm tắt, segments, action items) trong một transaction.
  Future<void> saveAnalysisResult(
    String meetingId,
    MeetingAnalysisResult result, {
    bool preserveExistingSegments = false,
  }) async {
    await _db.transaction((txn) async {
      await txn.update(
        'meetings',
        {
          'title': result.suggestedTitle,
          'detected_languages': jsonEncode(result.detectedLanguages),
          'status': MeetingStatus.done.dbValue,
          'summary_json': jsonEncode(result.summary.toJson()),
          'error_message': null,
        },
        where: 'id = ?',
        whereArgs: [meetingId],
      );

      if (!preserveExistingSegments && result.segments.isNotEmpty) {
        await txn.delete(
          'transcript_segments',
          where: 'meeting_id = ?',
          whereArgs: [meetingId],
        );
        for (final seg in result.segments) {
          await txn.insert(
            'transcript_segments',
            seg.toMap(),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }

      await txn.delete(
        'action_items',
        where: 'meeting_id = ?',
        whereArgs: [meetingId],
      );
      for (final item in result.actionItems) {
        await txn.insert(
          'action_items',
          item.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      await _syncFtsRowTxn(txn, meetingId);
    });
  }

  Future<List<TranscriptSegment>> getSegments(String meetingId) async {
    final rows = await _db.query(
      'transcript_segments',
      where: 'meeting_id = ?',
      whereArgs: [meetingId],
      orderBy: 'seq ASC, start_ms ASC',
    );
    return rows.map(TranscriptSegment.fromMap).toList();
  }

  /// Đổi tên người nói hàng loạt trong toàn bộ cuộc họp (transcript + action items).
  Future<void> renameSpeaker(
    String meetingId, {
    required String oldSpeakerLabel,
    required String newSpeakerLabel,
  }) async {
    final trimmedNew = newSpeakerLabel.trim();
    if (trimmedNew.isEmpty || trimmedNew == oldSpeakerLabel) return;

    await _db.transaction((txn) async {
      await txn.update(
        'transcript_segments',
        {'speaker_label': trimmedNew},
        where: 'meeting_id = ? AND speaker_label = ?',
        whereArgs: [meetingId, oldSpeakerLabel],
      );

      await txn.update(
        'action_items',
        {'assignee': trimmedNew},
        where: 'meeting_id = ? AND assignee = ?',
        whereArgs: [meetingId, oldSpeakerLabel],
      );

      await _syncFtsRowTxn(txn, meetingId);
    });
  }

  Future<List<ActionItem>> getActionItems(String meetingId) async {
    final rows = await _db.query(
      'action_items',
      where: 'meeting_id = ?',
      whereArgs: [meetingId],
    );
    return rows.map(ActionItem.fromMap).toList();
  }

  Future<bool> toggleActionItem(String actionItemId) async {
    final rows = await _db.query(
      'action_items',
      where: 'id = ?',
      whereArgs: [actionItemId],
      limit: 1,
    );
    if (rows.isEmpty) return false;
    final current = ActionItem.fromMap(rows.first);
    final nextVal = !current.isCompleted;
    await _db.update(
      'action_items',
      {
        'is_completed': nextVal ? 1 : 0,
        if (nextVal) 'reminder_at': null,
      },
      where: 'id = ?',
      whereArgs: [actionItemId],
    );
    return nextVal;
  }

  Future<void> updateActionItemReminder(
    String actionItemId,
    DateTime? reminderAt,
  ) async {
    await _db.update(
      'action_items',
      {'reminder_at': reminderAt?.millisecondsSinceEpoch},
      where: 'id = ?',
      whereArgs: [actionItemId],
    );
  }

  Future<Map<String, List<Map<String, dynamic>>>> exportRawDatabaseTables() async {
    final meetings = await _db.query('meetings', orderBy: 'created_at DESC');
    final segments = await _db.query(
      'transcript_segments',
      orderBy: 'meeting_id ASC, seq ASC',
    );
    final actionItems = await _db.query('action_items');
    final bookmarks = await _db.query('meeting_bookmarks');
    final chats = await _db.query('meeting_chats', orderBy: 'created_at ASC');
    return {
      'meetings': meetings.map((e) => Map<String, dynamic>.from(e)).toList(),
      'transcript_segments':
          segments.map((e) => Map<String, dynamic>.from(e)).toList(),
      'action_items':
          actionItems.map((e) => Map<String, dynamic>.from(e)).toList(),
      'meeting_bookmarks':
          bookmarks.map((e) => Map<String, dynamic>.from(e)).toList(),
      'meeting_chats': chats.map((e) => Map<String, dynamic>.from(e)).toList(),
    };
  }

  static const _meetingCols = {
    'id',
    'title',
    'created_at',
    'duration_ms',
    'audio_path',
    'detected_languages',
    'tags',
    'status',
    'summary_json',
    'is_starred',
    'error_message',
  };
  static const _segmentCols = {
    'id',
    'meeting_id',
    'seq',
    'speaker_label',
    'start_ms',
    'end_ms',
    'language_code',
    'original_text',
    'reading',
    'vi_text',
  };
  static const _actionItemCols = {
    'id',
    'meeting_id',
    'assignee',
    'task',
    'due_date',
    'is_completed',
    'reminder_at',
  };
  static const _bookmarkCols = {'id', 'meeting_id', 'timestamp_ms', 'note'};
  static const _chatCols = {'id', 'meeting_id', 'role', 'content', 'created_at'};

  Map<String, dynamic> _pickColumns(
    Map<String, dynamic> row,
    Set<String> allowed,
  ) {
    return {
      for (final entry in row.entries)
        if (allowed.contains(entry.key)) entry.key: entry.value,
    };
  }

  /// Hợp nhất dữ liệu sao lưu vào SQLite theo `id` (không xóa các cuộc họp khác hiện có) và đồng bộ FTS5.
  Future<void> mergeBackupTables({
    required List<Map<String, dynamic>> meetings,
    required List<Map<String, dynamic>> segments,
    required List<Map<String, dynamic>> actionItems,
    required List<Map<String, dynamic>> bookmarks,
    required List<Map<String, dynamic>> chats,
  }) async {
    await _db.transaction((txn) async {
      final touchedMeetingIds = <String>{};

      for (final row in meetings) {
        final id = row['id']?.toString();
        if (id == null || id.isEmpty) continue;
        touchedMeetingIds.add(id);
        await txn.insert(
          'meetings',
          _pickColumns(row, _meetingCols),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      Future<void> insertChildren(
        String table,
        List<Map<String, dynamic>> rows,
        Set<String> allowedCols,
      ) async {
        for (final row in rows) {
          final id = row['id']?.toString();
          final meetingId = row['meeting_id']?.toString();
          if (id == null ||
              id.isEmpty ||
              meetingId == null ||
              !touchedMeetingIds.contains(meetingId)) {
            continue;
          }
          await txn.insert(
            table,
            _pickColumns(row, allowedCols),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }

      await insertChildren('transcript_segments', segments, _segmentCols);
      await insertChildren('action_items', actionItems, _actionItemCols);
      await insertChildren('meeting_bookmarks', bookmarks, _bookmarkCols);
      await insertChildren('meeting_chats', chats, _chatCols);

      for (final meetingId in touchedMeetingIds) {
        await _syncFtsRowTxn(txn, meetingId);
      }
    });
  }

  Future<void> addBookmark(MeetingBookmark bookmark) async {
    await _db.insert(
      'meeting_bookmarks',
      bookmark.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<MeetingBookmark>> getBookmarks(String meetingId) async {
    final rows = await _db.query(
      'meeting_bookmarks',
      where: 'meeting_id = ?',
      whereArgs: [meetingId],
      orderBy: 'timestamp_ms ASC',
    );
    return rows.map(MeetingBookmark.fromMap).toList();
  }

  Future<List<MeetingChatMessage>> getChatMessages(String meetingId) async {
    final rows = await _db.query(
      'meeting_chats',
      where: 'meeting_id = ?',
      whereArgs: [meetingId],
      orderBy: 'created_at ASC',
    );
    return rows.map(MeetingChatMessage.fromMap).toList();
  }

  Future<void> addChatMessage(MeetingChatMessage message) async {
    await _db.insert(
      'meeting_chats',
      message.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> clearChatMessages(String meetingId) async {
    await _db.delete(
      'meeting_chats',
      where: 'meeting_id = ?',
      whereArgs: [meetingId],
    );
  }

  Future<void> deleteMeeting(
    String id, {
    bool deleteAudioFile = true,
  }) async {
    final existing = await getMeetingById(id);
    await _db.transaction((txn) async {
      await txn.delete('meetings', where: 'id = ?', whereArgs: [id]);
      if (_appDb.hasFts5) {
        await txn.delete(
          'meetings_fts',
          where: 'meeting_id = ?',
          whereArgs: [id],
        );
      }
    });

    if (deleteAudioFile && existing?.audioPath != null) {
      try {
        final file = File(existing!.audioPath!);
        if (await file.exists()) {
          await file.delete();
        }
      } catch (e) {
        debugPrint('Không thể xóa file audio cục bộ: $e');
      }
    }
  }

  Future<List<String>?> _tryFtsSearchIds(String query) async {
    if (!_appDb.hasFts5) return null;
    try {
      // Tạo token prefix FTS5 an toàn (bỏ ký tự đặc biệt).
      final tokens = query
          .split(RegExp(r'\s+'))
          .map((t) => t.replaceAll(RegExp(r'["*():^]'), '').trim())
          .where((t) => t.isNotEmpty)
          .map((t) => '"$t"*')
          .toList();
      if (tokens.isEmpty) return null;
      final matchQuery = tokens.join(' AND ');
      final rows = await _db.rawQuery(
        'SELECT meeting_id FROM meetings_fts WHERE meetings_fts MATCH ?',
        [matchQuery],
      );
      return rows.map((r) => r['meeting_id'] as String).toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> _syncFtsRowTxn(Transaction txn, String meetingId) async {
    if (!_appDb.hasFts5) return;
    try {
      final meetingRows = await txn.query(
        'meetings',
        where: 'id = ?',
        whereArgs: [meetingId],
        limit: 1,
      );
      await txn.delete(
        'meetings_fts',
        where: 'meeting_id = ?',
        whereArgs: [meetingId],
      );
      if (meetingRows.isEmpty) return;

      final meeting = Meeting.fromMap(meetingRows.first);
      final segmentRows = await txn.query(
        'transcript_segments',
        where: 'meeting_id = ?',
        whereArgs: [meetingId],
        orderBy: 'seq ASC',
      );
      final transcriptText = segmentRows
          .map(
            (r) =>
                '${r['speaker_label'] ?? ''} ${r['original_text'] ?? ''} '
                '${r['reading'] ?? ''} ${r['vi_text'] ?? ''}',
          )
          .join(' ');

      final summary = meeting.summary;
      final summaryText = summary == null
          ? ''
          : [
              summary.overview,
              ...summary.keyPoints,
              ...summary.decisions,
              ...summary.openQuestions,
              ...summary.actionItems.map((a) => '${a.assignee} ${a.task}'),
            ].join(' ');

      await txn.insert('meetings_fts', {
        'meeting_id': meetingId,
        'title': meeting.title,
        'tags': meeting.tags.join(' '),
        'summary_text': summaryText,
        'transcript_text': transcriptText,
      });
    } catch (e) {
      debugPrint('Lỗi đồng bộ FTS5: $e');
    }
  }

  String _escapeLike(String input) {
    return input
        .replaceAll('\\', '\\\\')
        .replaceAll('%', '\\%')
        .replaceAll('_', '\\_');
  }
}
