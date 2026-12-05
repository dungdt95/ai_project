import 'package:appraisal_app/models/analysis_modules.dart';
import 'package:appraisal_app/models/analysis_result.dart';
import 'package:appraisal_app/models/status_filter.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mức nghiêm trọng độc lập với chuỗi nhãn: tính từ enum của module.
/// Quy tắc (reviewer chốt sau M3): 0 = không có nhãn; 1 = Ổn (khoẻ, có vẻ thật, hạng A/B/C);
/// 2 = Cần chú ý (có vấn đề/chú ý, nghi vấn, có vẻ giả, hạng D/E); 3 = Khẩn cấp (CHỈ sức khoẻ
/// urgent/critical).
int _healthTier(HealthModule h) {
  if (h.urgency == Urgency.urgent || h.status == HealthStatus.critical) {
    return 3;
  }
  if (h.status == HealthStatus.unhealthy ||
      h.urgency == Urgency.soon ||
      h.status == HealthStatus.minorIssues ||
      h.urgency == Urgency.monitor) {
    return 2;
  }
  return h.status == HealthStatus.healthy ? 1 : 0;
}

int _gradeTier(ConditionGrade g) => switch (g) {
  ConditionGrade.a || ConditionGrade.b || ConditionGrade.c => 1,
  ConditionGrade.d || ConditionGrade.e => 2,
};

int _verdictTier(AuthVerdict v) => switch (v) {
  AuthVerdict.likelyAuthentic => 1,
  AuthVerdict.suspicious => 2,
  AuthVerdict.likelyFake => 2,
  AuthVerdict.inconclusive => 0,
};

StatusFilter _chipOf(int tier) => switch (tier) {
  3 => StatusFilter.urgent,
  2 => StatusFilter.problem,
  1 => StatusFilter.healthy,
  _ => StatusFilter.insufficient,
};

