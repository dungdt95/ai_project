import '../../core/utils/recurrence.dart';

class RecurringTransaction {
  final int? id;
  final String type; // 'income' | 'expense'
  final double amount;
  final int categoryId;
  final int? walletId;
  final String frequency; // RecurrenceFrequency
  final int dayOfPeriod; // monthly 1..31 | weekly 1..7 (Thứ 2 = 1)
  final String startDate;
  final String nextDate; // lần đến hạn kế tiếp chưa xử lý
  final bool autoCreate;
  final bool isActive;
  final String? note;
  final String createdAt;
  // Chỉ có khi đọc qua RecurringRepository.getAll (JOIN).
  final String? categoryName;
  final String? categoryIcon;
  final String? categoryColor;
  final String? walletName;

  const RecurringTransaction({
    this.id,
    required this.type,
    required this.amount,
    required this.categoryId,
    this.walletId,
    required this.frequency,
    required this.dayOfPeriod,
    required this.startDate,
    required this.nextDate,
    this.autoCreate = false,
    this.isActive = true,
    this.note,
    required this.createdAt,
    this.categoryName,
    this.categoryIcon,
    this.categoryColor,
    this.walletName,
  });

  bool get isWeekly => frequency == RecurrenceFrequency.weekly;

  factory RecurringTransaction.fromMap(Map<String, dynamic> m) => RecurringTransaction(
        id: m['id'] as int?,
        type: m['type'] as String,
        amount: (m['amount'] as num).toDouble(),
        categoryId: m['category_id'] as int,
        walletId: m['wallet_id'] as int?,
        frequency: m['frequency'] as String,
        dayOfPeriod: m['day_of_period'] as int,
        startDate: m['start_date'] as String,
        nextDate: m['next_date'] as String,
        autoCreate: (m['auto_create'] as int? ?? 0) == 1,
        isActive: (m['is_active'] as int? ?? 1) == 1,
        note: m['note'] as String?,
        createdAt: m['created_at'] as String? ?? DateTime.now().toIso8601String(),
        categoryName: m['cat_name'] as String?,
        categoryIcon: m['cat_icon'] as String?,
        categoryColor: m['cat_color'] as String?,
        walletName: m['wallet_name'] as String?,
      );

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'type': type,
        'amount': amount,
        'category_id': categoryId,
        'wallet_id': walletId,
        'frequency': frequency,
        'day_of_period': dayOfPeriod,
        'start_date': startDate,
        'next_date': nextDate,
        'auto_create': autoCreate ? 1 : 0,
        'is_active': isActive ? 1 : 0,
        'note': note,
        'created_at': createdAt,
      };

  RecurringTransaction copyWith({String? nextDate, bool? isActive}) => RecurringTransaction(
        id: id,
        type: type,
        amount: amount,
        categoryId: categoryId,
        walletId: walletId,
        frequency: frequency,
        dayOfPeriod: dayOfPeriod,
        startDate: startDate,
        nextDate: nextDate ?? this.nextDate,
        autoCreate: autoCreate,
        isActive: isActive ?? this.isActive,
        note: note,
        createdAt: createdAt,
        categoryName: categoryName,
        categoryIcon: categoryIcon,
        categoryColor: categoryColor,
        walletName: walletName,
      );
}

/// Một kỳ định kỳ đã đến hạn, chờ người dùng xác nhận (mẫu thủ công).
class DueOccurrence {
  final RecurringTransaction template;
  final String dueDate; // yyyy-MM-dd
  const DueOccurrence(this.template, this.dueDate);
}
