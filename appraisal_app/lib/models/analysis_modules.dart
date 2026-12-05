// Các module kết quả của bước 2 (PLAN §4.4). Enum luôn có giá trị an toàn khi AI trả lạ.

/// Chuẩn hoá giá trị enum AI: bỏ khoảng trắng, chữ thường, "-"/" " → "_".
String? _key(Object? v) => v is String
    ? v.trim().toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_')
    : null;

enum HealthStatus {
  healthy('Khoẻ mạnh'),
  minorIssues('Có vấn đề nhỏ'),
  unhealthy('Có vấn đề'),
  critical('Nghiêm trọng'),
  unknown('Chưa rõ');

  const HealthStatus(this.label);
  final String label;

  static HealthStatus parse(Object? v) => switch (_key(v)) {
    'healthy' => healthy,
    'minor_issues' => minorIssues,
    'unhealthy' => unhealthy,
    'critical' => critical,
    _ => unknown,
  };

  String get wire => switch (this) {
    minorIssues => 'minor_issues',
    _ => name,
  };
}

/// Mức khẩn cấp; thứ tự khai báo = mức tăng dần để so sánh bằng `index`.
enum Urgency {
  none('Không khẩn cấp'),
  monitor('Theo dõi thêm'),
  soon('Nên xử lý sớm'),
  urgent('Khẩn cấp');

  const Urgency(this.label);
  final String label;

  static Urgency parse(Object? v) {
    final k = _key(v);
    for (final u in values) {
      if (u.name == k) return u;
    }
    return monitor;
  }

  /// Giá trị cao hơn trong hai mức.
  Urgency atLeast(Urgency other) => index >= other.index ? this : other;
}

enum Severity {
  low('Nhẹ'),
  medium('Vừa'),
  high('Nặng');

  const Severity(this.label);
  final String label;

  static Severity parse(Object? v) {
    final k = _key(v);
    for (final s in values) {
      if (s.name == k) return s;
    }
    return medium;
  }
}

enum ActionPriority {
  now('Làm ngay'),
  soon('Sớm'),
  routine('Thường xuyên');

  const ActionPriority(this.label);
  final String label;

  static ActionPriority parse(Object? v) {
    final k = _key(v);
    for (final p in values) {
      if (p.name == k) return p;
    }
    return soon;
  }
}

class HealthIssue {
  const HealthIssue({
    required this.name,
    this.evidence = '',
    this.likelyCauses = const [],
    required this.severity,
    this.photoIndex,
  });

  final String name;
  final String evidence;
  final List<String> likelyCauses;
  final Severity severity;

  /// Số i trong nhãn "Ảnh i" (bắt đầu từ 1); null = không gắn ảnh nào.
  final int? photoIndex;

  Map<String, Object?> toJson() => {
    'name': name,
    'evidence': evidence,
    'likelyCauses': likelyCauses,
    'severity': severity.name,
    'photoIndex': photoIndex,
  };
}

class HealthAction {
  const HealthAction({required this.text, required this.priority});

  final String text;
  final ActionPriority priority;

  Map<String, Object?> toJson() => {'text': text, 'priority': priority.name};
}

class HealthModule {
  const HealthModule({
    required this.status,
    required this.urgency,
    this.issues = const [],
    this.actions = const [],
  });

  final HealthStatus status;
  final Urgency urgency;
  final List<HealthIssue> issues;
  final List<HealthAction> actions;

  HealthModule copyWith({
    HealthStatus? status,
    Urgency? urgency,
    List<HealthAction>? actions,
  }) => HealthModule(
    status: status ?? this.status,
    urgency: urgency ?? this.urgency,
    issues: issues,
    actions: actions ?? this.actions,
  );

  Map<String, Object?> toJson() => {
    'status': status.wire,
    'urgency': urgency.name,
    'issues': [for (final i in issues) i.toJson()],
    'actions': [for (final a in actions) a.toJson()],
  };
}

enum ConditionGrade {
  a('A', 'Như mới'),
  b('B', 'Tốt, lỗi rất nhỏ'),
  c('C', 'Đã qua sử dụng rõ'),
  d('D', 'Có lỗi đáng kể'),
  e('E', 'Hỏng nặng');

  const ConditionGrade(this.letter, this.label);
  final String letter;
  final String label;

