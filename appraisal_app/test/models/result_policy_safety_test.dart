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
  String summary = 'Tóm tắt',
  HealthModule? health,
  AuthenticityModule? authenticity,
  CareModule? care,
  List<String> recommendations = const [],
}) => AnalysisResult(
  summary: summary,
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

/// Đổi một số ký tự có dấu sang dạng NFD (chữ gốc + dấu kết hợp).
String nfd(String s) {
  const map = {
    'ă': 'ă',
    'à': 'à',
    'ó': 'ó',
    'ô': 'ô',
    'ố': 'ố',
    'ư': 'ư',
    'ợ': 'ợ',
    'ể': 'ể',
    'ề': 'ề',
    'ê': 'ê',
    'ờ': 'ờ',
    'ỏ': 'ỏ',
  };
  return [for (final r in s.split('')) map[r] ?? r].join();
}

bool banned(String t, String c) => containsBannedPhrase(t, categoryId: c);

void main() {
  group('tương tác giữa các luật', () {
    test(
      'thiếu 2 ảnh + not_visible đa số + fail + likely_authentic cùng lúc',
      () {
        final o = run(
          result(
            confidence: 95,
            authenticity: const AuthenticityModule(
              verdict: AuthVerdict.likelyAuthentic,
              checkpoints: [
                Checkpoint(name: 'a', result: CheckpointResult.fail),
                Checkpoint(name: 'b', result: CheckpointResult.notVisible),
                Checkpoint(name: 'c', result: CheckpointResult.notVisible),
              ],
            ),
          ),
          category: 'clothing',
          missing: 2,
        );
        expect(o.result.authenticity!.verdict, AuthVerdict.inconclusive);
        expect(o.result.confidence, 40);
        expect(
          o.notes.toSet().length,
          o.notes.length,
          reason: 'note trùng lặp',
        );
      },
    );

    test(
      'thiếu 1 ảnh + fail + likely_authentic: suspicious, confidence 60',
      () {
        final o = run(
          result(
            confidence: 95,
            authenticity: const AuthenticityModule(
              verdict: AuthVerdict.likelyAuthentic,
              checkpoints: [
                Checkpoint(name: 'a', result: CheckpointResult.fail),
                Checkpoint(name: 'b', result: CheckpointResult.pass),
              ],
            ),
          ),
          category: 'clothing',
          missing: 1,
        );
        expect(o.result.authenticity!.verdict, AuthVerdict.suspicious);
        expect(o.result.confidence, 60);
      },
    );

    test('missing âm hoặc rất lớn không làm hỏng', () {
      expect(run(result(), missing: -1).result.confidence, 90);
      expect(run(result(), missing: 99).result.confidence, 40);
    });

    test('critical + urgency none (động vật) → urgent, có note', () {
      final o = run(
        result(
          health: health(status: HealthStatus.critical, urgency: Urgency.none),
        ),
        category: 'animal',
      );
      expect(o.result.health!.urgency, Urgency.urgent);
      expect(o.notes.where((n) => n.contains('Khẩn cấp')), isNotEmpty);
    });

    test('issue high + unknown/unhealthy giữ nguyên, không note thừa', () {
      for (final s in [HealthStatus.unknown, HealthStatus.unhealthy]) {
        final o = run(
          result(
            health: health(
              status: s,
              issues: const [
                HealthIssue(
                  name: 'x',
                  evidence: '',
                  likelyCauses: [],
                  severity: Severity.high,
                ),
              ],
            ),
          ),
        );
        expect(o.result.health!.status, s);
        expect(o.notes, isEmpty);
      }
    });

    test('possiblyDangerous giữ nguyên tips/warnings sẵn có của care', () {
      final o = run(
        result(
          care: const CareModule(tips: ['Tưới đều'], warnings: ['Đeo găng']),
        ),
        id: identify(dangerous: true),
      );
      expect(o.result.care!.tips, ['Tưới đều']);
      expect(o.result.care!.warnings, ['Đeo găng', dangerWarning]);
    });

    test('possiblyDangerous + care null + lọc tips: không crash', () {
      final o = run(result(), id: identify(dangerous: true), category: 'other');
      expect(o.result.care!.warnings, [dangerWarning]);
      expect(o.result.care!.tips, isEmpty);
    });

    test('mọi action bị lọc → actions rỗng, health vẫn còn', () {
      final o = run(
        result(
          health: health(
            status: HealthStatus.unhealthy,
            urgency: Urgency.soon,
            actions: const [
              HealthAction(
                text: 'Cho liều 5 mg/kg',
                priority: ActionPriority.now,
              ),
              HealthAction(
                text: 'Uống 2 viên/ngày',
                priority: ActionPriority.soon,
              ),
            ],
          ),
        ),
        category: 'animal',
      );
      expect(o.result.health, isNotNull);
      expect(o.result.health!.actions, isEmpty);
      expect(o.result.health!.status, HealthStatus.unhealthy);
      expect(o.notes.where((n) => n.contains('Đã ẩn')), hasLength(2));
    });

    test('lọc không làm mất trường khác của kết quả', () {
      final base = AnalysisResult(
        summary: 's',
        confidence: 77,
        missingInfo: const ['m'],
        recommendations: const ['ăn được'],
        condition: const ConditionModule(
          grade: ConditionGrade.b,
          description: 'd',
          defects: [ConditionDefect(text: 'x', photoIndex: 1)],
        ),
        photoIds: const ['p1', 'p2'],
      );
      final o = run(base);
      expect(o.result.recommendations, isEmpty);
      expect(o.result.missingInfo, ['m']);
      expect(o.result.condition!.grade, ConditionGrade.b);
      expect(o.result.photoIds, ['p1', 'p2']);
      expect(o.result.confidence, 77);
    });

    test(
      'nhận dạng chưa chắc + thiếu ảnh: summary có tiền tố đúng một lần',
      () {
        final o = run(
          result(summary: 'Cây ổn'),
          id: identify(confidence: 10),
          missing: 2,
        );
        expect(
          'Nhận dạng chưa chắc chắn.'.allMatches(o.result.summary),
          hasLength(1),
        );
        expect(o.result.confidence, 40);
      },
    );

    test('ghi đè trên đầu vào không làm đổi đối tượng gốc (bất biến)', () {
      final original = result(
        confidence: 95,
        health: health(status: HealthStatus.critical),
      );
      run(original, category: 'animal', missing: 2);
      expect(original.confidence, 95);
      expect(original.health!.urgency, Urgency.none);
    });

    test('notes trả về không sửa được', () {
      final o = run(result(confidence: 99), missing: 2);
      expect(() => o.notes.add('x'), throwsUnsupportedError);
    });
  });

  group('luật khẩn cấp động vật theo câu trả lời', () {
    HealthModule h([Urgency u = Urgency.none]) => health(urgency: u);

    Urgency urgencyFor(Map<String, Object?> answers, {String c = 'animal'}) =>
        run(
          result(health: h()),
          category: c,
          answers: answers,
        ).result.health!.urgency;

    test('khó thở/chảy máu lẫn trong multi với triệu chứng khác', () {
      for (final symptoms in [
        ['Nôn', 'Tiêu chảy', 'Ho', 'Khó thở'],
        ['Chảy máu', 'Nôn'],
        ['Khó thở', 'Chảy máu'],
        ['khó thở'],
        ['KHÓ THỞ'],
        ['Khó  thở'],
        ['Khong ro', 'chay mau'],
      ]) {
        expect(
          urgencyFor({'symptoms': symptoms}),
          Urgency.urgent,
          reason: '$symptoms',
        );
      }
    });

    test('khó thở dạng NFD vẫn nhận ra', () {
      expect(
        urgencyFor({
          'symptoms': [nfd('Khó thở'), nfd('Chảy máu')],
        }),
        Urgency.urgent,
      );
    });

    test('khó thở + bỏ ăn dưới 1 ngày vẫn urgent', () {
      expect(
        urgencyFor({
          'symptoms': ['Khó thở'],
          'eating': 'Bỏ ăn',
          'symptom_duration': 'Dưới 1 ngày',
        }),
        Urgency.urgent,
      );
    });

    test('triệu chứng không nguy hiểm không nâng mức', () {
      expect(
        urgencyFor({
          'symptoms': ['Nôn', 'Tiêu chảy', 'Ho'],
        }),
        Urgency.none,
      );
    });

    test('"Bỏ ăn" với từng lựa chọn thời gian', () {
      const expected = {
        'Dưới 1 ngày': Urgency.none,
        '1–2 ngày': Urgency.soon,
        '3–7 ngày': Urgency.soon,
        'Hơn 1 tuần': Urgency.soon,
      };
      for (final e in expected.entries) {
        expect(
          urgencyFor({'eating': 'Bỏ ăn', 'symptom_duration': e.key}),
          e.value,
          reason: e.key,
        );
      }
    });

    test('"Bỏ ăn" nhận ra chữ hoa, không dấu và NFD', () {
      for (final eating in ['BỎ ĂN', 'bo an', nfd('Bỏ ăn')]) {
        expect(
          urgencyFor({'eating': eating, 'symptom_duration': 'Hơn 1 tuần'}),
          Urgency.soon,
          reason: eating,
        );
      }
    });

    test('Bỏ ăn + monitor lên soon; soon/urgent giữ nguyên', () {
      Urgency from(Urgency u) => run(
        result(health: health(urgency: u)),
        category: 'animal',
        answers: {'eating': 'Bỏ ăn', 'symptom_duration': '3–7 ngày'},
      ).result.health!.urgency;
      expect(from(Urgency.monitor), Urgency.soon);
      expect(from(Urgency.soon), Urgency.soon);
      expect(from(Urgency.urgent), Urgency.urgent);
    });

    test('Giảm ăn / Bình thường không kích hoạt dù kéo dài', () {
      for (final e in ['Giảm ăn', 'Bình thường']) {
        expect(
          urgencyFor({'eating': e, 'symptom_duration': 'Hơn 1 tuần'}),
          Urgency.none,
        );
      }
    });

    test('câu trả lời sai kiểu (số, map, null, list lẫn) không crash', () {
      final answers = <String, Object?>{
        'eating': 5,
        'symptom_duration': {'a': 1},
        'symptoms': [
          1,
          null,
          {'x': 'khó thở'},
          2.5,
        ],
        'weight': 3.2,
        'flag': true,
        'nested': {'k': 'chảy máu'},
        'nothing': null,
      };
      expect(urgencyFor(answers), Urgency.none);
      expect(
        () => run(result(), category: 'animal', answers: answers),
        returnsNormally,
      );
    });

    test('eating là List thay vì String: không crash, không kích hoạt', () {
      expect(
        urgencyFor({
          'eating': ['Bỏ ăn'],
          'symptom_duration': ['Hơn 1 tuần'],
        }),
        Urgency.none,
      );
    });

    test('health null + khó thở: không crash, health vẫn null', () {
      final o = run(
        result(),
        category: 'animal',
        answers: {
          'symptoms': ['Khó thở'],
        },
      );
      expect(o.result.health, isNull);
    });

    test('danh mục khác animal bỏ qua mọi luật câu trả lời', () {
      for (final c in ['plant', 'clothing', 'other']) {
        expect(
          urgencyFor({
            'symptoms': ['Khó thở'],
            'eating': 'Bỏ ăn',
            'symptom_duration': 'Hơn 1 tuần',
          }, c: c),
          Urgency.none,
          reason: c,
        );
      }
    });
  });

  group('lọc cụm từ cấm: biến thể', () {
    test('hoa/thường/dấu câu dính liền', () {
      for (final t in [
        'ĂN ĐƯỢC',
        'Ăn Được',
        'ăn được.',
        'ăn được,',
        '"ăn được"',
        '(ăn được)',
        'Lá này ăn được!',
        'ăn được?',
        'ăn được;',
        'ăn được:',
        '- ăn được',
      ]) {
        expect(banned(t, 'plant'), isTrue, reason: t);
      }
    });

    test('không dấu + dấu câu', () {
      for (final t in [
        'an duoc.',
        'AN DUOC',
        'la nay co the an.',
        'lam thuoc!',
      ]) {
        expect(banned(t, 'plant'), isTrue, reason: t);
      }
    });

    test('dạng NFD của cụm từ cấm vẫn bị lọc (cây)', () {
      for (final p in ['ăn được', 'có thể ăn', 'uống được', 'làm thuốc']) {
        expect(banned('Lá này ${nfd(p)}.', 'plant'), isTrue, reason: 'NFD $p');
      }
    });

    test('dạng NFD của cụm từ cấm vẫn bị lọc (động vật)', () {
      for (final p in ['liều', 'liều lượng']) {
        expect(banned('Cho ${nfd(p)} 5', 'animal'), isTrue, reason: 'NFD $p');
      }
    });

    test('nhiều khoảng trắng giữa các từ của cụm', () {
      expect(banned('Lá này ăn  được', 'plant'), isTrue);
      expect(banned('Lá này có   thể ăn', 'plant'), isTrue);
      expect(banned('Lá này ăn\nđược', 'plant'), isTrue);
      expect(banned('Lá này ăn\tđược', 'plant'), isTrue);
    });

    test('dòng lẫn chữ có dấu và cụm không dấu', () {
      expect(banned('Lá này an duoc', 'plant'), isTrue);
    });

    test('liều lượng dính số: "5mg/kg", "10ml/kg", "2viên/ngày"', () {
      for (final t in ['Cho 5mg/kg mỗi ngày', '10ml/kg', 'Uống 2viên/ngày']) {
        expect(banned(t, 'animal'), isTrue, reason: t);
      }
    });

    test('mg/kg kèm phần sau: "mg/kg/ngày", "5 mg/kg."', () {
      expect(banned('5 mg/kg/ngày', 'animal'), isTrue);
      expect(banned('5 MG/KG.', 'animal'), isTrue);
    });

    test('chuỗi rất dài: tìm thấy cụm ở cuối, không thấy khi không có', () {
      final filler = 'Tưới nước đều đặn mỗi ngày. ' * 4000;
      final sw = Stopwatch()..start();
      expect(banned('${filler}Lá này ăn được', 'plant'), isTrue);
      expect(banned(filler, 'plant'), isFalse);
      expect(banned('${filler}liều 5', 'animal'), isTrue);
      expect(sw.elapsed, lessThan(const Duration(seconds: 3)));
    });

    test('chuỗi rỗng và chỉ khoảng trắng', () {
      for (final c in ['plant', 'animal', 'other', 'clothing']) {
        expect(banned('', c), isFalse);
        expect(banned('   \n', c), isFalse);
      }
    });

    test('danh mục lạ không lọc', () {
      expect(banned('ăn được liều', 'whatever'), isFalse);
    });
  });

  group('lọc cụm từ cấm: không lọc nhầm', () {
    const safe = [
      'Chất liệu cotton',
      'Tài liệu hướng dẫn',
      'Dịch liệu pháp nhẹ',
      'Nguyên liệu tự nhiên',
      'Chất liệu: len',
      'Cây liễu rũ',
      'Ăn uống bình thường',
      'Cho ăn đều đặn, uống nước đủ',
      'Hãy đo lượng nước',
    ];

    test('động vật không lọc nhầm', () {
      for (final t in safe) {
        expect(banned(t, 'animal'), isFalse, reason: t);
      }
    });

    test('cây không lọc nhầm các từ liên quan "liều"', () {
      for (final t in safe) {
        expect(banned(t, 'plant'), isFalse, reason: t);
      }
    });

    test('quần áo không lọc gì', () {
      for (final t in safe) {
        expect(banned(t, 'clothing'), isFalse, reason: t);
      }
    });

    test('"được" hay "ăn" đứng riêng không bị lọc', () {
      expect(banned('Ăn nhẹ buổi sáng', 'plant'), isFalse);
      expect(banned('Có thể được xử lý', 'plant'), isFalse);
      expect(banned('Rau muống ăn ngon nhưng đừng nhổ', 'plant'), isFalse);
    });
  });

  group('phạm vi dòng được lọc', () {
    test('lọc recommendations, care.tips, health.actions; giữ dòng sạch', () {
      final o = run(
        result(
          recommendations: ['Lá ăn được.', 'Tưới đều'],
          care: const CareModule(tips: ['dùng làm thuốc', 'Che nắng']),
          health: health(
            actions: const [
              HealthAction(text: 'ăn được', priority: ActionPriority.now),
              HealthAction(text: 'Cắt lá úa', priority: ActionPriority.routine),
            ],
          ),
        ),
      );
      expect(o.result.recommendations, ['Tưới đều']);
      expect(o.result.care!.tips, ['Che nắng']);
      expect(o.result.health!.actions.map((a) => a.text), ['Cắt lá úa']);
      expect(o.notes.where((n) => n.contains('Đã ẩn')), hasLength(3));
    });

    test('chạy policy hai lần không thêm note lọc', () {
      final first = run(result(recommendations: ['ăn được', 'ok']));
      final second = run(first.result);
      expect(second.notes.where((n) => n.contains('Đã ẩn')), isEmpty);
      expect(second.result.recommendations, ['ok']);
    });
  });
}
