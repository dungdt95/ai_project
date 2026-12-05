import 'dart:io';

import 'package:appraisal_app/data/category_repository.dart';
import 'package:appraisal_app/data/item_repository.dart';
import 'package:appraisal_app/data/photo_store.dart';
import 'package:appraisal_app/core/ai/disclaimer.dart';
import 'package:appraisal_app/data/report_content.dart';
import 'package:appraisal_app/data/report_pdf.dart';
import 'package:appraisal_app/data/report_service.dart';
import 'package:appraisal_app/models/image_quality.dart';
import 'package:appraisal_app/models/json_reader.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fakes.dart';
import '../helpers/image_fixtures.dart';
import '../helpers/test_data.dart';

Future<ByteData> _loadFromDisk(String path) async =>
    ByteData.sublistView(await File(path).readAsBytes());

Map<String, Object?> _identify() => {
  'isAnalyzable': true,
  'categoryId': 'plant',
  'name': 'Trầu bà lá xẻ',
  'identifyConfidence': 90,
  'possiblyDangerous': false,
  'keyFeatures': ['Lá hình tim'],
};

Map<String, Object?> _result(List<String> photoIds) => {
  'summary':
      'Cây khoẻ, hơi thiếu sáng. Ấ ầ ẩ ẫ ậ Ế ể ễ ệ ỗ ộ Ờ ở ỡ ợ ừ ử ữ ự ỳ ỷ ỹ ỵ',
  'confidence': 80,
  'health': {
    'status': 'minor_issues',
    'urgency': 'monitor',
    'issues': [
      {
        'name': 'Lá hơi vàng',
        'evidence': 'Mép lá',
        'severity': 'low',
        'photoIndex': 1,
      },
    ],
    'actions': [
      {'text': 'Chuyển gần cửa sổ hơn', 'priority': 'soon'},
    ],
  },
  'care': {
    'tips': ['Tưới khi đất khô'],
    'warnings': <String>[],
  },
  'photoIds': photoIds,
};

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
    support = await Directory.systemTemp.createTemp('report_support_');
    temp = await Directory.systemTemp.createTemp('report_tmp_');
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

  Future<({String itemId, String checkId, List<String> photoIds})> seed({
    int photos = 3,
    int width = 2048,
    int height = 1536,
  }) async {
    final draft = await repo.createDraft('plant');
    await repo.updateContext(draft.check.id, {'location': 'Ban công'});
    final ids = <String>[];
    final slots = ['whole', 'leaf_top', 'problem', null];
    for (var i = 0; i < photos; i++) {
      final p = await repo.addPhoto(
        checkId: draft.check.id,
        slotId: slots[i % slots.length],
        jpegBytes: ImageFixtures.jpg(
          ImageFixtures.checker(width: width, height: height, cell: 8 + i),
        ),
        width: width,
        height: height,
        quality: ImageQuality.unknown,
      );
      ids.add(p.id);
    }
    await repo.saveAnalysis(
      checkId: draft.check.id,
      identifyJson: _identify(),
      resultJson: _result(ids),
      policyNotes: const ['Đã điều chỉnh độ tin cậy.'],
      model: 'm',
      promptVersion: 'v',
      identifiedName: 'Trầu bà lá xẻ',
      statusLabel: 'Cần chú ý',
    );
    return (itemId: draft.item.id, checkId: draft.check.id, photoIds: ids);
  }

  group('Font tiếng Việt', () {
    test('NotoSans Regular và Bold phủ đủ ký tự tiếng Việt có dấu', () async {
      const sample =
          'ÀÁẢÃẠĂẰẮẲẴẶÂẦẤẨẪẬĐÈÉẺẼẸÊỀẾỂỄỆÌÍỈĨỊÒÓỎÕỌÔỒỐỔỖỘƠỜỚỞỠỢÙÚỦŨỤƯỪỨỬỮỰỲÝỶỸỴ'
          'àáảãạăằắẳẵặâầấẩẫậđèéẻẽẹêềếểễệìíỉĩịòóỏõọôồốổỗộơờớởỡợùúủũụưừứửữựỳýỷỹỵ';
      for (final f in ['Regular', 'Bold']) {
        final data = await _loadFromDisk('assets/fonts/NotoSans-$f.ttf');
        final map = TtfParser(data).charToGlyphIndexMap;
        final missing = [
          for (final r in sample.runes)
            if (!map.containsKey(r)) String.fromCharCode(r),
        ];
        expect(missing, isEmpty, reason: 'NotoSans-$f thiếu glyph');
        for (final ch in ['•', '–', '·', '…', '₫']) {
          expect(
            map.containsKey(ch.runes.first),
            isTrue,
            reason: '$f thiếu $ch',
          );
        }
      }
    });

    test(
      'font được khai báo trong pubspec và nạp được qua rootBundle',
      () async {
        for (final f in ['Regular', 'Bold']) {
          final data = await rootBundle.load('assets/fonts/NotoSans-$f.ttf');
          expect(data.lengthInBytes, greaterThan(100000));
        }
        expect(
          File('assets/fonts/OFL.txt').readAsStringSync(),
          contains('SIL Open Font License'),
        );
      },
    );
  });

  group('shrinkPhotosForReport', () {
    test('ảnh 2048px được thu về ≤ 800px; ảnh hỏng → null', () {
      final big = ImageFixtures.jpg(
        ImageFixtures.checker(width: 2048, height: 1536),
      );
      final out = shrinkPhotosForReport([
        big,
        Uint8List.fromList([1, 2, 3]),
      ]);
      expect(out[1], isNull);
      final shrunk = out[0];
      expect(shrunk, isNotNull);
      final decoded = img.decodeJpg(shrunk!);
      expect(decoded, isNotNull);
      expect(decoded!.width, 800);
      expect(decoded.height, 600);
    });
  });

  group('ReportService', () {
    test(
      'dựng PDF thật: bắt đầu %PDF, kết thúc %%EOF, nhỏ hơn 10 MB',
      () async {
        final s = await seed(photos: 9);
        final content = await service.buildContent(s.itemId);
        final bytes = await service.generatePdf(content);
        expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
        expect(
          String.fromCharCodes(bytes.skip(bytes.length - 8)),
          contains('%%EOF'),
        );
        expect(bytes.length, lessThan(10 * 1024 * 1024));
        expect(bytes.length, greaterThan(20000));
      },
    );

    test(
      'ảnh nhúng được thu nhỏ: PDF 9 ảnh 2048px nhỏ hơn tổng ảnh gốc',
      () async {
        final s = await seed(photos: 9);
        var originals = 0;
        for (final p in await repo.photosOfItem(s.itemId)) {
          originals += await File(
            '${support.path}/items/${s.itemId}/${p.fileName}',
          ).length();
        }
        final bytes = await service.generatePdf(
          await service.buildContent(s.itemId),
        );
        expect(bytes.length, lessThan(originals));
      },
    );

    test('mọi ký tự trong báo cáo đều có glyph trong font nhúng', () async {
      final s = await seed();
      final content = await service.buildContent(s.itemId);
      final regular = TtfParser(
        await _loadFromDisk('assets/fonts/NotoSans-Regular.ttf'),
      );
      final bold = TtfParser(
        await _loadFromDisk('assets/fonts/NotoSans-Bold.ttf'),
      );
      final missing = {
        for (final r in content.allText.runes)
          if (r > 0x20 &&
              (!regular.charToGlyphIndexMap.containsKey(r) ||
                  !bold.charToGlyphIndexMap.containsKey(r)))
            String.fromCharCode(r),
      };
      expect(missing, isEmpty);
    });

    test('PDF không có ảnh (file ảnh bị xoá) vẫn dựng được', () async {
      final s = await seed(photos: 2);
      await Directory('${support.path}/items/${s.itemId}')
          .delete(recursive: true);
      final bytes = await service.generatePdf(
        await service.buildContent(s.itemId),
      );
      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    });

    test('báo cáo dài tự chia nhiều trang, chân trang có số trang', () async {
      final content = ReportContent(
        itemId: 'x',
        title: 'Báo cáo dài',
        infoLines: const ['Danh mục: Cây cảnh'],
        banners: const [ReportBanner('Cảnh báo', 'Nội dung', danger: true)],
        photos: const [],
        sections: [
          ReportSection('Khuyến nghị', [
            for (var i = 0; i < 150; i++)
              ReportLine(
                ReportLineKind.bullet,
                'Khuyến nghị số $i: ${'chăm sóc cây đều đặn ' * 8}',
              ),
          ]),
        ],
        disclaimer: disclaimerLines('plant'),
        exportedAtText: 'Xuất ngày 05/12/2026 09:00',
      );
      final bytes = await renderReportPdf(
        content,
        regularFont: await _loadFromDisk('assets/fonts/NotoSans-Regular.ttf'),
        boldFont: await _loadFromDisk('assets/fonts/NotoSans-Bold.ttf'),
        photoBytes: const {},
      );
      final text = String.fromCharCodes(bytes);
      final pages = RegExp(r'/Count (\d+)').firstMatch(text)?.group(1);
      expect(int.parse(pages ?? '0'), greaterThan(3));
    });

    test(
      'doneChecks: mới nhất trước, bỏ lượt nháp; buildContent chọn đúng lượt',
      () async {
        final s = await seed(photos: 1);
        clock.advance(const Duration(days: 2));
        final next = await repo.startRecheck(s.itemId);
        // Lượt nháp chưa xong không nằm trong danh sách.
        expect((await service.doneChecks(s.itemId)).map((o) => o.checkId), [
          s.checkId,
        ]);
        await repo.saveAnalysis(
          checkId: next.id,
          identifyJson: _identify(),
          resultJson: _result(const []),
          policyNotes: const [],
          model: 'm',
          promptVersion: 'v',
        );
        final options = await service.doneChecks(s.itemId);
        expect(options.map((o) => o.checkId), [next.id, s.checkId]);

        final latest = await service.buildContent(s.itemId);
        expect(
          latest.sections.any((x) => x.title.startsWith('Dòng thời gian (2')),
          isTrue,
        );
        final older = await service.buildContent(s.itemId, checkId: s.checkId);
        expect(older.photos, hasLength(1));
        final newer = await service.buildContent(s.itemId, checkId: next.id);
        expect(newer.photos, isEmpty);
      },
    );

    test(
      'hồ sơ không tồn tại hoặc chưa có lượt nào → lỗi tiếng Việt',
      () async {
        await expectLater(
          service.buildContent('khong-co'),
          throwsA(
            isA<DataFormatException>().having(
              (e) => e.message,
              'message',
              contains('Không tìm thấy hồ sơ'),
            ),
          ),
        );
        final draft = await repo.createDraft('plant');
        await db.delete(
          'checks',
          where: 'item_id = ?',
          whereArgs: [draft.item.id],
        );
        await expectLater(
          service.buildContent(draft.item.id),
          throwsA(isA<DataFormatException>()),
        );
      },
    );

    test('writeTemp ghi PDF vào thư mục tạm với tên theo ngày', () async {
      final file = await service.writeTemp(
        Uint8List.fromList([37, 80, 68, 70]),
      );
      expect(file.path, startsWith(temp.path));
      expect(file.path.endsWith('bao-cao-giamdinh-20261205.pdf'), isTrue);
      expect(await file.readAsBytes(), [37, 80, 68, 70]);
      expect(service.fileName(), 'bao-cao-giamdinh-20261205.pdf');
    });
  });
}