/// Duyệt TOÀN BỘ tổ hợp module mà `AnalysisResult.statusLabel` có thể sinh ra rồi kiểm
/// tra chuỗi nhãn → chip (`StatusFilter`) khớp mức nghiêm trọng của dữ liệu gốc.
void main() {
  final healthOptions = <HealthModule?>[
    null,
    for (final s in HealthStatus.values)
      for (final u in Urgency.values) HealthModule(status: s, urgency: u),
  ];
  final conditionOptions = <ConditionModule?>[
    null,
    const ConditionModule(), // hạng không hợp lệ (grade = null)
    for (final g in ConditionGrade.values) ConditionModule(grade: g),
  ];
  final authOptions = <AuthenticityModule?>[
    null,
    for (final v in AuthVerdict.values) AuthenticityModule(verdict: v),
  ];

  /// Mọi tổ hợp (nhãn, mức nghiêm trọng kỳ vọng).
  Iterable<({String? label, int tier, String desc})> all() sync* {
    for (final h in healthOptions) {
      for (final c in conditionOptions) {
        for (final a in authOptions) {
          final r = AnalysisResult(
            summary: 's',
            confidence: 80,
            health: h,
            condition: c,
            authenticity: a,
          );
          final tiers = [
            if (h != null) _healthTier(h),
            if (c?.grade != null) _gradeTier(c!.grade!),
            if (a != null) _verdictTier(a.verdict),
          ];
          final tier = tiers.isEmpty
              ? 0
              : tiers.reduce((x, y) => x > y ? x : y);
          yield (
            label: r.statusLabel,
            tier: tier,
            desc:
                'health=${h?.status.name}/${h?.urgency.name} '
                'grade=${c?.grade?.name} auth=${a?.verdict.name}',
          );
        }
      }
    }
  }

  test('mọi nhãn sinh ra rơi vào ĐÚNG MỘT chip, đúng mức nghiêm trọng (mức cao nhất thắng)', () {
    var n = 0;
    final seen = <String>{};
    for (final e in all()) {
      n++;
      final chips = [
        for (final f in StatusFilter.values)
          if (f.matches(statusLabel: e.label, isDraft: false)) f,
      ];
      expect(chips, [_chipOf(e.tier)], reason: '${e.label} ← ${e.desc}');
      if (e.label != null) seen.add(e.label!);
    }
    expect(n, greaterThan(500), reason: 'phải duyệt đủ tổ hợp');
    expect(seen, isNotEmpty);
  });

  test('nhãn null (không đủ dữ liệu) chỉ thuộc "Không đủ dữ liệu"; không nhãn có chuỗi rỗng', () {
    for (final e in all()) {
      if (e.label == null) {
        expect(e.tier, 0, reason: e.desc);
      } else {
        expect(e.label!.trim(), isNotEmpty, reason: e.desc);
        expect(
          StatusFilter.insufficient.matches(
            statusLabel: e.label,
            isDraft: false,
          ),
          isFalse,
          reason: 'nhãn "${e.label}" không được lọt vào "Không đủ dữ liệu"',
        );
      }
    }
  });

  test('liệt kê các nhãn có thể sinh ra: tập hợp đóng, mỗi mảnh đều nhận diện được', () {
    const known = {
      'Khẩn cấp': StatusFilter.urgent,
      'Có vấn đề': StatusFilter.problem,
      'Cần chú ý': StatusFilter.problem,
      'Khoẻ': StatusFilter.healthy,
      'Hạng A': StatusFilter.healthy,
      'Hạng B': StatusFilter.healthy,
      'Hạng C': StatusFilter.healthy,
      'Hạng D': StatusFilter.problem,
      'Hạng E': StatusFilter.problem,
      'Có vẻ thật': StatusFilter.healthy,
      'Nghi vấn': StatusFilter.problem,
      'Có vẻ giả': StatusFilter.problem,
    };
    final parts = <String>{};
    for (final e in all()) {
      if (e.label != null) parts.addAll(e.label!.split(' · '));
    }
    expect(
      parts,
      known.keys.toSet(),
      reason: 'có nhãn mới → cần cập nhật ánh xạ + test',
    );
    known.forEach((label, chip) {
      for (final f in [
        StatusFilter.urgent,
        StatusFilter.problem,
        StatusFilter.healthy,
        StatusFilter.insufficient,
      ]) {
        expect(
          f.matches(statusLabel: label, isDraft: false),
          f == chip,
          reason: '"$label" → ${f.name}',
        );
      }
    });
  });

  group('quy tắc chip sau khi reviewer đổi đặc tả', () {
    test(
      '"Có vẻ giả" và "Hạng E" thuộc "Cần chú ý", KHÔNG thuộc "Khẩn cấp"',
      () {
        for (final label in ['Có vẻ giả', 'Hạng E', 'Hạng B · Có vẻ giả']) {
          expect(
            StatusFilter.problem.matches(statusLabel: label, isDraft: false),
            isTrue,
            reason: label,
          );
          expect(
            StatusFilter.urgent.matches(statusLabel: label, isDraft: false),
            isFalse,
            reason: label,
          );
        }
      },
    );

    test('hạng C thuộc "Ổn"; ưu tiên Khẩn cấp > Cần chú ý > Ổn', () {
      expect(
        StatusFilter.healthy.matches(statusLabel: 'Hạng C', isDraft: false),
        isTrue,
      );
      expect(
        StatusFilter.problem.matches(
          statusLabel: 'Hạng A · Nghi vấn',
          isDraft: false,
        ),
        isTrue,
      );
      expect(
        StatusFilter.urgent.matches(
          statusLabel: 'Khẩn cấp · Hạng E · Có vẻ giả',
          isDraft: false,
        ),
        isTrue,
      );
      expect(
        StatusFilter.problem.matches(
          statusLabel: 'Hạng E · Có vẻ thật',
          isDraft: false,
        ),
        isTrue,
      );
      expect(
        StatusFilter.healthy.matches(
          statusLabel: 'Hạng E · Có vẻ thật',
          isDraft: false,
        ),
        isFalse,
      );
    });

    test('nhãn hiển thị của chip', () {
      expect(StatusFilter.urgent.label, 'Khẩn cấp');
      expect(StatusFilter.problem.label, 'Cần chú ý');
      expect(StatusFilter.healthy.label, 'Ổn');
    });
  });

  group('nháp và chuỗi bất thường', () {
    test('nháp: chỉ chip "Nháp" khớp, bất kể nhãn', () {
      for (final label in [null, '', 'Khẩn cấp', 'Khoẻ', 'Hạng E']) {
        for (final f in StatusFilter.values) {
          expect(
            f.matches(statusLabel: label, isDraft: true),
            f == StatusFilter.draft,
            reason: '$label / ${f.name}',
          );
        }
      }
    });

    test('đã có kết quả: chip "Nháp" không bao giờ khớp', () {
      for (final label in [null, '', 'Khoẻ', 'Khẩn cấp']) {
        expect(
          StatusFilter.draft.matches(statusLabel: label, isDraft: false),
          isFalse,
        );
      }
    });

    test('viết hoa / thừa khoảng trắng vẫn nhận diện; rỗng / lạ → không đủ dữ liệu', () {
      expect(
        StatusFilter.urgent.matches(
          statusLabel: '  KHẨN CẤP  ',
          isDraft: false,
        ),
        isTrue,
      );
      expect(
        StatusFilter.healthy.matches(statusLabel: 'khoẻ', isDraft: false),
        isTrue,
      );
      for (final label in [null, '', '   ', 'abc', 'Hạng F', 'Hạng']) {
        expect(
          StatusFilter.insufficient.matches(statusLabel: label, isDraft: false),
          isTrue,
          reason: '"$label"',
        );
      }
    });

    test(
      'nhãn "Có vẻ thật" không bị lẫn với "giả": từng chip là loại trừ nhau',
      () {
        for (final label in ['Có vẻ thật', 'Có vẻ giả', 'Nghi vấn']) {
          final n = StatusFilter.values
              .where((f) => f.matches(statusLabel: label, isDraft: false))
              .length;
          expect(n, 1, reason: label);
        }
      },
    );
  });
}
