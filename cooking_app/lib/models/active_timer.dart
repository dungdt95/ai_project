/// Hẹn giờ đang chạy. Thời gian còn lại tính từ [endAtMs], không đếm tick (PLAN §4.2).
class ActiveTimer {
  const ActiveTimer({
    required this.id,
    required this.recipeId,
    required this.label,
    required this.stepOrder,
    required this.durationSeconds,
    required this.endAtMs,
    required this.notificationId,
  });

  final String id;
  final String recipeId;
  final String label;
  final int stepOrder;
  final int durationSeconds;
  final int endAtMs;
  final int notificationId;

  int remainingMs(int nowMs) {
    final r = endAtMs - nowMs;
    return r < 0 ? 0 : r;
  }

  /// Làm tròn lên để hiển thị 00:01 cho đến khi thật sự hết giờ.
  int remainingSeconds(int nowMs) => (remainingMs(nowMs) / 1000).ceil();

  bool isExpired(int nowMs) => nowMs >= endAtMs;

  ActiveTimer copyWith({int? durationSeconds, int? endAtMs}) => ActiveTimer(
    id: id,
    recipeId: recipeId,
    label: label,
    stepOrder: stepOrder,
    durationSeconds: durationSeconds ?? this.durationSeconds,
    endAtMs: endAtMs ?? this.endAtMs,
    notificationId: notificationId,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'recipeId': recipeId,
    'label': label,
    'stepOrder': stepOrder,
    'durationSeconds': durationSeconds,
    'endAtMs': endAtMs,
    'notificationId': notificationId,
  };

  /// null nếu dữ liệu hỏng.
  static ActiveTimer? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final recipeId = json['recipeId'];
    final label = json['label'];
    final stepOrder = json['stepOrder'];
    final duration = json['durationSeconds'];
    final endAt = json['endAtMs'];
    final nid = json['notificationId'];
    if (id is! String ||
        id.isEmpty ||
        recipeId is! String ||
        label is! String ||
        stepOrder is! int ||
        duration is! int ||
        endAt is! int ||
        nid is! int ||
        duration <= 0) {
      return null;
    }
    return ActiveTimer(
      id: id,
      recipeId: recipeId,
      label: label,
      stepOrder: stepOrder,
      durationSeconds: duration,
      endAtMs: endAt,
      notificationId: nid,
    );
  }
}
