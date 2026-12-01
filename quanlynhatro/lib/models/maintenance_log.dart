/// Trạng thái xử lý sự cố (khóa lưu DB ở `maintenance_logs.status`).
class MaintenanceStatus {
  static const String open = 'open';
  static const String inProgress = 'in_progress';
  static const String done = 'done';

  static const List<String> all = [open, inProgress, done];

  static String label(String s) {
    switch (s) {
      case inProgress:
        return 'Đang xử lý';
      case done:
        return 'Xong';
      default:
        return 'Chờ xử lý';
    }
  }
}

/// Một sự cố / lần bảo trì của phòng.
class MaintenanceLog {
  final int? id;
  final int roomId;
  final String title;
  final String? description;
  final String status;
  final int cost;
  final DateTime? reportedAt;
  final DateTime? resolvedAt;

  /// Khoản chi (expenses.id) được tạo từ lần bảo trì này, nếu có.
  final int? expenseId;

  const MaintenanceLog({
    this.id,
    required this.roomId,
    required this.title,
    this.description,
    this.status = MaintenanceStatus.open,
    this.cost = 0,
    this.reportedAt,
    this.resolvedAt,
    this.expenseId,
  });

  bool get isDone => status == MaintenanceStatus.done;
  String get statusLabel => MaintenanceStatus.label(status);

  MaintenanceLog copyWith({
    int? id,
    int? roomId,
    String? title,
    String? description,
    bool clearDescription = false,
    String? status,
    int? cost,
    DateTime? reportedAt,
    bool clearReportedAt = false,
    DateTime? resolvedAt,
    bool clearResolvedAt = false,
    int? expenseId,
    bool clearExpenseId = false,
  }) {
    return MaintenanceLog(
      id: id ?? this.id,
      roomId: roomId ?? this.roomId,
      title: title ?? this.title,
      description:
          clearDescription ? null : (description ?? this.description),
      status: status ?? this.status,
      cost: cost ?? this.cost,
      reportedAt: clearReportedAt ? null : (reportedAt ?? this.reportedAt),
      resolvedAt: clearResolvedAt ? null : (resolvedAt ?? this.resolvedAt),
      expenseId: clearExpenseId ? null : (expenseId ?? this.expenseId),
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'room_id': roomId,
        'title': title,
        'description': description,
        'status': status,
        'cost': cost,
        'reported_at': reportedAt?.toIso8601String(),
        'resolved_at': resolvedAt?.toIso8601String(),
        'expense_id': expenseId,
      };

  factory MaintenanceLog.fromMap(Map<String, dynamic> map) => MaintenanceLog(
        id: map['id'] as int?,
        roomId: (map['room_id'] as num?)?.toInt() ?? 0,
        title: (map['title'] as String?) ?? '',
        description: map['description'] as String?,
        status: (map['status'] as String?) ?? MaintenanceStatus.open,
        cost: (map['cost'] as num?)?.toInt() ?? 0,
        reportedAt: map['reported_at'] != null
            ? DateTime.tryParse(map['reported_at'] as String)
            : null,
        resolvedAt: map['resolved_at'] != null
            ? DateTime.tryParse(map['resolved_at'] as String)
            : null,
        expenseId: (map['expense_id'] as num?)?.toInt(),
      );
}
