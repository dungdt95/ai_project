import 'dart:convert';

import 'package:appraisal_app/core/ai/gemini_client.dart';
import 'package:appraisal_app/models/ai_validators.dart';
import 'package:appraisal_app/models/analysis_modules.dart';
import 'package:appraisal_app/models/category.dart';
import 'package:appraisal_app/models/identify_result.dart';
import 'package:flutter_test/flutter_test.dart';

/// JSON có dạng output thật của Gemini (docs/SPIKE.md): module tuỳ chọn bị bỏ,
/// mảng con không bắt buộc bị bỏ hẳn, null cho module không áp dụng.
void main() {
  final health = {CategoryModule.health, CategoryModule.care};

  Map<String, Object?> base() => <String, Object?>{
    'summary': 'Mèo hơi mệt',
    'confidence': 85,
    'health': <String, Object?>{'status': 'unhealthy', 'urgency': 'soon'},
    'care': <String, Object?>{
      'tips': ['Giữ ấm'],
    },
  };

  group('parseAnalysis: hình dạng JSON thật', () {
    test('mảng con của module bị bỏ hẳn -> []', () {
      final r = parseAnalysis(base(), requiredModules: health);
      expect(r.health!.issues, isEmpty);
      expect(r.health!.actions, isEmpty);
      expect(r.care!.warnings, isEmpty);
      expect(r.missingInfo, isEmpty);
      expect(r.recommendations, isEmpty);
    });

    test('module không bật là null: không bắt buộc thì bỏ qua', () {
      final j = base()..['condition'] = null;
      final r = parseAnalysis(j, requiredModules: health);
      expect(r.condition, isNull);
    });

    test('module bắt buộc là null -> lỗi (để retry)', () {
      for (final m in ['health', 'care']) {
        final j = base()..[m] = null;
        expect(
          () => parseAnalysis(j, requiredModules: health),
          throwsA(isA<AiResultFormatException>()),
          reason: m,
        );
      }
    });

    test('module bắt buộc là mảng/chuỗi/số -> lỗi, không TypeError', () {
      for (final bad in [<Object?>[], 'x', 3, true]) {
        final j = base()..['health'] = bad;
        expect(
          () => parseAnalysis(j, requiredModules: health),
          throwsA(isA<FormatException>()),
          reason: '$bad',
        );
      }
    });

    test('module rỗng {} vẫn hợp lệ với giá trị an toàn', () {
      final j = base()..['health'] = <String, Object?>{};
      final r = parseAnalysis(j, requiredModules: health);
      expect(r.health!.status, HealthStatus.unknown);
      expect(r.health!.urgency, Urgency.monitor);
    });

    test('mục trong mảng là null/chuỗi/số bị bỏ, mục hợp lệ giữ lại', () {
      final j = base();
      (j['health']! as Map)['issues'] = [
        null,
        'x',
        5,
        {'name': 'Ho', 'severity': 'low'},
        {'evidence': 'không tên'},
        {'name': '   '},
      ];
      (j['health']! as Map)['actions'] = [
        {'text': 'Đi thú y', 'priority': 'now'},
        {'priority': 'now'},
        [],
      ];
      final r = parseAnalysis(j, requiredModules: health);
      expect(r.health!.issues.map((i) => i.name), ['Ho']);
      expect(r.health!.actions.map((a) => a.text), ['Đi thú y']);
    });

    test('likelyCauses sai kiểu -> []', () {
      final j = base();
      (j['health']! as Map)['issues'] = [
        {'name': 'a', 'likelyCauses': 'một chuỗi'},
        {
          'name': 'b',
          'likelyCauses': [1, null, 'ok'],
        },
      ];
      final r = parseAnalysis(j, requiredModules: health);
      expect(r.health!.issues[0].likelyCauses, isEmpty);
      expect(r.health!.issues[1].likelyCauses, ['ok']);
    });

    test('summary chỉ khoảng trắng / không phải chuỗi -> lỗi', () {
      for (final bad in ['   ', null, 5, <Object?>[]]) {
        final j = base()..['summary'] = bad;
        expect(
          () => parseAnalysis(j, requiredModules: health),
          throwsA(isA<AiResultFormatException>()),
          reason: '$bad',
        );
      }
    });

    test('tên key lạ / khoá không phải chuỗi trong module không làm crash', () {
      final j = base();
      j['health'] = <Object?, Object?>{1: 'x', 'status': 'healthy'};
      expect(() => parseAnalysis(j, requiredModules: health), returnsNormally);
    });
  });

  group('confidence và số', () {
    int conf(Object? v) =>
        parseAnalysis({'summary': 's', 'confidence': v}).confidence;

    test('kẹp 0..100 và làm tròn', () {
      expect(conf(150), 100);
      expect(conf(-5), 0);
      expect(conf(12.7), 13);
      expect(conf(12.2), 12);
      expect(conf(0), 0);
      expect(conf(100), 100);
      expect(conf(1e12), 100);
      expect(conf(-1e12), 0);
    });

    test('NaN / Infinity / null / bool / list -> 0', () {
      for (final v in [double.nan, double.infinity, double.negativeInfinity]) {
        expect(conf(v), 0, reason: '$v');
      }
      for (final v in [null, true, <Object?>[], <String, Object?>{}]) {
        expect(conf(v), 0, reason: '$v');
      }
    });

    test('số dạng chuỗi "85" được đọc là 85 (không âm thầm về 0)', () {
      expect(conf('85'), 85);
      expect(conf(' 85 '), 85);
    });

    test('identifyConfidence cũng kẹp và làm tròn', () {
      Object? call(Object? v) => parseIdentify({
        'name': 'x',
        'identifyConfidence': v,
      }, fallbackCategoryId: 'plant').identifyConfidence;
      expect(call(150), 100);
      expect(call(-5), 0);
      expect(call(12.7), 13);
      expect(call('90'), 90);
    });
  });

  group('photoIndex', () {
    int? idx(Object? v, {int? count = 3}) {
      final j = base();
      (j['health']! as Map)['issues'] = [
        {'name': 'a', 'photoIndex': v},
      ];
      return parseAnalysis(
        j,
        requiredModules: health,
        photoCount: count,
      ).health!.issues.single.photoIndex;
    }

    test('hợp lệ 1..N', () {
      expect(idx(1), 1);
      expect(idx(3), 3);
      expect(idx(2.0), 2);
    });

    test('0, 9 (vượt), âm -> null', () {
      expect(idx(0), isNull);
      expect(idx(9), isNull);
      expect(idx(-1), isNull);
      expect(idx(4), isNull);
    });

    test('"2" dạng chuỗi -> null hoặc 2, không crash', () {
      final v = idx('2');
      expect(v == null || v == 2, isTrue);
    });

    test('NaN/Infinity/bool/null -> null', () {
      for (final v in [double.nan, double.infinity, true, null, <Object?>[]]) {
        expect(idx(v), isNull, reason: '$v');
      }
    });

    test('photoCount null: chấp nhận mọi số nguyên dương', () {
      expect(idx(99, count: null), 99);
      expect(idx(0, count: null), isNull);
    });

    test('photoCount = 0: mọi photoIndex đều null', () {
      expect(idx(1, count: 0), isNull);
    });

    test('condition.defects và checkpoints cũng kiểm photoIndex', () {
      final r = parseAnalysis(
        {
          'summary': 's',
          'condition': {
            'grade': 'B',
            'defects': [
              {'text': 'sờn', 'photoIndex': 7},
            ],
          },
          'authenticity': {
            'verdict': 'suspicious',
            'checkpoints': [
              {'name': 'mác', 'result': 'pass', 'photoIndex': 7},
              {'name': 'khoá', 'result': 'pass', 'photoIndex': 2},
            ],
          },
        },
        requiredModules: {
          CategoryModule.condition,
          CategoryModule.authenticity,
        },
        photoCount: 2,
      );
      expect(r.condition!.defects.single.photoIndex, isNull);
      expect(r.authenticity!.checkpoints.map((c) => c.photoIndex), [null, 2]);
    });
  });

  group('enum viết hoa / khác dạng', () {
    HealthModule h(Map<String, Object?> m) => parseAnalysis(
      {'summary': 's', 'health': m},
      requiredModules: {CategoryModule.health},
    ).health!;

    test('"URGENT"/"Urgent" không bị hạ xuống monitor', () {
      expect(h({'urgency': 'URGENT'}).urgency, Urgency.urgent);
      expect(h({'urgency': 'Urgent'}).urgency, Urgency.urgent);
    });

    test('"CRITICAL", "HIGH" được nhận ra', () {
      expect(h({'status': 'CRITICAL'}).status, HealthStatus.critical);
      expect(
        h({
          'issues': [
            {'name': 'a', 'severity': 'HIGH'},
          ],
        }).issues.single.severity,
        Severity.high,
      );
    });

    test('enum là số / null / bool -> giá trị an toàn', () {
      final m = h({
        'status': 1,
        'urgency': null,
        'issues': [
          {'name': 'a', 'severity': true},
        ],
      });
      expect(m.status, HealthStatus.unknown);
      expect(m.urgency, Urgency.monitor);
      expect(m.issues.single.severity, Severity.medium);
    });

    test('grade chữ thường / chữ lạ / null', () {
      ConditionGrade? g(Object? v) => parseAnalysis(
        {
          'summary': 's',
          'condition': {'grade': v},
        },
        requiredModules: {CategoryModule.condition},
      ).condition!.grade;
      expect(g('b'), ConditionGrade.b);
      expect(g(' C '), ConditionGrade.c);
      expect(g('Z'), anyOf(isNull, isA<ConditionGrade>()));
      expect(g(null), anyOf(isNull, isA<ConditionGrade>()));
    });

    test('verdict viết hoa "LIKELY_AUTHENTIC" không thành authentic nhầm', () {
      final r = parseAnalysis(
        {
          'summary': 's',
          'authenticity': {'verdict': 'LIKELY_FAKE', 'checkpoints': []},
        },
        requiredModules: {CategoryModule.authenticity},
      );
      // Chấp nhận inconclusive (an toàn) hoặc likelyFake (đọc đúng), không được authentic.
      expect(r.authenticity!.verdict, isNot(AuthVerdict.likelyAuthentic));
    });
  });

  group('parseIdentify: suggestedModules và dữ liệu lạ', () {
    IdentifyResult id(Map<String, Object?> extra) => parseIdentify({
      'name': 'x',
      'identifyConfidence': 80,
      ...extra,
    }, fallbackCategoryId: 'other');

    test('giá trị lạ, trùng, hoa/thường, identify, price bị lọc đúng', () {
      final r = id({
        'suggestedModules': [
          'care',
          'care',
          'health',
          'Care',
          'HEALTH',
          'identify',
          'price',
          'care_guide',
          'Gợi ý phối đồ',
          '',
          5,
          null,
        ],
      });
      expect(r.suggestedModules, [CategoryModule.care, CategoryModule.health]);
    });

    test('suggestedModules không phải mảng -> rỗng', () {
      for (final v in [
        'care',
        5,
        {'a': 1},
        null,
      ]) {
        expect(id({'suggestedModules': v}).suggestedModules, isEmpty);
      }
    });

    test('suggestedShots: bỏ mục không có title, slotId null giữ nguyên', () {
      final r = id({
        'suggestedShots': [
          {'title': 'Mặt dưới lá', 'reason': 'xem sâu', 'slotId': null},
          {'reason': 'thiếu title'},
          {'title': '  '},
          'x',
          null,
          {'title': 'Gốc', 'slotId': 5},
        ],
      });
      expect(r.suggestedShots.map((s) => s.title), ['Mặt dưới lá', 'Gốc']);
      expect(r.suggestedShots.first.slotId, isNull);
      expect(r.suggestedShots.last.slotId, isNull);
    });

    test('isAnalyzable dạng chuỗi "false" không làm crash', () {
      expect(() => id({'isAnalyzable': 'false'}), returnsNormally);
    });

    test(
      'isAnalyzable=false: tên rỗng/null được phép, lý do trống -> mặc định',
      () {
        final r = parseIdentify({
          'isAnalyzable': false,
          'name': null,
          'notAnalyzableReason': '  ',
        }, fallbackCategoryId: 'plant');
        expect(r.isAnalyzable, isFalse);
        expect(r.notAnalyzableReason, isNotEmpty);
      },
    );

    test('possiblyDangerous "true" (chuỗi) không được coi là true thật', () {
      expect(id({'possiblyDangerous': 'true'}).possiblyDangerous, isFalse);
      expect(id({'possiblyDangerous': true}).possiblyDangerous, isTrue);
    });

    test('keyFeatures lẫn kiểu', () {
      expect(
        id({
          'keyFeatures': ['a', 1, null, ' b '],
        }).keyFeatures,
        ['a', 'b'],
      );
    });

    test('toJson -> parseIdentify giữ nguyên (đọc lại từ DB)', () {
      final r = id({
        'scientificName': 'Felis',
        'suggestedModules': ['care'],
        'suggestedShots': [
          {'title': 'Gốc', 'reason': 'r'},
        ],
      });
      final again = parseIdentify(
        jsonDecode(jsonEncode(r.toJson())),
        fallbackCategoryId: 'x',
      );
      expect(again.toJson(), r.toJson());
    });
  });

  group('decodeAiJson: bọc markdown / chữ thừa', () {
    test('```json ... ``` và ``` ... ```', () {
      expect(decodeAiJson('```json\n{"a":1}\n```'), {'a': 1});
      expect(decodeAiJson('```\n{"a":1}\n```'), {'a': 1});
      expect(decodeAiJson('  ```json {"a":1} ```  '), {'a': 1});
    });

    test('JSON sạch, có khoảng trắng/BOM-free', () {
      expect(decodeAiJson('\n\n {"a":[1,2]} \n'), {
        'a': [1, 2],
      });
    });

    test('chữ thừa trước/sau rào markdown -> FormatException (để retry)', () {
      expect(
        () => decodeAiJson('Đây là kết quả:\n```json\n{"a":1}\n```'),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => decodeAiJson('{"a":1}\nHy vọng giúp ích'),
        throwsA(isA<FormatException>()),
      );
    });

    test('chuỗi rỗng / chỉ rào / cụt -> FormatException, không TypeError', () {
      for (final t in [
        '',
        '   ',
        '```json\n```',
        '{"a":',
        '```json\n{"a":1}',
      ]) {
        expect(
          () => decodeAiJson(t),
          throwsA(isA<FormatException>()),
          reason: t,
        );
      }
    });

    test('JSON hợp lệ nhưng không phải object -> parse báo AiResultFormatException', () {
      for (final t in ['[1,2]', '"x"', '5', 'null', 'true']) {
        final j = decodeAiJson(t);
        expect(
          () => parseAnalysis(j),
          throwsA(isA<AiResultFormatException>()),
          reason: t,
        );
        expect(
          () => parseIdentify(j, fallbackCategoryId: 'x'),
          throwsA(isA<AiResultFormatException>()),
          reason: t,
        );
      }
    });

    test('rào markdown + tiếng Việt + ký tự đặc biệt giữ nguyên', () {
      final j = decodeAiJson(
        '```json\n{"summary":"Lá úa \\"đốm\\" – ổn"}\n```',
      );
      expect(parseAnalysis(j).summary, 'Lá úa "đốm" – ổn');
    });
  });
}
