import 'dart:io';
import 'dart:typed_data';

import 'package:appraisal_app/data/report_content.dart';
import 'package:appraisal_app/models/check.dart';
import 'package:appraisal_app/models/check_photo.dart';
import 'package:appraisal_app/models/image_quality.dart';
import 'package:appraisal_app/models/item.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';

import '../helpers/m3_fakes.dart';

const _secretFile = 'zz9secretphoto.jpg';
const _itemId = 'item-xyz-123';

Item makeItem({
  String category = 'plant',
  String title = 'Trầu bà của tôi',
  String notes = '',
  int? price,
}) => Item(
  id: _itemId,
  title: title,
  categoryId: category,
  notes: notes,
  tags: const [],
  isFavorite: false,
  purchasePrice: price,
  purchaseCurrency: price == null ? null : 'VND',
  searchText: '',
  createdAt: 1,
  updatedAt: 1,
);

Map<String, Object?> identify({
  String category = 'plant',
  bool dangerous = false,
  int confidence = 90,
}) => {
  'isAnalyzable': true,
  'categoryId': category,
  'name': 'Trầu bà lá xẻ',
  'scientificName': 'Epipremnum aureum',
  'variety': 'Lá xẻ',
  'identifyConfidence': confidence,
  'possiblyDangerous': dangerous,
  'keyFeatures': ['Lá hình tim', 'Gân vàng'],
};

Map<String, Object?> plantResult({
  String status = 'unhealthy',
  String urgency = 'soon',
  List<String> photoIds = const ['p1', 'p2'],
}) => {
  'summary': 'Cây bị vàng lá do tưới nhiều.',
  'confidence': 72,
  'missingInfo': ['Chưa thấy rễ'],
  'recommendations': ['Giảm tưới nước'],
  'health': {
    'status': status,
    'urgency': urgency,
    'issues': [
      {
        'name': 'Vàng lá',
        'evidence': 'Lá dưới ngả vàng',
        'likelyCauses': ['Úng nước', 'Thiếu sáng'],
        'severity': 'medium',
        'photoIndex': 2,
      },
      {'name': 'Đốm nâu', 'evidence': 'x', 'severity': 'low', 'photoIndex': 9},
    ],
    'actions': [
      {'text': 'Để đất khô rồi mới tưới', 'priority': 'now'},
    ],
  },
  'care': {
    'tips': ['Đặt nơi sáng gián tiếp'],
    'warnings': ['Độc với chó mèo nếu nhai'],
  },
  'photoIds': photoIds,
};

Check makeCheck({
  String id = 'c1',
  int createdAt = 1780000000000,
  CheckState state = CheckState.done,
  Map<String, Object?>? identifyJson,
  Map<String, Object?>? resultJson,
  Map<String, Object?>? priceJson,
  Map<String, Object?> context = const {},
  List<String>? notes,
}) => Check(
  id: id,
  itemId: _itemId,
  state: state,
  contextAnswers: context,
  identifyJson: identifyJson,
  resultJson: resultJson,
  priceJson: priceJson,
  policyNotes: notes,
  createdAt: createdAt,
  updatedAt: createdAt,
);

CheckPhoto photo(String id, String? slot, int order, {String check = 'c1'}) =>
    CheckPhoto(
      id: id,
      checkId: check,
      slotId: slot,
      fileName: id == 'p1' ? _secretFile : '$id.jpg',
      width: 100,
      height: 80,
      quality: ImageQuality.unknown,
      sortOrder: order,
      createdAt: 1,
    );

ReportContent compose({
  Item? item,
  String category = 'plant',
  Check? check,
  List<CheckPhoto>? photos,
  List<Check>? all,
}) {
  final c =
      check ??
      makeCheck(
        identifyJson: identify(category: category),
        resultJson: plantResult(),
        context: {'location': 'Ban công', 'watering': '2 ngày/lần'},
        notes: ['Giảm độ tin cậy vì thiếu ảnh.'],
      );
  return composeReport(
    item: item ?? makeItem(category: category),
    category: realCatalog().byId(category),
    check: c,
    photos: photos ?? [photo('p1', 'whole', 0), photo('p2', 'problem', 1)],
    allChecks: all ?? [c],
    exportedAt: DateTime(2026, 12, 5, 9, 30),
  );
}

