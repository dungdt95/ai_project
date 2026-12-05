import 'dart:convert';

import 'package:appraisal_app/models/check.dart';
import 'package:appraisal_app/models/check_photo.dart';
import 'package:appraisal_app/models/image_quality.dart';
import 'package:appraisal_app/models/item.dart';
import 'package:appraisal_app/models/json_reader.dart';
import 'package:flutter_test/flutter_test.dart';

Item sampleItem() => const Item(
  id: 'i1',
  title: 'Trầu bà',
  categoryId: 'plant',
  notes: 'ghi chú',
  tags: ['cây', 'nội thất'],
  isFavorite: true,
  purchasePrice: 150000,
  purchaseCurrency: 'VND',
  latestCheckId: 'c1',
  statusLabel: 'Khoẻ',
  searchText: 'trau ba',
  createdAt: 1000,
  updatedAt: 2000,
);

Check sampleCheck() => const Check(
  id: 'c1',
  itemId: 'i1',
  state: CheckState.done,
  contextAnswers: {
    'location': 'Ban công',
    'recent': ['a', 'b'],
    'watch': true,
    'note': 'ok',
  },
  model: 'gemini',
  promptVersion: 'v1',
  identifyJson: {'name': 'Trầu bà'},
  resultJson: {
    'summary': 'tốt',
    'list': [1, 2],
  },
  priceJson: {'low': 1},
  policyNotes: ['đã hạ độ tin cậy'],
  createdAt: 1000,
  updatedAt: 2000,
);

void main() {
  group('Item', () {
    test('round-trip toJson/fromJson và toRow/fromRow', () {
      final item = sampleItem();
      final viaJson = Item.fromJson(jsonDecode(jsonEncode(item.toJson())));
      expect(viaJson.toJson(), item.toJson());
      final viaRow = Item.fromRow(item.toRow());
      expect(viaRow.toJson(), item.toJson());
      expect(item.toRow()['tags'], isA<String>());
      expect(item.toRow()['is_favorite'], 1);
    });

    test('sai kiểu → DataFormatException tiếng Việt', () {
      final bad = {...sampleItem().toJson(), 'created_at': 'hôm qua'};
      expect(
        () => Item.fromJson(bad),
        throwsA(
          isA<DataFormatException>().having(
            (e) => e.message,
            'message',
            contains('created_at'),
          ),
        ),
      );
      expect(() => Item.fromJson('x'), throwsA(isA<DataFormatException>()));
      expect(
        () => Item.fromJson({...sampleItem().toJson(), 'id': ''}),
        throwsA(isA<DataFormatException>()),
      );
      expect(
        () => Item.fromJson({
          ...sampleItem().toJson(),
          'tags': [1, 2],
        }),
        throwsA(isA<DataFormatException>()),
      );
    });

    test('cột tags JSON hỏng → lỗi rõ ràng', () {
      final row = {...sampleItem().toRow(), 'tags': '{hỏng'};
      expect(() => Item.fromRow(row), throwsA(isA<DataFormatException>()));
    });
  });

  group('Check', () {
    test('round-trip JSON và dòng DB', () {
      final check = sampleCheck();
      expect(
        Check.fromJson(jsonDecode(jsonEncode(check.toJson()))).toJson(),
        check.toJson(),
      );
      final row = check.toRow();
      expect(row['context_json'], isA<String>());
      expect(Check.fromRow(row).toJson(), check.toJson());
    });

    test('cột null được giữ null', () {
      final draft = Check(
        id: 'c',
        itemId: 'i',
        state: CheckState.draft,
        contextAnswers: const {},
        createdAt: 1,
        updatedAt: 1,
      );
      final back = Check.fromRow(draft.toRow());
      expect(back.resultJson, isNull);
      expect(back.policyNotes, isNull);
      expect(back.contextAnswers, isEmpty);
      expect(back.isDraftLike, isTrue);
    });

    test('trạng thái lạ → lỗi', () {
      final bad = {...sampleCheck().toJson(), 'state': 'unknown'};
      expect(() => Check.fromJson(bad), throwsA(isA<DataFormatException>()));
    });

    test('câu trả lời ngữ cảnh sai kiểu bị từ chối', () {
      expect(
        () => validateContextAnswers({'a': 3}),
        throwsA(isA<DataFormatException>()),
      );
      expect(
        () => validateContextAnswers({
          'a': ['x', 1],
        }),
        throwsA(isA<DataFormatException>()),
      );
      expect(validateContextAnswers(null), isEmpty);
      expect(
        validateContextAnswers({
          'a': 'x',
          'b': true,
          'c': ['y'],
        }),
        {
          'a': 'x',
          'b': true,
          'c': ['y'],
        },
      );
    });

    test('JSON cột result hỏng → lỗi', () {
      final row = {...sampleCheck().toRow(), 'result_json': 'không phải json'};
      expect(() => Check.fromRow(row), throwsA(isA<DataFormatException>()));
    });
  });

  group('CheckPhoto và ImageQuality', () {
    final quality = const ImageQuality(
      sharpness: 123.5,
      brightness: 99.25,
      overexposedRatio: 0.1,
      shortSide: 900,
      issues: [ImageIssue.blurry, ImageIssue.lowResolution],
    );

    test('round-trip', () {
      final photo = CheckPhoto(
        id: 'p1',
        checkId: 'c1',
        slotId: 'whole',
        fileName: 'p1.jpg',
        width: 1600,
        height: 1200,
        quality: quality,
        sortOrder: 2,
        createdAt: 5,
      );
      final back = CheckPhoto.fromRow(photo.toRow());
      expect(back.toJson(), photo.toJson());
      expect(back.quality.issues, [
        ImageIssue.blurry,
        ImageIssue.lowResolution,
      ]);
      expect(
        CheckPhoto.fromJson(jsonDecode(jsonEncode(photo.toJson()))).toJson(),
        photo.toJson(),
      );
    });

    test('slot_id null (ảnh thêm) giữ nguyên', () {
      final photo = CheckPhoto(
        id: 'p',
        checkId: 'c',
        fileName: 'p.jpg',
        width: 1,
        height: 1,
        quality: ImageQuality.unknown,
        sortOrder: 0,
        createdAt: 1,
      );
      expect(CheckPhoto.fromRow(photo.toRow()).slotId, isNull);
    });

    test('dữ liệu sai → lỗi tiếng Việt', () {
      expect(
        () => ImageQuality.fromJson({
          'sharpness': 'x',
          'brightness': 1,
          'overexposedRatio': 0,
          'shortSide': 1,
        }),
        throwsA(isA<DataFormatException>()),
      );
      expect(
        () => ImageQuality.fromJson({
          'sharpness': 1,
          'brightness': 1,
          'overexposedRatio': 0,
          'shortSide': 1,
          'issues': ['không_có'],
        }),
        throwsA(isA<DataFormatException>()),
      );
      expect(
        () => CheckPhoto.fromJson({'id': 'p'}),
        throwsA(isA<DataFormatException>()),
      );
    });

    test('mỗi issue có nhãn tiếng Việt', () {
      expect(ImageIssue.blurry.label, 'Ảnh bị mờ');
      expect(ImageIssue.tooDark.label, 'Ảnh quá tối');
      expect(ImageIssue.overexposed.label, 'Ảnh bị lóa');
      expect(ImageIssue.lowResolution.label, 'Độ phân giải thấp');
    });
  });
}
