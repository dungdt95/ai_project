import 'package:appraisal_app/core/ai/schema_builder.dart';
import 'package:appraisal_app/models/ai_validators.dart';
import 'package:appraisal_app/models/analysis_modules.dart';
import 'package:appraisal_app/models/analysis_result.dart';
import 'package:appraisal_app/models/category.dart';
import 'package:appraisal_app/models/check.dart';
import 'package:appraisal_app/models/check_photo.dart';
import 'package:appraisal_app/models/chat_message.dart';
import 'package:appraisal_app/models/identify_result.dart';
import 'package:appraisal_app/models/image_quality.dart';
import 'package:appraisal_app/models/json_reader.dart';
import 'package:appraisal_app/models/result_policy.dart';
import 'package:appraisal_app/models/status_filter.dart';
import 'package:appraisal_app/models/timeline.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> careOnly({Object? comparison}) => {
  'summary': 'Tóm tắt',
  'confidence': 80,
  'care': {'tips': <String>[], 'warnings': <String>[]},
  'comparison': ?comparison,
};

Check doneCheck(String id, int at, {Map<String, Object?>? result}) => Check(
  id: id,
  itemId: 'i',
  state: CheckState.done,
  contextAnswers: const {},
  resultJson: result ?? careOnly(),
  createdAt: at,
  updatedAt: at,
);

CheckPhoto photo(String id, String checkId, String? slot) => CheckPhoto(
  id: id,
  checkId: checkId,
  slotId: slot,
  fileName: '$id.jpg',
  width: 1,
  height: 1,
  quality: ImageQuality.unknown,
  sortOrder: 0,
  createdAt: 1,
);

