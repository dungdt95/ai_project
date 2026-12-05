import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:appraisal_app/data/category_repository.dart';
import 'package:appraisal_app/data/item_repository.dart';
import 'package:appraisal_app/data/photo_store.dart';
import 'package:appraisal_app/data/report_service.dart';
import 'package:appraisal_app/models/image_quality.dart';
import 'package:appraisal_app/models/json_reader.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';
import '../helpers/image_fixtures.dart';
import '../helpers/test_data.dart';

Future<ByteData> _loadFromDisk(String path) async =>
    ByteData.sublistView(await File(path).readAsBytes());

const _fakeKey = 'FAKE-TEST-KEY-not-a-real-secret-123456';

Map<String, Object?> _identify({
  bool analyzable = true,
  String name = 'Trầu bà',
}) => {
  'isAnalyzable': analyzable,
  'categoryId': 'plant',
  'name': name,
  'identifyConfidence': analyzable ? 90 : 0,
  'possiblyDangerous': false,
  'keyFeatures': <String>[],
};

Map<String, Object?> _minimal(List<String> photoIds, {String summary = 'Ổn'}) =>
    {'summary': summary, 'confidence': 50, 'photoIds': photoIds};

/// Rút mọi stream PDF (đã giải nén nếu là Flate) để quét nội dung.
String pdfEverything(Uint8List bytes) {
  final raw = latin1.decode(bytes);
  final buf = StringBuffer(raw);
  var from = 0;
  while (true) {
    final s = raw.indexOf('stream', from);
    if (s < 0) break;
    final e = raw.indexOf('endstream', s + 6);
    if (e < 0) break;
    var start = s + 6;
    if (raw.startsWith('\r\n', start)) {
      start += 2;
    } else if (raw.startsWith('\n', start)) {
      start += 1;
    }
    try {
      buf.write(latin1.decode(zlib.decode(bytes.sublist(start, e))));
    } on Object {
      // không phải Flate
    }
    from = e + 9;
  }
  return buf.toString();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Database db;
  late Directory support;
  late Directory temp;
  late ItemRepository repo;
  late ReportService service;
  late FakeClock clock;

  setUp(() async {
    db = await openTestDb();
    support = await Directory.systemTemp.createTemp('report_rb_support_');
    temp = await Directory.systemTemp.createTemp('report_rb_tmp_');
    clock = FakeClock(DateTime(2026, 12, 5, 9));
    final store = PhotoStore(() async => support);
    repo = ItemRepository(db: db, photos: store, clock: clock);
    service = ReportService(
      items: repo,
      photos: store,
      categories: CategoryRepository(
        () => File('assets/categories/categories.json').readAsString(),
      ),
      clock: clock,
      loadAsset: _loadFromDisk,
      tempDir: () async => temp,
    );
  });

  tearDown(() async {
    await db.close();
    await support.delete(recursive: true);
    await temp.delete(recursive: true);
  });

  Future<String> addPhoto(String checkId, {int cell = 8}) async {
    final p = await repo.addPhoto(
      checkId: checkId,
      slotId: 'whole',
      jpegBytes: ImageFixtures.jpg(
        ImageFixtures.checker(width: 200, height: 150, cell: cell),
      ),
      width: 200,
      height: 150,
      quality: ImageQuality.unknown,
    );
    return p.id;
  }

  group('Hồ sơ chưa có kết quả', () {
    test('chỉ có bản nháp: doneChecks rỗng, buildContent không chọn được lượt → lỗi tiếng Việt', () async {
      final d = await repo.createDraft('plant');
      await addPhoto(d.check.id);
      expect(await service.doneChecks(d.item.id), isEmpty);
      await expectLater(
        service.buildContent(d.item.id),
        throwsA(
          isA<DataFormatException>().having(
            (e) => e.message,
            'message',
            contains('chưa có lần kiểm tra'),
          ),
        ),
      );
      // ?check= không tồn tại + chỉ có nháp → vẫn lỗi rõ ràng, không crash.
      await expectLater(
        service.buildContent(d.item.id, checkId: 'khong-ton-tai'),
        throwsA(isA<DataFormatException>()),
      );
    });

    test(
      'chọn thẳng lượt nháp → nội dung nói chưa có kết quả và PDF dựng được',
      () async {
        final d = await repo.createDraft('plant');
        final c = await service.buildContent(d.item.id, checkId: d.check.id);
        expect(c.allText, contains('chưa có kết quả'));
        final bytes = await service.generatePdf(c);
        expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      },
    );
  });

  group('?check= và lượt đặc biệt', () {
    test(
      'check không tồn tại (hồ sơ có lượt xong) → dùng lượt xong mới nhất',
      () async {
        final d = await repo.createDraft('plant');
        await repo.saveAnalysis(
          checkId: d.check.id,
          identifyJson: _identify(),
          resultJson: _minimal(const []),
          policyNotes: const [],
          model: 'm',
          promptVersion: 'v',
        );
        clock.advance(const Duration(days: 1));
        final c2 = await repo.startRecheck(d.item.id);
        await repo.saveAnalysis(
          checkId: c2.id,
          identifyJson: _identify(),
          resultJson: _minimal(const [], summary: 'Lần hai'),
          policyNotes: const [],
          model: 'm',
          promptVersion: 'v',
        );
        final bad = await service.buildContent(d.item.id, checkId: 'khong-co');
        final latest = await service.buildContent(d.item.id);
        expect(bad.allText, latest.allText);
        expect(bad.allText, contains('Lần hai'));
      },
    );

    test(
      'lượt isAnalyzable=false với kết quả tối thiểu → báo cáo + PDF không lỗi',
      () async {
        final d = await repo.createDraft('plant');
        final pid = await addPhoto(d.check.id);
        await repo.saveAnalysis(
          checkId: d.check.id,
          identifyJson: _identify(analyzable: false, name: ''),
          resultJson: _minimal([pid], summary: 'Ảnh quá mờ'),
          policyNotes: const [],
          model: 'm',
          promptVersion: 'v',
        );
        final c = await service.buildContent(d.item.id);
        expect(c.allText, contains('Ảnh quá mờ'));
        final bytes = await service.generatePdf(c);
        expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      },
    );

    test('30 lượt: dòng thời gian đủ 30 dòng, PDF dựng được và nhiều trang vẫn có chân trang', () async {
      final d = await repo.createDraft('plant');
      var check = d.check.id;
      for (var i = 0; i < 30; i++) {
        if (i > 0) {
          clock.advance(const Duration(days: 1));
          check = (await repo.startRecheck(d.item.id)).id;
        }
        await repo.saveAnalysis(
          checkId: check,
          identifyJson: _identify(),
          resultJson: _minimal(const [], summary: 'Lượt số $i'),
          policyNotes: const [],
          model: 'm',
          promptVersion: 'v',
          statusLabel: 'Tình trạng $i',
        );
      }
      expect(await service.doneChecks(d.item.id), hasLength(30));
      final c = await service.buildContent(d.item.id);
      final timeline = c.sections.firstWhere(
        (s) => s.title.startsWith('Dòng thời gian'),
      );
      expect(timeline.title, contains('30'));
      expect(timeline.lines, hasLength(30));
      final bytes = await service.generatePdf(c);
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      expect(bytes.length, lessThan(10 * 1024 * 1024));
    });

    test(
      'một ảnh bị xoá khỏi đĩa, ảnh còn lại vẫn nhúng; PDF không lỗi',
      () async {
        final d = await repo.createDraft('plant');
        final a = await addPhoto(d.check.id, cell: 8);
        final b = await addPhoto(d.check.id, cell: 12);
        await repo.saveAnalysis(
          checkId: d.check.id,
          identifyJson: _identify(),
          resultJson: _minimal([a, b]),
          policyNotes: const [],
          model: 'm',
          promptVersion: 'v',
        );
        final photos = await repo.photosOfItem(d.item.id);
        File('${support.path}/items/${d.item.id}/${photos.first.fileName}')
            .deleteSync();
        final c = await service.buildContent(d.item.id);
        final withOne = await service.generatePdf(c);

        Directory('${support.path}/items/${d.item.id}')
            .deleteSync(recursive: true);
        final withNone = await service.generatePdf(c);
        expect(withOne.length, greaterThan(withNone.length));
      },
    );
  });

  group('Chuỗi cực đoan', () {
    final cases = <String, ({String title, String notes, String summary})>{
      'emoji (font không có glyph)': (
        title: 'Cây 🌿😀',
        notes: 'Ghi chú 🌱',
        summary: 'Tóm tắt 🌿🌿 日本語 العربية',
      ),
      'tiêu đề 400 ký tự không khoảng trắng': (
        title: 'A' * 400,
        notes: '',
        summary: 'ổn',
      ),
      'ghi chú 3000 ký tự không khoảng trắng': (
        title: 'Cây',
        notes: 'x' * 3000,
        summary: 'ổn',
      ),
      'tóm tắt 2500 ký tự không khoảng trắng': (
        title: 'Cây',
        notes: '',
        summary: 'Z' * 2500,
      ),
      'ghi chú dài hơn một trang A4 (27000 ký tự, có khoảng trắng)': (
        title: 'Cây',
        notes: 'dòng dài ' * 3000,
        summary: 'ổn',
      ),
      'tóm tắt dài hơn một trang A4 (21000 ký tự, có khoảng trắng)': (
        title: 'Cây',
        notes: '',
        summary: 'từ ngữ ' * 3000,
      ),
    };
    for (final e in cases.entries) {
      test('${e.key} → PDF vẫn dựng được', () async {
        final d = await repo.createDraft('plant');
        await repo.updateInfo(
          d.item.id,
          title: e.value.title,
          notes: e.value.notes,
          tags: const [],
        );
        await repo.saveAnalysis(
          checkId: d.check.id,
          identifyJson: _identify(),
          resultJson: _minimal(const [], summary: e.value.summary),
          policyNotes: const [],
          model: 'm',
          promptVersion: 'v',
        );
        final c = await service.buildContent(d.item.id);
        final bytes = await service.generatePdf(c);
        expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
        expect(
          String.fromCharCodes(bytes.skip(bytes.length - 8)),
          contains('%%EOF'),
        );
      });
    }
  });

  group('PDF không lộ bí mật', () {
    test('không chứa API key, đường dẫn, id hồ sơ/ảnh, tên file ảnh', () async {
      final d = await repo.createDraft('plant');
      final pid = await addPhoto(d.check.id);
      await repo.updateInfo(
        d.item.id,
        title: 'Hồ sơ thử',
        notes: 'ghi chú',
        tags: const [],
      );
      await repo.saveAnalysis(
        checkId: d.check.id,
        identifyJson: _identify(),
        resultJson: _minimal([pid]),
        policyNotes: const [],
        model: 'm',
        promptVersion: 'v',
      );
      final photo = (await repo.photosOfItem(d.item.id)).single;
      final content = await service.buildContent(d.item.id);
      final bytes = await service.generatePdf(content);
      final everything = pdfEverything(bytes);

      final forbidden = <String>[
        _fakeKey,
        'AIza',
        'x-goog-api-key',
        'gemini_api_key',
        support.path,
        temp.path,
        support.path.replaceAll('\\', '/'),
        d.item.id,
        d.check.id,
        pid,
        photo.fileName,
        '.jpg',
        'items/',
        'appraisal.db',
      ];
      for (final f in forbidden) {
        expect(content.allText.contains(f), isFalse, reason: 'allText chứa $f');
        expect(everything.contains(f), isFalse, reason: 'PDF chứa $f');
      }
    });
  });
}
