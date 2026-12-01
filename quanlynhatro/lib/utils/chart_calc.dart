// Số liệu cho biểu đồ báo cáo (thuần Dart, không import Flutter).

import '../models/expense.dart';
import '../models/payment.dart';
import '../models/room.dart';

/// Thu – chi – lợi nhuận của một tháng.
class MonthFinance {
  final int month;
  final int year;

  /// Thực thu = Σ payments có `paid_at` trong tháng.
  final int collected;

  /// Tổng chi = Σ expenses của tháng (theo cột month/year của khoản chi).
  final int expense;

  const MonthFinance({
    required this.month,
    required this.year,
    required this.collected,
    required this.expense,
  });

  /// Lợi nhuận ròng = Thực thu − Tổng chi (giống màn Báo cáo).
  int get profit => collected - expense;
}

/// [count] tháng liên tiếp kết thúc ở [endMonth]/[endYear], tháng cũ nhất trước.
List<({int month, int year})> monthsEnding(int endMonth, int endYear,
    {int count = 6}) {
  final out = <({int month, int year})>[];
  for (var i = count - 1; i >= 0; i--) {
    final d = DateTime(endYear, endMonth - i);
    out.add((month: d.month, year: d.year));
  }
  return out;
}

/// Thu/Chi/Lợi nhuận [count] tháng gần nhất (tính đến [endMonth]/[endYear]).
/// [payments] và [expenses] đã được lọc theo phạm vi (địa điểm / tổng hợp);
/// khoản nằm ngoài các tháng đang xét bị bỏ qua.
List<MonthFinance> buildMonthlyFinance({
  required int endMonth,
  required int endYear,
  required Iterable<Payment> payments,
  required Iterable<Expense> expenses,
  int count = 6,
}) {
  return [
    for (final m in monthsEnding(endMonth, endYear, count: count))
      MonthFinance(
        month: m.month,
        year: m.year,
        collected: payments
            .where((p) => p.paidAt.year == m.year && p.paidAt.month == m.month)
            .fold<int>(0, (s, p) => s + p.amount),
        expense: expenses
            .where((e) => e.year == m.year && e.month == m.month)
            .fold<int>(0, (s, e) => s + e.amount),
      ),
  ];
}

/// Tỷ lệ lấp đầy: số phòng có khách hiện tại / tổng số phòng.
class Occupancy {
  final int occupied;
  final int total;
  const Occupancy({required this.occupied, required this.total});

  /// 0–100; không có phòng nào thì 0.
  double get percent => total == 0 ? 0 : occupied * 100 / total;
}

/// Lấp đầy của [rooms]; [occupiedRoomIds] = các phòng đang có khách hiện tại.
Occupancy calcOccupancy(Iterable<Room> rooms, Set<int> occupiedRoomIds) {
  var total = 0;
  var occupied = 0;
  for (final r in rooms) {
    total++;
    if (r.id != null && occupiedRoomIds.contains(r.id)) occupied++;
  }
  return Occupancy(occupied: occupied, total: total);
}

/// Lấp đầy theo từng địa điểm (key = locationId, chỉ địa điểm có phòng).
Map<int, Occupancy> occupancyByLocation(
    Iterable<Room> rooms, Set<int> occupiedRoomIds) {
  final byLoc = <int, List<Room>>{};
  for (final r in rooms) {
    byLoc.putIfAbsent(r.locationId, () => []).add(r);
  }
  return {
    for (final e in byLoc.entries) e.key: calcOccupancy(e.value, occupiedRoomIds)
  };
}

/// Số tiền rút gọn cho trục biểu đồ: 3,2tr · 450k · 1,5 tỷ · 0.
String formatCompactMoney(num value) {
  final neg = value < 0;
  final v = value.abs();
  String fmt(double x, String unit) {
    var s = x.toStringAsFixed(1);
    if (s.endsWith('.0')) s = s.substring(0, s.length - 2);
    return '$s$unit'.replaceAll('.', ',');
  }

  String out;
  if (v >= 999950000) {
    out = fmt(v / 1e9, ' tỷ');
  } else if (v >= 999950) {
    out = fmt(v / 1e6, 'tr');
  } else if (v >= 1e3) {
    out = fmt(v / 1e3, 'k');
  } else {
    out = v.toStringAsFixed(0);
  }
  return neg && v != 0 ? '-$out' : out;
}
