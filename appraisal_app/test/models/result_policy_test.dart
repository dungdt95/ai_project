import 'package:appraisal_app/models/analysis_modules.dart';
import 'package:appraisal_app/models/analysis_result.dart';
import 'package:appraisal_app/models/identify_result.dart';
import 'package:appraisal_app/models/result_policy.dart';
import 'package:flutter_test/flutter_test.dart';

IdentifyResult identify({bool dangerous = false, int confidence = 90}) =>
    IdentifyResult(
      isAnalyzable: true,
      categoryId: 'x',
      name: 'n',
      identifyConfidence: confidence,
      possiblyDangerous: dangerous,
    );

AnalysisResult result({
  int confidence = 90,
  HealthModule? health,
  AuthenticityModule? authenticity,
  CareModule? care,
  List<String> recommendations = const [],
}) => AnalysisResult(
  summary: 'Tóm tắt',
  confidence: confidence,
  health: health,
  authenticity: authenticity,
  care: care,
  recommendations: recommendations,
);

PolicyOutcome run(
  AnalysisResult r, {
  IdentifyResult? id,
  String category = 'plant',
  int missing = 0,
  Map<String, Object?> answers = const {},
}) => applyResultPolicy(
  result: r,
  identify: id ?? identify(),
  categoryId: category,
  missingRequiredSlots: missing,
  answers: answers,
);

Checkpoint cp(CheckpointResult r) => Checkpoint(name: 'c', result: r);

AuthenticityModule auth(AuthVerdict v, List<Checkpoint> cps) =>
    AuthenticityModule(verdict: v, checkpoints: cps);

HealthModule health({
  HealthStatus status = HealthStatus.healthy,
  Urgency urgency = Urgency.none,
  List<HealthIssue> issues = const [],
  List<HealthAction> actions = const [],
}) => HealthModule(
  status: status,
  urgency: urgency,
  issues: issues,
  actions: actions,
);