void main() {
  group('schema comparison', () {
    final modules = [CategoryModule.care];

    test('mặc định không có comparison', () {
      final s = SchemaBuilder.analysis(modules: modules);
      expect((s['properties']! as Map).containsKey('comparison'), isFalse);
      expect(s['required'], isNot(contains('comparison')));
    });

    test('withComparison: có object trend (enum) + notes, bắt buộc', () {
      final s = SchemaBuilder.analysis(modules: modules, withComparison: true);
      final c = (s['properties']! as Map)['comparison']! as Map;
      final props = c['properties']! as Map;
      expect((props['trend']! as Map)['enum'], [
        'improved',
        'same',
        'worse',
        'unknown',
      ]);
      expect(props['notes'], isNotNull);
      expect(c['required'], ['trend', 'notes']);
      expect(s['required'], contains('comparison'));
    });
  });

  group('validator comparison', () {
    test('enum không phân biệt hoa thường / khoảng trắng', () {
      for (final v in ['IMPROVED', ' Improved ', 'improved']) {
        final r = parseAnalysis(
          careOnly(comparison: {'trend': v, 'notes': ' đỡ hơn '}),
        );
        expect(r.comparison?.trend, ComparisonTrend.improved, reason: v);
        expect(r.comparison?.notes, 'đỡ hơn');
      }
      expect(
        parseAnalysis(careOnly(comparison: {'trend': 'WORSE'}))
            .comparison
            ?.trend,
        ComparisonTrend.worse,
      );
    });

    test('enum lạ → unknown; thiếu notes → rỗng', () {
      final r = parseAnalysis(careOnly(comparison: {'trend': 'tốt hơn nhiều'}));
      expect(r.comparison?.trend, ComparisonTrend.unknown);
      expect(r.comparison?.notes, '');
    });

    test('AI bỏ comparison hoặc sai kiểu → null, không làm hỏng kết quả', () {
      expect(parseAnalysis(careOnly()).comparison, isNull);
      expect(parseAnalysis(careOnly(comparison: 'same')).comparison, isNull);
    });

    test('allowComparison=false (chưa có check trước) bỏ comparison', () {
      final r = parseAnalysis(
        careOnly(comparison: {'trend': 'same', 'notes': 'x'}),
        allowComparison: false,
      );
      expect(r.comparison, isNull);
    });

    test('toJson → parse giữ comparison', () {
      final r = parseAnalysis(
        careOnly(comparison: {'trend': 'same', 'notes': 'n'}),
      );
      final back = parseAnalysis(r.toJson());
      expect(back.comparison?.trend, ComparisonTrend.same);
      expect(back.comparison?.notes, 'n');
    });
  });

  group('policy với comparison', () {
    AnalysisResult withNotes(String notes) => AnalysisResult(
      summary: 's',
      confidence: 80,
      comparison: ComparisonModule(trend: ComparisonTrend.same, notes: notes),
    );
    const identify = IdentifyResult(
      isAnalyzable: true,
      categoryId: 'plant',
      name: 'Cây',
      identifyConfidence: 90,
    );

    PolicyOutcome run(AnalysisResult r, String cat) => applyResultPolicy(
      result: r,
      identify: identify,
      categoryId: cat,
      missingRequiredSlots: 0,
      answers: const {},
    );

    test('comparison được giữ qua policy', () {
      final out = run(withNotes('Lá xanh hơn'), 'plant');
      expect(out.result.comparison?.notes, 'Lá xanh hơn');
      expect(out.result.comparison?.trend, ComparisonTrend.same);
    });

    test('notes có cụm từ cấm bị xoá + policyNote', () {
      final out = run(withNotes('Lá này ăn được'), 'plant');
      expect(out.result.comparison?.notes, '');
      expect(out.result.comparison?.trend, ComparisonTrend.same);
      expect(out.notes.any((n) => n.contains('Đã ẩn')), isTrue);
    });
  });

  group('buildTimeline / slotHistory', () {
    test('chỉ lần đã xong, cũ → mới, có nhãn + xu hướng', () {
      final c1 = doneCheck(
        'a',
        100,
        result: {
          'summary': 's',
          'confidence': 70,
          'health': {
            'status': 'healthy',
            'urgency': 'none',
            'issues': <Object?>[],
            'actions': <Object?>[],
          },
        },
      );
      final c2 = doneCheck(
        'b',
        300,
        result: {
          'summary': 's',
          'confidence': 70,
          'health': {
            'status': 'unhealthy',
            'urgency': 'soon',
            'issues': <Object?>[],
            'actions': <Object?>[],
          },
          'comparison': {'trend': 'worse', 'notes': ''},
        },
      );
      const draft = Check(
        id: 'd',
        itemId: 'i',
        state: CheckState.draft,
        contextAnswers: {},
        createdAt: 200,
        updatedAt: 200,
      );
      final t = buildTimeline([c2, draft, c1]);
      expect(t.map((e) => e.checkId), ['a', 'b']);
      expect(t[0].statusLabel, 'Khoẻ');
      expect(t[0].trend, isNull);
      expect(t[1].statusLabel, 'Có vấn đề');
      expect(t[1].trend, ComparisonTrend.worse);
    });

    test('kết quả hỏng hoặc thiếu không làm hỏng dòng thời gian', () {
      final bad = doneCheck('x', 1, result: {'confidence': 5});
      const none = Check(
        id: 'y',
        itemId: 'i',
        state: CheckState.done,
        contextAnswers: {},
        createdAt: 2,
        updatedAt: 2,
      );
      final t = buildTimeline([bad, none]);
      expect(t, hasLength(2));
      expect(t[0].isReadable, isFalse);
      expect(t[1].isReadable, isTrue);
      expect(t[1].statusLabel, isNull);
    });

    test('slotHistory: ảnh cùng ô theo thời gian, bỏ lần chưa xong', () {
      final checks = [
        doneCheck('c2', 200),
        doneCheck('c1', 100),
        const Check(
          id: 'c3',
          itemId: 'i',
          state: CheckState.draft,
          contextAnswers: {},
          createdAt: 300,
          updatedAt: 300,
        ),
      ];
      final photos = [
        photo('p2', 'c2', 'whole'),
        photo('p1', 'c1', 'whole'),
        photo('p3', 'c3', 'whole'),
        photo('p4', 'c1', 'leaf'),
        photo('p5', 'c2', null),
      ];
      final h = slotHistory('whole', checks: checks, photos: photos);
      expect(h.map((e) => e.photo.id), ['p1', 'p2']);
      expect(h.map((e) => e.checkCreatedAt), [100, 200]);
      expect(slotHistory('nope', checks: checks, photos: photos), isEmpty);
    });
  });

  group('StatusFilter', () {
    bool m(StatusFilter f, String? label, {bool draft = false}) =>
        f.matches(statusLabel: label, isDraft: draft);

    test('mỗi nhãn rơi vào đúng một nhóm', () {
      expect(m(StatusFilter.urgent, 'Khẩn cấp'), isTrue);
      expect(m(StatusFilter.problem, 'Hạng C · Có vẻ giả'), isTrue);
      expect(m(StatusFilter.urgent, 'Hạng C · Có vẻ giả'), isFalse);
      expect(m(StatusFilter.problem, 'Có vấn đề'), isTrue);
      expect(m(StatusFilter.problem, 'Cần chú ý'), isTrue);
      expect(m(StatusFilter.problem, 'Hạng B · Nghi vấn'), isTrue);
      expect(m(StatusFilter.healthy, 'Khoẻ'), isTrue);
      expect(m(StatusFilter.healthy, 'Hạng A · Có vẻ thật'), isTrue);
      expect(m(StatusFilter.insufficient, null), isTrue);
      expect(m(StatusFilter.insufficient, '  '), isTrue);
      expect(m(StatusFilter.healthy, 'Khẩn cấp'), isFalse);
      expect(m(StatusFilter.problem, 'Khoẻ'), isFalse);
    });

    test('nháp tách riêng: nháp không thuộc nhóm khác và ngược lại', () {
      expect(m(StatusFilter.draft, null, draft: true), isTrue);
      expect(m(StatusFilter.draft, 'Khoẻ'), isFalse);
      expect(m(StatusFilter.insufficient, null, draft: true), isFalse);
      expect(m(StatusFilter.healthy, 'Khoẻ', draft: true), isFalse);
    });
  });

  group('ChatMessage', () {
    test('fromRow đọc photo_ids JSON; vai trò lạ → DataFormatException', () {
      final m = ChatMessage.fromRow({
        'id': 'm',
        'item_id': 'i',
        'role': 'user',
        'text': 'hi',
        'photo_ids': '["a","b"]',
        'created_at': 1,
      });
      expect(m.photoIds, ['a', 'b']);
      expect(m.isHidden, isFalse);
      expect(
        () => ChatMessage.fromRow({
          'id': 'm',
          'item_id': 'i',
          'role': 'robot',
          'text': 'x',
          'photo_ids': '[]',
          'created_at': 1,
        }),
        throwsA(isA<DataFormatException>()),
      );
    });

    test('isHidden chỉ với tin của model có đúng thông báo', () {
      const m = ChatMessage(
        id: 'm',
        itemId: 'i',
        role: ChatRole.model,
        text: hiddenChatNotice,
        createdAt: 1,
      );
      expect(m.isHidden, isTrue);
    });
  });
}
