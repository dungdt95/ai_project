/// Hạng mục chi phí (khóa lưu DB ở cột `expenses.category`).
class ExpenseCategory {
  static const String electricTotal = 'electric_total';
  static const String waterTotal = 'water_total';
  static const String internet = 'internet';
  static const String repair = 'repair';
  static const String rentCost = 'rent_cost';
  static const String other = 'other';

  static const List<String> all = [
    electricTotal,
    waterTotal,
    internet,
    repair,
    rentCost,
    other,
  ];

  static bool isValid(String? c) => c != null && all.contains(c);

  /// Điện/nước tổng có thể ghi số kWh / m³ trên hóa đơn nhà nước.
  static bool hasMeter(String c) => c == electricTotal || c == waterTotal;

  static String label(String c) {
    switch (c) {
      case electricTotal:
        return 'Điện tổng';
      case waterTotal:
        return 'Nước tổng';
      case internet:
        return 'Internet';
      case repair:
        return 'Sửa chữa';
      case rentCost:
        return 'Tiền thuê lại nhà';
      default:
        return 'Khác';
    }
  }
}

/// Một khoản chi của địa điểm trong một tháng.
class Expense {
  final int? id;
  final int locationId;
  final int month;
  final int year;
  final String category;
  final String title;
  final int amount;

  /// Số kWh / m³ ghi trên hóa đơn nhà nước (chỉ điện/nước tổng).
  final int? meterUsed;
  final DateTime? expenseDate;
  final String? receiptImagePath; // đường dẫn tương đối dưới media/
  final String? notes;
  final DateTime createdAt;

  Expense({
    this.id,
    required this.locationId,
    required this.month,
    required this.year,
    required this.category,
    required this.title,
    required this.amount,
    this.meterUsed,
    this.expenseDate,
    this.receiptImagePath,
    this.notes,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  String get categoryLabel => ExpenseCategory.label(category);

  Expense copyWith({
    int? id,
    int? locationId,
    int? month,
    int? year,
    String? category,
    String? title,
    int? amount,
    int? meterUsed,
    bool clearMeterUsed = false,
    DateTime? expenseDate,
    bool clearExpenseDate = false,
    String? receiptImagePath,
    bool clearReceipt = false,
    String? notes,
    bool clearNotes = false,
    DateTime? createdAt,
  }) {
    return Expense(
      id: id ?? this.id,
      locationId: locationId ?? this.locationId,
      month: month ?? this.month,
      year: year ?? this.year,
      category: category ?? this.category,
      title: title ?? this.title,
      amount: amount ?? this.amount,
      meterUsed: clearMeterUsed ? null : (meterUsed ?? this.meterUsed),
      expenseDate: clearExpenseDate ? null : (expenseDate ?? this.expenseDate),
      receiptImagePath:
          clearReceipt ? null : (receiptImagePath ?? this.receiptImagePath),
      notes: clearNotes ? null : (notes ?? this.notes),
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'location_id': locationId,
        'month': month,
        'year': year,
        'category': category,
        'title': title,
        'amount': amount,
        'meter_used': meterUsed,
        'expense_date': expenseDate?.toIso8601String(),
        'receipt_image_path': receiptImagePath,
        'notes': notes,
        'created_at': createdAt.toIso8601String(),
      };

  factory Expense.fromMap(Map<String, dynamic> map) => Expense(
        id: map['id'] as int?,
        locationId: (map['location_id'] as num?)?.toInt() ?? 0,
        month: (map['month'] as num?)?.toInt() ?? 1,
        year: (map['year'] as num?)?.toInt() ?? DateTime.now().year,
        category: (map['category'] as String?) ?? ExpenseCategory.other,
        title: (map['title'] as String?) ?? '',
        amount: (map['amount'] as num?)?.toInt() ?? 0,
        meterUsed: (map['meter_used'] as num?)?.toInt(),
        expenseDate: map['expense_date'] != null
            ? DateTime.tryParse(map['expense_date'] as String)
            : null,
        receiptImagePath: map['receipt_image_path'] as String?,
        notes: map['notes'] as String?,
        createdAt: map['created_at'] != null
            ? DateTime.tryParse(map['created_at'] as String) ?? DateTime.now()
            : DateTime.now(),
      );
}