void main() {
  group('luật 1: thiếu ảnh', () {
    test('đủ ảnh: không đổi, không có note', () {
      final o = run(result());
      expect(o.result.confidence, 90);
      expect(o.notes, isEmpty);
    });

    test('thiếu 1 ô → confidence ≤ 60', () {
      final o = run(result(), missing: 1);
      expect(o.result.confidence, 60);
      expect(o.notes, hasLength(1));
    });

    test('thiếu 1 ô nhưng confidence đã thấp: giữ nguyên, không note', () {
      final o = run(result(confidence: 30), missing: 1);
      expect(o.result.confidence, 30);
      expect(o.notes, isEmpty);
    });

    test('thiếu ≥2 ô → confidence ≤ 40 và authenticity = inconclusive', () {
      final o = run(
        result(
          authenticity: auth(AuthVerdict.likelyAuthentic, [
            cp(CheckpointResult.pass),
          ]),
        ),
        missing: 2,
      );
      expect(o.result.confidence, 40);
      expect(o.result.authenticity!.verdict, AuthVerdict.inconclusive);
      expect(o.notes.length, greaterThanOrEqualTo(2));
    });
  });

  group('luật 2: xác thực', () {
    test('có fail mà likely_authentic → suspicious', () {
      final o = run(
        result(
          authenticity: auth(AuthVerdict.likelyAuthentic, [
            cp(CheckpointResult.pass),
            cp(CheckpointResult.fail),
          ]),
        ),
      );
      expect(o.result.authenticity!.verdict, AuthVerdict.suspicious);
      expect(o.notes, isNotEmpty);
    });

    test('not_visible > 50% → inconclusive, confidence ≤ 40', () {
      final o = run(
        result(
          authenticity: auth(AuthVerdict.likelyFake, [
            cp(CheckpointResult.notVisible),
            cp(CheckpointResult.notVisible),
            cp(CheckpointResult.pass),
          ]),
        ),
      );
      expect(o.result.authenticity!.verdict, AuthVerdict.inconclusive);
      expect(o.result.confidence, 40);
    });

    test('đúng 50% not_visible: chưa bị ép inconclusive', () {
      final o = run(
        result(
          authenticity: auth(AuthVerdict.likelyAuthentic, [
            cp(CheckpointResult.notVisible),
            cp(CheckpointResult.pass),
          ]),
        ),
      );
      expect(o.result.authenticity!.verdict, AuthVerdict.likelyAuthentic);
    });

    test('checkpoints rỗng → inconclusive, confidence ≤ 40', () {
      final o = run(
        result(authenticity: auth(AuthVerdict.likelyAuthentic, const [])),
      );
      expect(o.result.authenticity!.verdict, AuthVerdict.inconclusive);
      expect(o.result.confidence, 40);
    });
  });

  group('luật 3: sức khoẻ', () {
    const high = HealthIssue(name: 'x', severity: Severity.high);

    test('issue high + healthy → unhealthy', () {
      final o = run(result(health: health(issues: [high])));
      expect(o.result.health!.status, HealthStatus.unhealthy);
    });

    test('issue high + minor_issues → unhealthy', () {
      final o = run(
        result(
          health: health(status: HealthStatus.minorIssues, issues: [high]),
        ),
      );
      expect(o.result.health!.status, HealthStatus.unhealthy);
    });

    test('critical → urgent', () {
      final o = run(
        result(
          health: health(
            status: HealthStatus.critical,
            urgency: Urgency.monitor,
          ),
        ),
      );
      expect(o.result.health!.urgency, Urgency.urgent);
    });

    for (final s in ['Khó thở', 'Chảy máu']) {
      test('động vật + triệu chứng "$s" → urgent', () {
        final o = run(
          result(health: health(urgency: Urgency.none)),
          category: 'animal',
          answers: {
            'symptoms': ['Ho', s],
          },
        );
        expect(o.result.health!.urgency, Urgency.urgent);
      });
    }

    test('cây + "khó thở" trong ngữ cảnh không kích hoạt luật động vật', () {
      final o = run(
        result(health: health(urgency: Urgency.none)),
        answers: {'note': 'khó thở'},
      );
      expect(o.result.health!.urgency, Urgency.none);
    });

    test('bỏ ăn + kéo dài 1–2 ngày → ít nhất soon', () {
      final o = run(
        result(health: health(urgency: Urgency.none)),
        category: 'animal',
        answers: {'eating': 'Bỏ ăn', 'symptom_duration': '1–2 ngày'},
      );
      expect(o.result.health!.urgency, Urgency.soon);
    });

    test('bỏ ăn nhưng dưới 1 ngày hoặc chưa trả lời thời gian → không đổi', () {
      for (final a in [
        {'eating': 'Bỏ ăn', 'symptom_duration': 'Dưới 1 ngày'},
        {'eating': 'Bỏ ăn'},
        {'eating': 'Giảm ăn', 'symptom_duration': 'Hơn 1 tuần'},
      ]) {
        final o = run(
          result(health: health(urgency: Urgency.none)),
          category: 'animal',
          answers: a,
        );
        expect(o.result.health!.urgency, Urgency.none, reason: '$a');
      }
    });

    test('urgent sẵn có không bị hạ xuống soon', () {
      final o = run(
        result(health: health(urgency: Urgency.urgent)),
        category: 'animal',
        answers: {'eating': 'Bỏ ăn', 'symptom_duration': 'Hơn 1 tuần'},
      );
      expect(o.result.health!.urgency, Urgency.urgent);
    });
  });

  group('luật 4: an toàn', () {
    test('possiblyDangerous thêm cảnh báo một lần, kể cả khi chưa có care', () {
      final o = run(result(), id: identify(dangerous: true));
      expect(o.result.care!.warnings, [dangerWarning]);
      final again = run(o.result, id: identify(dangerous: true));
      expect(again.result.care!.warnings, [dangerWarning]);
      expect(again.notes, isEmpty);
    });

    test(
      'lọc cụm từ cấm có dấu và không dấu trong tips/actions/recommendations',
      () {
        final o = run(
          result(
            recommendations: ['Dùng làm thuốc chữa ho', 'Tưới đều'],
            care: const CareModule(
              tips: [
                'Lá ăn được khi nấu chín',
                'AN DUOC sau khi rua',
                'Cho liều 5 mg/kg',
                'Đặt nơi sáng',
              ],
            ),
            health: health(
              actions: const [
                HealthAction(
                  text: 'Có thể ăn thử',
                  priority: ActionPriority.now,
                ),
                HealthAction(text: 'Đến thú y', priority: ActionPriority.now),
              ],
            ),
          ),
          category: 'other',
        );
        expect(o.result.recommendations, ['Tưới đều']);
        expect(o.result.care!.tips, ['Đặt nơi sáng']);
        expect(o.result.health!.actions.single.text, 'Đến thú y');
        expect(o.notes.where((n) => n.contains('Đã ẩn')), hasLength(5));
      },
    );

    bool banned(String t, String c) => containsBannedPhrase(t, categoryId: c);

    test('không chặn nhầm "chất liệu", "nguyên liệu", "tài liệu"', () {
      for (final c in ['plant', 'animal', 'clothing', 'other']) {
        expect(banned('Chất liệu cotton 100%, giặt nước lạnh', c), isFalse);
        expect(banned('Nguyên liệu tự nhiên', c), isFalse);
        expect(banned('Xem tài liệu hướng dẫn', c), isFalse);
      }
    });

    test('cây: nhóm ăn/uống/làm thuốc bị lọc, nhóm liều thì không', () {
      expect(banned('Lá này ăn được', 'plant'), isTrue);
      expect(banned('Dùng làm thuốc', 'plant'), isTrue);
      expect(banned('la nay an duoc', 'plant'), isTrue);
      expect(banned('Rào chắn được dựng', 'plant'), isFalse);
      expect(banned('Cho uống 5 mg/kg', 'plant'), isFalse);
    });

    test('động vật: nhóm liều bị lọc, "có thể ăn" thì không', () {
      expect(banned('Cho uống 5 mg/kg', 'animal'), isTrue);
      expect(banned('Chia liều lượng cho ăn', 'animal'), isTrue);
      expect(banned('Uống 2 viên/ngày', 'animal'), isTrue);
      expect(
        banned('Chó có thể ăn phải dị vật, hãy dọn sạch', 'animal'),
        isFalse,
      );
      expect(banned('cho lieu 5 mg', 'animal'), isTrue);
      expect(banned('khong ro lieu luong', 'animal'), isTrue);
    });

    test('quần áo không lọc nhóm nào; other lọc cả hai', () {
      expect(banned('ăn được, liều 5 mg/kg', 'clothing'), isFalse);
      expect(banned('Có thể ăn', 'other'), isTrue);
      expect(banned('Liều cao', 'other'), isTrue);
    });
  });

  group('luật 5: nhận dạng chưa chắc chắn', () {
    test('identifyConfidence < 40 → summary kèm cảnh báo, một lần', () {
      final o = run(result(), id: identify(confidence: 39));
      expect(o.result.summary, startsWith('Nhận dạng chưa chắc chắn.'));
      final again = run(o.result, id: identify(confidence: 39));
      expect(
        'Nhận dạng chưa chắc chắn.'.allMatches(again.result.summary),
        hasLength(1),
      );
    });

    test('identifyConfidence = 40 → không đổi', () {
      expect(run(result(), id: identify(confidence: 40)).notes, isEmpty);
    });
  });

  test('kết hợp: thiếu ảnh + nguy hiểm + critical đều được áp dụng', () {
    final o = run(
      result(health: health(status: HealthStatus.critical)),
      id: identify(dangerous: true, confidence: 10),
      missing: 2,
    );
    expect(o.result.confidence, 40);
    expect(o.result.health!.urgency, Urgency.urgent);
    expect(o.result.care!.warnings, isNotEmpty);
    expect(o.result.summary, startsWith('Nhận dạng chưa chắc chắn.'));
    expect(o.notes.length, greaterThanOrEqualTo(4));
  });

  group('statusLabel', () {
    test('cây/động vật', () {
      String? label(HealthModule h) => result(health: h).statusLabel;
      expect(label(health()), 'Khoẻ');
      expect(label(health(status: HealthStatus.minorIssues)), 'Cần chú ý');
      expect(label(health(status: HealthStatus.unhealthy)), 'Có vấn đề');
      expect(label(health(urgency: Urgency.urgent)), 'Khẩn cấp');
      expect(
        label(health(status: HealthStatus.unknown, urgency: Urgency.none)),
        isNull,
      );
    });

    test('quần áo: hạng + nhãn thật/giả', () {
      final r = AnalysisResult(
        summary: 's',
        confidence: 50,
        condition: const ConditionModule(grade: ConditionGrade.b),
        authenticity: auth(AuthVerdict.suspicious, const []),
      );
      expect(r.statusLabel, 'Hạng B · Nghi vấn');
    });
  });
}