  static ConditionGrade? parse(Object? v) {
    if (v is! String) return null;
    final up = v.trim().toUpperCase();
    for (final g in values) {
      if (g.letter == up) return g;
    }
    return null;
  }
}

class ConditionDefect {
  const ConditionDefect({required this.text, this.photoIndex});

  final String text;
  final int? photoIndex;

  Map<String, Object?> toJson() => {'text': text, 'photoIndex': photoIndex};
}

class ConditionModule {
  const ConditionModule({
    this.grade,
    this.description = '',
    this.defects = const [],
  });

  /// null khi AI trả hạng không hợp lệ.
  final ConditionGrade? grade;
  final String description;
  final List<ConditionDefect> defects;

  Map<String, Object?> toJson() => {
    'grade': grade?.letter,
    'description': description,
    'defects': [for (final d in defects) d.toJson()],
  };
}

enum AuthVerdict {
  likelyAuthentic('Có vẻ là hàng thật'),
  suspicious('Có điểm đáng ngờ'),
  likelyFake('Có vẻ là hàng giả'),
  inconclusive('Chưa đủ cơ sở kết luận');

  const AuthVerdict(this.label);
  final String label;

  static AuthVerdict parse(Object? v) => switch (_key(v)) {
    'likely_authentic' => likelyAuthentic,
    'suspicious' => suspicious,
    'likely_fake' => likelyFake,
    _ => inconclusive,
  };

  String get wire => switch (this) {
    likelyAuthentic => 'likely_authentic',
    likelyFake => 'likely_fake',
    _ => name,
  };
}

enum CheckpointResult {
  pass('Đạt'),
  concern('Đáng ngờ'),
  fail('Không đạt'),
  notVisible('Không thấy rõ');

  const CheckpointResult(this.label);
  final String label;

  static CheckpointResult parse(Object? v) => switch (_key(v)) {
    'pass' => pass,
    'concern' => concern,
    'fail' => fail,
    _ => notVisible,
  };

  String get wire => switch (this) {
    notVisible => 'not_visible',
    _ => name,
  };
}

class Checkpoint {
  const Checkpoint({
    required this.name,
    this.observation = '',
    required this.result,
    this.photoIndex,
  });

  final String name;
  final String observation;
  final CheckpointResult result;
  final int? photoIndex;

  Map<String, Object?> toJson() => {
    'name': name,
    'observation': observation,
    'result': result.wire,
    'photoIndex': photoIndex,
  };
}

class AuthenticityModule {
  const AuthenticityModule({
    required this.verdict,
    this.checkpoints = const [],
    this.redFlags = const [],
  });

  final AuthVerdict verdict;
  final List<Checkpoint> checkpoints;
  final List<String> redFlags;

  AuthenticityModule copyWith({AuthVerdict? verdict}) => AuthenticityModule(
    verdict: verdict ?? this.verdict,
    checkpoints: checkpoints,
    redFlags: redFlags,
  );

  Map<String, Object?> toJson() => {
    'verdict': verdict.wire,
    'checkpoints': [for (final c in checkpoints) c.toJson()],
    'redFlags': redFlags,
  };
}

class CareModule {
  const CareModule({this.tips = const [], this.warnings = const []});

  final List<String> tips;
  final List<String> warnings;

  CareModule copyWith({List<String>? tips, List<String>? warnings}) =>
      CareModule(tips: tips ?? this.tips, warnings: warnings ?? this.warnings);

  Map<String, Object?> toJson() => {'tips': tips, 'warnings': warnings};
}

/// Xu hướng so với lần kiểm tra trước (PLAN §4.4 comparison).
enum ComparisonTrend {
  improved('Tốt lên', '↑'),
  same('Giữ nguyên', '→'),
  worse('Xấu đi', '↓'),
  unknown('Chưa rõ', '?');

  const ComparisonTrend(this.label, this.arrow);
  final String label;
  final String arrow;

  static ComparisonTrend parse(Object? v) {
    final k = _key(v);
    for (final t in values) {
      if (t.name == k) return t;
    }
    return unknown;
  }
}

class ComparisonModule {
  const ComparisonModule({required this.trend, this.notes = ''});

  final ComparisonTrend trend;
  final String notes;

  ComparisonModule copyWith({String? notes}) =>
      ComparisonModule(trend: trend, notes: notes ?? this.notes);

  Map<String, Object?> toJson() => {'trend': trend.name, 'notes': notes};
}