ReportSection? section(ReportContent c, String title) {
  for (final s in c.sections) {
    if (s.title.startsWith(title)) return s;
  }
  return null;
}

void main() {
  group('Font phủ hết chữ trong báo cáo (không bị ô vuông thiếu glyph)', () {
    test('cây: sức khoẻ + chăm sóc + so sánh + dòng thời gian', () {
      final first = makeCheck(
        id: 'c1',
        createdAt: DateTime(2026, 11, 1).millisecondsSinceEpoch,
        identifyJson: identify(),
        resultJson: plantResult(),
      );
      final second = makeCheck(
        id: 'c2',
        createdAt: DateTime(2026, 12, 1).millisecondsSinceEpoch,
        identifyJson: identify(dangerous: true),
        resultJson: {
          ...plantResult(status: 'critical', urgency: 'urgent'),
          'comparison': {'trend': 'worse', 'notes': 'Xấu đi rõ'},
        },
      );
      final c = compose(check: second, all: [first, second]);
      expect(missingGlyphs(c.allText), isEmpty);
    });

    test('quần áo: hạng, xác thực, giá VND/USD', () {
      for (final cur in ['VND', 'USD']) {
        final c = composeReport(
          item: makeItem(category: 'clothing', price: 200000),
          category: realCatalog().byId('clothing'),
          check: makeCheck(
            identifyJson: {
              ...identify(category: 'clothing'),
              'brand': 'Áo ơ',
            },
            resultJson: {
              'summary': 'Áo còn tốt',
              'confidence': 80,
              'condition': {'grade': 'C', 'description': 'Sờn', 'defects': []},
              'authenticity': {
                'verdict': 'likely_fake',
                'checkpoints': [
                  {'name': 'Mác', 'observation': 'lạ', 'result': 'fail'},
                ],
                'redFlags': ['Lệch'],
              },
              'photoIds': <String>[],
            },
            priceJson: {
              'currency': cur,
              'low': 1200.5,
              'high': 1500000,
              'grounded': true,
              'sources': [
                {'uri': 'https://a.vn/x', 'title': 'Nguồn'},
              ],
            },
            context: {'want_price': true, 'check_authenticity': true},
          ),
          photos: const [],
          allChecks: const [],
          exportedAt: DateTime(2026, 1, 1),
        );
        expect(missingGlyphs(c.allText), isEmpty, reason: cur);
      }
    });
  });

  group('Nội dung báo cáo cây cảnh', () {
    test('đủ các phần: tên, danh mục, ngày, ngữ cảnh, nhận dạng, sức khoẻ, chăm sóc', () {
      final c = compose();
      expect(c.title, 'Trầu bà của tôi');
      expect(c.infoLines.first, 'Danh mục: Cây cảnh');
      expect(c.infoLines[1], startsWith('Ngày kiểm tra: '));
      final titles = [for (final s in c.sections) s.title];
      expect(titles, [
        'Thông tin bạn cung cấp',
        'Tóm tắt',
        'Nhận dạng',
        'Sức khoẻ',
        'Chăm sóc & cảnh báo',
        'Thông tin còn thiếu',
        'Khuyến nghị',
        'Điều chỉnh của ứng dụng',
      ]);
      final ctx = section(
        c,
        'Thông tin bạn cung cấp',
      )?.lines.map((l) => l.text);
      expect(ctx, contains('Cây đặt ở đâu? Ban công'));
      expect(ctx, contains('Tưới bao lâu một lần? 2 ngày/lần'));
      final health = section(c, 'Sức khoẻ')!;
      expect(health.tone, ReportTone.caution);
      final texts = health.lines.map((l) => l.text).toList();
      expect(texts, contains('Có vấn đề · Nên xử lý sớm'));
      expect(texts, contains('Vàng lá – mức vừa (Ảnh 2)'));
      expect(texts, contains('Căn cứ: Lá dưới ngả vàng'));
      expect(texts, contains('Nguyên nhân có thể: Úng nước; Thiếu sáng'));
      // photoIndex 9 ngoài phạm vi → không in tham chiếu ảnh.
      expect(texts, contains('Đốm nâu – mức nhẹ'));
      expect(texts, contains('Làm ngay: Để đất khô rồi mới tưới'));
      expect(c.allText, contains('Độc với chó mèo nếu nhai'));
      expect(c.allText, contains('Giảm độ tin cậy vì thiếu ảnh.'));
      expect(c.allText, contains('Độ tin cậy: Cao (72/100)'));
    });

    test('miễn trừ theo danh mục: cây có cảnh báo ăn/uống/làm thuốc', () {
      final c = compose();
      expect(c.disclaimer.join(' '), contains('ăn, uống hay làm thuốc'));
      expect(c.disclaimer.join(' '), isNot(contains('thú y')));
      expect(c.allText, contains('Miễn trừ trách nhiệm'));
    });

    test('động vật: miễn trừ thêm "không thay thế bác sĩ thú y"', () {
      final c = compose(
        category: 'animal',
        item: makeItem(category: 'animal'),
        check: makeCheck(
          identifyJson: identify(category: 'animal'),
          resultJson: plantResult(),
        ),
      );
      expect(c.disclaimer.join(' '), contains('bác sĩ thú y'));
    });

    test('ảnh đánh số theo thứ tự AI nhận (photoIds), chú thích theo ô', () {
      final c = compose(
        check: makeCheck(
          identifyJson: identify(),
          resultJson: plantResult(photoIds: ['p2', 'p1']),
        ),
        photos: [photo('p1', 'whole', 0), photo('p2', 'problem', 1)],
      );
      expect(c.photos.map((p) => p.caption).toList(), [
        'Ảnh 1: Vùng bất thường',
        'Ảnh 2: Toàn cây',
      ]);
    });

    test(
      'ảnh ngoài photoIds đánh số nối tiếp; ảnh không ô → "Ảnh bổ sung"',
      () {
        final c = compose(
          check: makeCheck(
            identifyJson: identify(),
            resultJson: plantResult(photoIds: ['p1']),
          ),
          photos: [
            photo('p3', null, 5),
            photo('p1', 'whole', 0),
            photo('p4', null, 2),
          ],
        );
        expect(c.photos.map((p) => p.caption).toList(), [
          'Ảnh 1: Toàn cây',
          'Ảnh 2: Ảnh bổ sung',
          'Ảnh 3: Ảnh bổ sung',
        ]);
        expect(c.photos[1].photoId, 'p4');
      },
    );

    test('banner khẩn cấp và nguy hiểm đứng đầu khi có', () {
      final c = compose(
        check: makeCheck(
          identifyJson: identify(dangerous: true),
          resultJson: plantResult(status: 'critical', urgency: 'urgent'),
        ),
      );
      expect(c.banners.map((b) => b.title), [
        'Cần xử lý khẩn cấp',
        'Có thể nguy hiểm',
      ]);
      expect(c.banners.first.danger, isTrue);
      expect(c.banners.last.danger, isFalse);
      expect(section(c, 'Sức khoẻ')!.tone, ReportTone.danger);
    });

    test('không khẩn cấp/không nguy hiểm → không có banner', () {
      expect(compose().banners, isEmpty);
    });

    test(
      'tên trống → dùng tên nhận dạng; không có cả hai → "Hồ sơ chưa đặt tên"',
      () {
        expect(compose(item: makeItem(title: '  ')).title, 'Trầu bà lá xẻ');
        final c = compose(
          item: makeItem(title: ''),
          check: makeCheck(state: CheckState.draft),
        );
        expect(c.title, 'Hồ sơ chưa đặt tên');
      },
    );

    test('ghi chú và giá mua của hồ sơ được in', () {
      final c = compose(item: makeItem(notes: 'Mua ở chợ hoa', price: 150000));
      expect(c.infoLines, contains('Ghi chú: Mua ở chợ hoa'));
      expect(c.infoLines.any((l) => l.startsWith('Giá mua: 150.000')), isTrue);
    });
  });

  group('Dòng thời gian', () {
    test(
      '> 1 lượt: có dòng thời gian, mới nhất trước, đánh dấu lượt đang xuất',
      () {
        final first = makeCheck(
          id: 'c1',
          createdAt: DateTime(2026, 11, 1).millisecondsSinceEpoch,
          identifyJson: identify(),
          resultJson: plantResult(status: 'unhealthy', urgency: 'soon'),
        );
        final second = makeCheck(
          id: 'c2',
          createdAt: DateTime(2026, 12, 1).millisecondsSinceEpoch,
          identifyJson: identify(),
          resultJson: {
            ...plantResult(status: 'healthy', urgency: 'none'),
            'comparison': {'trend': 'improved', 'notes': 'Lá xanh trở lại'},
          },
        );
        final c = compose(check: second, all: [first, second]);
        final t = section(c, 'Dòng thời gian')!;
        expect(t.title, 'Dòng thời gian (2 lần)');
        expect(t.lines.map((l) => l.text).toList(), [
          '01/12/2026 – Khoẻ · Tốt lên (lượt trong báo cáo này)',
          '01/11/2026 – Có vấn đề',
        ]);
        expect(section(c, 'So sánh lần trước')!.lines.first.text, 'Tốt lên');
      },
    );

    test('chỉ 1 lượt → không có dòng thời gian', () {
      expect(section(compose(), 'Dòng thời gian'), isNull);
    });

    test('lượt nháp không tính vào dòng thời gian', () {
      final done = makeCheck(
        identifyJson: identify(),
        resultJson: plantResult(),
      );
      final draft = makeCheck(id: 'c9', state: CheckState.draft);
      expect(
        section(compose(check: done, all: [done, draft]), 'Dòng thời gian'),
        isNull,
      );
    });
  });

  group('Quần áo: tình trạng, xác thực, giá', () {
    final clothingResult = {
      'summary': 'Áo còn tốt',
      'confidence': 80,
      'condition': {
        'grade': 'B',
        'description': 'Hơi sờn gấu',
        'defects': [
          {'text': 'Sờn gấu', 'photoIndex': 1},
        ],
      },
      'authenticity': {
        'verdict': 'suspicious',
        'checkpoints': [
          {
            'name': 'Mác cổ',
            'observation': 'Font lạ',
            'result': 'concern',
            'photoIndex': 1,
          },
        ],
        'redFlags': ['Đường may lệch'],
      },
      'photoIds': ['p1'],
    };
    final ctx = {'check_authenticity': true, 'want_price': true};

    ReportContent clothing({
      Map<String, Object?>? price,
      Map<String, Object?>? context,
    }) => compose(
      category: 'clothing',
      item: makeItem(category: 'clothing'),
      check: makeCheck(
        identifyJson: {
          ...identify(category: 'clothing'),
          'brand': 'Uniqlo',
        },
        resultJson: clothingResult,
        priceJson: price,
        context: context ?? ctx,
      ),
      photos: [photo('p1', 'front', 0)],
    );

    test('tình trạng và xác thực được in; không có miễn trừ thú y/ăn uống', () {
      final c = clothing();
      expect(
        section(c, 'Tình trạng')!.lines.first.text,
        'Hạng B – Tốt, lỗi rất nhỏ',
      );
      final texts = section(c, 'Xác thực')!.lines.map((l) => l.text).toList();
      expect(texts, contains('Có điểm đáng ngờ'));
      expect(texts, contains('Mác cổ: Đáng ngờ (Ảnh 1)'));
      expect(texts, contains('Đường may lệch'));
      expect(c.allText, contains('Hãng: Uniqlo'));
      expect(c.disclaimer.length, 1);
    });

    test('có giá + nguồn: in khoảng giá, căn cứ, nguồn', () {
      final c = clothing(
        price: {
          'currency': 'VND',
          'low': 150000,
          'high': 250000,
          'basis': 'Giá đồ si cùng hãng',
          'grounded': true,
          'sources': [
            {'uri': 'https://example.com/ao', 'title': 'Chợ đồ si'},
          ],
        },
      );
      final texts = section(
        c,
        'Giá bán lại',
      )!.lines.map((l) => l.text).toList();
      expect(texts.first, contains('150.000'));
      expect(texts.first, contains('250.000'));
      expect(texts, contains('Căn cứ: Giá đồ si cùng hãng'));
      expect(texts, contains('Chợ đồ si – https://example.com/ao'));
      expect(texts.join(), isNot(contains('không có nguồn')));
    });

    test(
      'giá không có nguồn → nhãn "AI ước lượng, không có nguồn tham khảo"',
      () {
        final c = clothing(
          price: {
            'currency': 'VND',
            'low': 100000,
            'high': 100000,
            'grounded': false,
          },
        );
        final texts = section(
          c,
          'Giá bán lại',
        )!.lines.map((l) => l.text).toList();
        expect(texts, contains('AI ước lượng, không có nguồn tham khảo.'));
      },
    );

    test('nhận dạng thấp → "chưa đủ cơ sở ước giá"', () {
      final c = clothing(price: {'skipReason': 'lowConfidence'});
      expect(
        section(c, 'Giá bán lại')!.lines.first.text,
        startsWith('Chưa đủ cơ sở ước giá'),
      );
    });

    test('bật ước giá nhưng chưa có giá → ghi chưa có ước giá', () {
      final c = clothing();
      expect(
        section(c, 'Giá bán lại')!.lines.first.text,
        'Chưa có ước giá cho lượt kiểm tra này.',
      );
    });

    test('không bật ước giá → không có phần Giá', () {
      final c = clothing(
        context: {'check_authenticity': true, 'want_price': false},
      );
      expect(section(c, 'Giá bán lại'), isNull);
    });

    test('cây cảnh không bao giờ có phần Giá', () {
      expect(section(compose(), 'Giá bán lại'), isNull);
    });
  });

  group('An toàn và dữ liệu hỏng', () {
    test('nội dung không chứa tên file, id nội bộ, đường dẫn hay API key', () {
      final c = compose();
      final text = c.allText;
      expect(text, isNot(contains(_secretFile)));
      expect(text, isNot(contains('.jpg')));
      expect(text, isNot(contains(_itemId)));
      expect(text, isNot(contains('items/')));
      expect(text, isNot(contains('appraisal.db')));
      expect(text.toLowerCase(), isNot(contains('api key')));
      expect(text, isNot(contains('AIza')));
      expect(text, isNot(contains('x-goog')));
    });

    test('chân trang cố định và chuỗi không dùng từ cấm', () {
      final c = compose();
      expect(
        reportFooterText,
        'Tạo bởi Giám Định AI – kết quả chỉ mang tính tham khảo',
      );
      final lower = c.allText.toLowerCase();
      expect(lower, isNot(contains('chứng nhận')));
      expect(lower, isNot(contains('100%')));
      expect(lower, isNot(contains('đảm bảo')));
    });

    test('kết quả đã lưu hỏng → báo không đọc được, không ném lỗi', () {
      final c = compose(
        check: makeCheck(
          identifyJson: identify(),
          resultJson: {'confidence': 50},
        ),
      );
      expect(
        section(c, 'Kết quả')!.lines.first.text,
        contains('không đọc được'),
      );
      expect(c.banners, isEmpty);
    });

    test('lượt chưa xong → nói chưa có kết quả', () {
      final c = compose(check: makeCheck(state: CheckState.failed));
      expect(
        section(c, 'Kết quả')!.lines.first.text,
        contains('chưa có kết quả'),
      );
    });

    test('giá lưu hỏng → coi như chưa có giá', () {
      final c = composeReport(
        item: makeItem(category: 'clothing'),
        category: realCatalog().byId('clothing'),
        check: makeCheck(
          identifyJson: identify(category: 'clothing'),
          resultJson: {
            'summary': 's',
            'confidence': 50,
            'photoIds': <String>[],
          },
          priceJson: {'low': 'abc'},
          context: {'want_price': true},
        ),
        photos: const [],
        allChecks: const [],
        exportedAt: DateTime(2026, 1, 1),
      );
      expect(
        section(c, 'Giá bán lại')!.lines.first.text,
        contains('Chưa có ước giá'),
      );
    });
  });
}

/// Ký tự (trừ khoảng trắng) mà font Noto Sans đóng gói không có.
Set<String> missingGlyphs(String text) {
  TtfParser load(String f) => TtfParser(
    ByteData.sublistView(
      File('assets/fonts/NotoSans-$f.ttf').readAsBytesSync(),
    ),
  );
  final maps = [load('Regular'), load('Bold')];
  return {
    for (final r in text.runes)
      if (r > 0x20 && maps.any((m) => !m.charToGlyphIndexMap.containsKey(r)))
        String.fromCharCode(r),
  };
}
