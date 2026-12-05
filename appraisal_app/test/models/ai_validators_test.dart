import 'package:appraisal_app/models/ai_validators.dart';
import 'package:appraisal_app/models/analysis_modules.dart';
import 'package:appraisal_app/models/category.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> healthJson() => {
  'status': 'unhealthy',
  'urgency': 'soon',
  'issues': [
    {
      'name': 'Lá vàng',
      'evidence': 'mép lá khô',
      'likelyCauses': ['thiếu nước'],
      'severity': 'high',
      'photoIndex': 2,
    },
  ],
  'actions': [
    {'text': 'Tưới đủ nước', 'priority': 'now'},
  ],
};

Map<String, Object?> analysisJson() => {
  'summary': 'Cây thiếu nước',
  'confidence': 80,
  'missingInfo': ['ảnh rễ'],
  'recommendations': ['Tưới đều'],
  'health': healthJson(),
  'care': {
    'tips': ['Đặt nơi sáng'],
    'warnings': <String>[],
  },
};

void main() {
  final required = {CategoryModule.health, CategoryModule.care};

  group('parseAnalysis', () {
    test('happy path', () {
      final r = parseAnalysis(
        analysisJson(),
        requiredModules: required,
        photoCount: 3,
      );
      expect(r.summary, 'Cây thiếu nước');
      expect(r.confidence, 80);
      expect(r.health!.status, HealthStatus.unhealthy);
      expect(r.health!.issues.single.photoIndex, 2);
      expect(r.health!.actions.single.priority, ActionPriority.now);
      expect(r.care!.tips, ['Đặt nơi sáng']);
      expect(r.condition, isNull);
    });

    test('mảng thiếu → []', () {
      final j = analysisJson()
        ..remove('missingInfo')
        ..remove('recommendations');
      (j['health']! as Map).remove('actions');
      (j['health']! as Map).remove('issues');
      final r = parseAnalysis(j, requiredModules: required, photoCount: 3);
      expect(r.missingInfo, isEmpty);
      expect(r.health!.actions, isEmpty);
      expect(r.health!.issues, isEmpty);
    });

    test('thiếu summary → lỗi FormatException (để retry)', () {
      final j = analysisJson()..remove('summary');
      expect(
        () => parseAnalysis(j, requiredModules: required),
        throwsA(isA<FormatException>()),
      );
      final blank = analysisJson()..['summary'] = '   ';
      expect(
        () => parseAnalysis(blank, requiredModules: required),
        throwsA(isA<AiResultFormatException>()),
      );
    });

    test('thiếu module bắt buộc → lỗi', () {
      final j = analysisJson()..remove('health');
      expect(
        () => parseAnalysis(j, requiredModules: required),
        throwsA(isA<FormatException>()),
      );
    });

    test('không phải object / module sai kiểu → lỗi, không TypeError', () {
      expect(
        () => parseAnalysis([1, 2], requiredModules: required),
        throwsA(isA<FormatException>()),
      );
      final j = analysisJson()..['health'] = 'khoẻ';
      expect(
        () => parseAnalysis(j, requiredModules: required),
        throwsA(isA<FormatException>()),
      );
    });

    test('sai kiểu trường con được bỏ qua an toàn', () {
      final j = analysisJson()
        ..['confidence'] = 'cao'
        ..['missingInfo'] = 'x'
        ..['recommendations'] = [1, null, '  ', 'ok'];
      final r = parseAnalysis(j, requiredModules: required);
      expect(r.confidence, 0);
      expect(r.missingInfo, isEmpty);
      expect(r.recommendations, ['ok']);
    });

    test('enum lạ → giá trị an toàn', () {
      final j = analysisJson();
      (j['health']! as Map)['status'] = 'bi_an';
      (j['health']! as Map)['urgency'] = 'asap';
      final r = parseAnalysis(j, requiredModules: required);
      expect(r.health!.status, HealthStatus.unknown);
      expect(r.health!.urgency, Urgency.monitor);
    });

    test('authenticity: verdict/result lạ → inconclusive/notVisible', () {
      final j = {
        'summary': 's',
        'confidence': 50,
        'authenticity': {
          'verdict': 'chac_chan',
          'checkpoints': [
            {'name': 'Mác', 'result': 'ok?'},
          ],
        },
      };
      final r = parseAnalysis(
        j,
        requiredModules: {CategoryModule.authenticity},
      );
      expect(r.authenticity!.verdict, AuthVerdict.inconclusive);
      expect(
        r.authenticity!.checkpoints.single.result,
        CheckpointResult.notVisible,
      );
    });

    test('photoIndex ngoài phạm vi / sai kiểu → null', () {
      for (final Object? bad in [0, -1, 4, 1.5, 'a', null]) {
        final j = analysisJson();
        (j['health']! as Map)['issues'] = <Object?>[
          <String, Object?>{'name': 'Lá vàng', 'photoIndex': bad},
        ];
        final r = parseAnalysis(j, requiredModules: required, photoCount: 3);
        expect(r.health!.issues.single.photoIndex, isNull, reason: '$bad');
      }
    });

    test('confidence được kẹp 0-100', () {
      expect(
        parseAnalysis({'summary': 's', 'confidence': 150}).confidence,
        100,
      );
      expect(parseAnalysis({'summary': 's', 'confidence': -5}).confidence, 0);
    });

    test('module ngoài danh sách bật bị bỏ', () {
      final r = parseAnalysis(
        analysisJson(),
        requiredModules: {CategoryModule.health},
      );
      expect(r.care, isNull);
    });

    test('toJson → parse lại giữ nguyên (đọc từ DB)', () {
      final r = parseAnalysis(
        analysisJson(),
        requiredModules: required,
        photoCount: 3,
      );
      final back = parseAnalysis(r.toJson());
      expect(back.toJson(), r.toJson());
    });
  });

  group('parseIdentify', () {
    Map<String, Object?> base() => {
      'isAnalyzable': true,
      'categoryId': 'plant',
      'name': 'Trầu bà',
      'identifyConfidence': 90,
      'possiblyDangerous': true,
      'suggestedModules': ['health', 'bay_ba', 'health', 'care'],
      'suggestedShots': [
        {'title': 'Mặt dưới lá', 'reason': 'xem sâu'},
        {'title': ''},
        'x',
      ],
    };

    test('happy path, lọc module/ảnh gợi ý lạ', () {
      final r = parseIdentify(
        base(),
        categoryIds: {'plant', 'other'},
        fallbackCategoryId: 'other',
      );
      expect(r.categoryId, 'plant');
      expect(r.possiblyDangerous, isTrue);
      expect(r.suggestedModules, [CategoryModule.health, CategoryModule.care]);
      expect(r.suggestedShots.single.title, 'Mặt dưới lá');
      expect(r.isUncertain, isFalse);
    });

    test('categoryId lạ → fallback; confidence kẹp', () {
      final r = parseIdentify(
        base()
          ..['categoryId'] = 'xe_hoi'
          ..['identifyConfidence'] = 300,
        categoryIds: {'plant', 'other'},
        fallbackCategoryId: 'other',
      );
      expect(r.categoryId, 'other');
      expect(r.identifyConfidence, 100);
    });

    test('thiếu tên khi phân tích được → lỗi', () {
      expect(
        () =>
            parseIdentify(base()..remove('name'), fallbackCategoryId: 'plant'),
        throwsA(isA<FormatException>()),
      );
    });

    test('isAnalyzable=false: không cần tên, có lý do mặc định', () {
      final r = parseIdentify({
        'isAnalyzable': false,
      }, fallbackCategoryId: 'plant');
      expect(r.isAnalyzable, isFalse);
      expect(r.notAnalyzableReason, isNotEmpty);
    });

    test('không phải object → lỗi', () {
      expect(
        () => parseIdentify('x', fallbackCategoryId: 'plant'),
        throwsA(isA<FormatException>()),
      );
    });
  });
}
