import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jpstudy/core/clock.dart';
import 'package:jpstudy/data/backup/backup_meta.dart';
import 'package:jpstudy/data/backup/backup_service.dart';
import 'package:jpstudy/data/backup/progress_db_host.dart';
import 'package:jpstudy/data/chat/chat_models.dart';
import 'package:jpstudy/data/chat/chat_repository.dart';
import 'package:jpstudy/data/progress_db/progress_database.dart';
import 'package:path/path.dart' as p;

import '../support/pack_fixtures.dart' show FixedClock;
import '../support/progress_v2_fixture.dart';

class _Host implements ProgressDbHost {
  _Host(this.progressFile) : progress = ProgressDatabase(NativeDatabase(progressFile));

  @override
  final File progressFile;
  @override
  ProgressDatabase progress;

  @override
  Future<void> reopenProgress() async {
    progress = ProgressDatabase(NativeDatabase(progressFile));
  }
}

class _BackupClock implements Clock {
  @override
  DateTime now() => DateTime.utc(2026, 11, 28, 8);
}

Future<int> _userVersion(ProgressDatabase db) async =>
    (await db.customSelect('PRAGMA user_version').getSingle()).read<int>('user_version');

Future<Set<String>> _names(ProgressDatabase db, String type) async => {
  for (final r in await db.customSelect("SELECT name FROM sqlite_master WHERE type = '$type'").get())
    r.read<String>('name'),
};

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('jpstudy_mig3_'));
  tearDown(() => tmp.deleteSync(recursive: true));

  group('progress.db v2 -> v3 (M12.3)', () {
    test('DB v2 dựng thật: user_version = 2, KHÔNG có bảng chat, có dữ liệu ở cả 10 bảng', () async {
      final f = await createProgressV2File(File(p.join(tmp.path, 'v2.db')));
      final db = ProgressDatabaseV2(NativeDatabase(f));
      addTearDown(db.close);
      expect(await _userVersion(db), 2);
      expect(await _names(db, 'table'), isNot(contains('chat_sessions')));
      expect(await _names(db, 'table'), isNot(contains('chat_messages')));
      final dump = await dumpV2Tables(db);
      expect(dump['srs_cards'], hasLength(3));
      expect(dump['achievements'], hasLength(1));
      expect(dump['activity_records'], hasLength(2));
      expect(dump['streak_freeze_days'], hasLength(1));
    });

    test('mở bằng app v3: dữ liệu cũ nguyên vẹn từng dòng, 2 bảng chat + index xuất hiện', () async {
      final f = await createProgressV2File(File(p.join(tmp.path, 'v2.db')));
      final old = ProgressDatabaseV2(NativeDatabase(f));
      final before = await dumpV2Tables(old);
      await old.close();

      final db = ProgressDatabase(NativeDatabase(f));
      addTearDown(db.close);
      expect(await db.getSetting('daily_new_cards'), '15'); // kích hoạt mở + migration
      expect(await _userVersion(db), 3);
      expect(await dumpV2Tables(db), before, reason: 'migration chỉ cộng dồn, không đổi dữ liệu cũ');
      expect(await _names(db, 'table'), containsAll(['chat_sessions', 'chat_messages']));
      expect(await _names(db, 'index'), containsAll(['idx_chat_messages_session', 'idx_activity_kind_scope']));
      expect(await db.select(db.chatSessions).get(), isEmpty);
    });

    test('bảng chat ghi/đọc được sau nâng cấp, xoá phiên xoá luôn tin nhắn', () async {
      final f = await createProgressV2File(File(p.join(tmp.path, 'v2.db')));
      final db = ProgressDatabase(NativeDatabase(f));
      addTearDown(db.close);
      final repo = ChatRepository(progress: db, clock: FixedClock(DateTime.utc(2026, 11, 28)));
      final a = await repo.createSession(mode: ChatMode.sensei, title: 'Hỏi về: 〜たい', contextUid: 'grammar:g1');
      final b = await repo.createSession(mode: ChatMode.free, title: 'Tự do');
      await repo.addMessage(a, role: ChatRole.user, content: 'Câu hỏi');
      await repo.addMessage(a, role: ChatRole.assistant, content: 'Trả lời', status: ChatStatus.partial);
      await repo.addMessage(b, role: ChatRole.user, content: 'Khác');
      expect((await repo.messages(a)).map((m) => (m.role, m.status)), [('user', 'done'), ('assistant', 'partial')]);
      expect((await repo.session(a))!.contextUid, 'grammar:g1');

      await repo.deleteSession(a);
      expect(await repo.session(a), isNull);
      expect(await repo.messages(a), isEmpty);
      expect(await repo.messages(b), hasLength(1), reason: 'phiên khác không bị ảnh hưởng');
      // Dữ liệu v2 vẫn còn.
      expect(await db.countSrsCards(), 3);
    });

    test('mở lại lần 2 không lỗi, không mất tin nhắn mới ghi', () async {
      final f = await createProgressV2File(File(p.join(tmp.path, 'v2.db')));
      var db = ProgressDatabase(NativeDatabase(f));
      final clock = FixedClock(DateTime.utc(2026, 11, 28));
      var repo = ChatRepository(progress: db, clock: clock);
      final id = await repo.createSession(mode: ChatMode.free, title: 't');
      await repo.addMessage(id, role: ChatRole.user, content: 'x');
      await db.close();
      db = ProgressDatabase(NativeDatabase(f));
      addTearDown(db.close);
      repo = ChatRepository(progress: db, clock: clock);
      expect(await _userVersion(db), 3);
      expect(await repo.messages(id), hasLength(1));
    });

    test('DB mới tạo (onCreate) có cùng tập bảng và index với DB nâng cấp từ v2', () async {
      final fresh = ProgressDatabase(NativeDatabase.memory());
      addTearDown(fresh.close);
      final f = await createProgressV2File(File(p.join(tmp.path, 'v2.db')));
      final upgraded = ProgressDatabase(NativeDatabase(f));
      addTearDown(upgraded.close);
      await upgraded.getSetting('x');
      expect(await _names(upgraded, 'table'), await _names(fresh, 'table'));
      expect(await _names(upgraded, 'index'), await _names(fresh, 'index'));
    });
  });

  group('ChatRepository', () {
    late ProgressDatabase db;
    late FixedClock clock;
    late ChatRepository repo;
    setUp(() {
      db = ProgressDatabase(NativeDatabase.memory());
      clock = FixedClock(DateTime.utc(2026, 11, 28, 1));
      repo = ChatRepository(progress: db, clock: clock);
    });
    tearDown(() => db.close());

    test('danh sách phiên theo updated_at giảm dần; thêm tin nhắn đẩy phiên lên đầu', () async {
      final a = await repo.createSession(mode: ChatMode.free, title: 'A');
      clock.value = clock.value.add(const Duration(minutes: 1));
      final b = await repo.createSession(mode: ChatMode.free, title: 'B');
      expect([for (final s in await repo.watchSessions().first) s.id], [b, a]);
      clock.value = clock.value.add(const Duration(minutes: 1));
      await repo.addMessage(a, role: ChatRole.user, content: 'x');
      expect([for (final s in await repo.watchSessions().first) s.id], [a, b]);
      expect((await repo.session(a))!.updatedAt, clock.nowMs());
    });

    test('đổi tên bỏ qua tên rỗng; xoá toàn bộ lịch sử', () async {
      final a = await repo.createSession(mode: ChatMode.sensei, title: 'A');
      await repo.renameSession(a, '   ');
      expect((await repo.session(a))!.title, 'A');
      await repo.renameSession(a, '  Tên mới ');
      expect((await repo.session(a))!.title, 'Tên mới');
      await repo.addMessage(a, role: ChatRole.user, content: 'x');
      await repo.deleteAll();
      expect(await db.select(db.chatSessions).get(), isEmpty);
      expect(await db.select(db.chatMessages).get(), isEmpty);
    });

    test('chat không đụng srs_cards / review_logs / mistake_bank', () async {
      final a = await repo.createSession(mode: ChatMode.sensei, title: 'A');
      await repo.addMessage(a, role: ChatRole.user, content: 'x');
      await repo.deleteSession(a);
      expect(await db.select(db.srsCards).get(), isEmpty);
      expect(await db.select(db.reviewLogs).get(), isEmpty);
      expect(await db.select(db.mistakeBank).get(), isEmpty);
    });
  });

  group('khôi phục backup v2 trên app v3 (M12.3)', () {
    File backupZip(File v2Db, {int schema = 2}) {
      final meta = BackupMeta(
        backupVersion: backupFormatVersion,
        progressSchemaVersion: schema,
        createdAt: DateTime.utc(2026, 11, 20),
        appVersion: '1.0.0+1',
        cardCount: 3,
        attemptCount: 1,
        noteCount: 1,
      );
      final a = Archive()
        ..add(ArchiveFile.bytes('progress.db', v2Db.readAsBytesSync()))
        ..add(ArchiveFile.bytes('meta.json', utf8.encode(meta.toJsonString())));
      return File(p.join(tmp.path, 'v2.jpbackup'))..writeAsBytesSync(ZipEncoder().encodeBytes(a));
    }

    BackupService service(_Host host) => BackupService(
      host: host,
      workDir: Directory(p.join(tmp.path, 'work')),
      clock: _BackupClock(),
      appVersion: '1.1.0+2',
    );

    test('inspect nhận backup v2; restore → dữ liệu v2 nguyên vẹn + DB lên v3 + bảng chat dùng được', () async {
      final v2 = await createProgressV2File(File(p.join(tmp.path, 'src_v2.db')));
      final old = ProgressDatabaseV2(NativeDatabase(v2));
      final expected = await dumpV2Tables(old);
      await old.close();
      final zip = backupZip(v2);

      // App v3 hiện có dữ liệu chat khác hẳn, sẽ bị thay.
      final host = _Host(File(p.join(tmp.path, 'databases', 'progress.db'))..createSync(recursive: true));
      final repo = ChatRepository(progress: host.progress, clock: FixedClock(DateTime.utc(2026, 11, 28)));
      await repo.addMessage(
        await repo.createSession(mode: ChatMode.free, title: 'sẽ mất'),
        role: ChatRole.user,
        content: 'x',
      );
      final svc = service(host);

      final preview = await svc.inspect(zip);
      expect(preview.meta.progressSchemaVersion, 2);
      expect((preview.meta.cardCount, preview.meta.attemptCount, preview.meta.noteCount), (3, 1, 1));
      await svc.restore(preview);

      final db = host.progress;
      addTearDown(db.close);
      expect(await _userVersion(db), 3, reason: 'drift nâng schema khi mở lại DB đã khôi phục');
      expect(await dumpV2Tables(db), expected);
      expect(await db.select(db.chatSessions).get(), isEmpty, reason: 'chat cũ bị thay bởi backup');
      final restored = ChatRepository(progress: db, clock: FixedClock(DateTime.utc(2026, 11, 28)));
      final id = await restored.createSession(mode: ChatMode.sensei, title: 'ok');
      await restored.addMessage(id, role: ChatRole.assistant, content: 'chào');
      expect(await restored.messages(id), hasLength(1));
    });

    test('backup tạo bởi app v3 có schema 3, mang theo lịch sử chat và khôi phục đúng', () async {
      final host = _Host(File(p.join(tmp.path, 'databases', 'progress.db'))..createSync(recursive: true));
      final repo = ChatRepository(progress: host.progress, clock: FixedClock(DateTime.utc(2026, 11, 28)));
      final id = await repo.createSession(mode: ChatMode.sensei, title: 'Giữ lại', contextUid: 'grammar:g');
      await repo.addMessage(id, role: ChatRole.user, content: 'Tin nhắn trong backup');
      final svc = service(host);
      final file = await svc.createBackup();
      final preview = await svc.inspect(file);
      expect(preview.meta.progressSchemaVersion, 3);

      // Xoá chat rồi khôi phục → lịch sử quay lại.
      await repo.deleteAll();
      await svc.restore(preview);
      final db = host.progress;
      addTearDown(db.close);
      final after = await ChatRepository(progress: db, clock: FixedClock(DateTime.utc(2026, 11, 28))).messages(id);
      expect(after.single.content, 'Tin nhắn trong backup');
    });

    test('backup chứa API key? Không: tệp backup không có chuỗi nào ngoài DB + meta', () async {
      final host = _Host(File(p.join(tmp.path, 'databases', 'progress.db'))..createSync(recursive: true));
      addTearDown(host.progress.close);
      final file = await service(host).createBackup();
      final names = [for (final e in ZipDecoder().decodeBytes(file.readAsBytesSync())) e.name]..sort();
      expect(names, ['meta.json', 'progress.db']);
    });
  });
}
