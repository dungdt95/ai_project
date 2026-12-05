import 'dart:typed_data';

import 'package:appraisal_app/data/backup_service.dart';
import 'package:appraisal_app/data/report_content.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'backup_env.dart';

void main() {
  late BackupEnv env;
  setUp(() async => env = await BackupEnv.create());
  tearDown(() => env.dispose());

  BackupService withFree(Future<int?> Function(String) free) => BackupService(
    database: () => env.db,
    supportDir: () async => env.support,
    tempDir: () async => env.temp,
    openDatabase: () async => throw StateError('không được mở lại'),
    clock: env.clock,
    factory: databaseFactoryFfi,
    freeSpace: free,
  );

  test('entry >50 MB có tỉ lệ nén >200 bị từ chối (zip bomb)', () async {
    await env.addItem('A', photos: 1);
    final backup = await env.service.createBackup();
    final db = (await env.snapshot());
    expect(db, isNotEmpty);
    final z = writeZip(env.temp, 'ratio.zip', [
      textEntry('manifest.json', manifestText()),
      bytesEntry('appraisal.db', const [1]),
      bytesEntry('items/z.bin', Uint8List(60 * 1024 * 1024)),
    ]);
    await expectLater(env.service.inspect(z), throwsA(isA<BackupException>()));
    expect(backup.file.existsSync(), isTrue);
  });

  test('thiếu dung lượng trống → từ chối trước khi đụng dữ liệu', () async {
    await env.addItem('A', photos: 1);
    final backup = await env.service.createBackup();
    final before = await env.snapshot();
    await expectLater(
      withFree((_) async => 10).restore(backup.file.path),
      throwsA(
        isA<BackupException>().having(
          (e) => e.message,
          'message',
          contains('dung lượng trống'),
        ),
      ),
    );
    expect(await env.snapshot(), before);
    expect(env.leftovers(), isEmpty);
  });

  test('không lấy được dung lượng trống (null) → bỏ qua kiểm tra', () async {
    await env.addItem('A', photos: 1);
    final backup = await env.service.createBackup();
    final outcome = await env.service.restore(backup.file.path);
    env.db = outcome.database;
    expect(outcome.restored, isTrue);
    expect(outcome.message, 'Đã khôi phục 1 hồ sơ và 1 ảnh.');
  });

  group('splitLongText', () {
    test('không mất chữ, mỗi khối ≤ giới hạn', () {
      final text = '${'Câu có dấu. ' * 800}\n${'x' * 4000}\n\nĐoạn cuối';
      final parts = splitLongText(text);
      expect(parts.every((p) => p.length <= reportMaxChunk), isTrue);
      String squash(String s) => s.replaceAll(RegExp(r'\s+'), '');
      expect(squash(parts.join()), squash(text));
    });

    test('văn bản ngắn giữ nguyên', () {
      expect(splitLongText('abc'), ['abc']);
    });
  });
}
