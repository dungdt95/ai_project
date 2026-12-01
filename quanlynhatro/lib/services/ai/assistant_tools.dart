import '../../models/expense.dart';
import '../../models/invoice.dart';
import '../../models/room.dart';
import '../../models/tenant.dart';
import '../../providers/app_state.dart';
import '../../utils/format_utils.dart';
import '../../utils/report_calc.dart';

/// Hệ số: dùng > 2.5 lần trung bình 3 tháng trước là bất thường (tăng).
const double kUsageSpikeFactor = 2.5;

/// Dùng < 30% trung bình 3 tháng trước là bất thường (giảm).
const double kUsageDropFactor = 0.3;

/// Chênh lệch tối thiểu (kWh / m³) mới bị coi là bất thường, tránh báo
/// nhầm khi mức dùng nhỏ (vd TB 1 m³, tháng này 3 m³).
const int kMinElecDelta = 20;
const int kMinWaterDelta = 2;

/// Kết quả phân loại mức dùng của 1 tháng so với trung bình các tháng trước.
enum UsageFlag { normal, spike, drop }

/// Hàm thuần: [used] so với [prevAvg] (trung bình các tháng trước, > 0).
UsageFlag classifyUsage(num used, num prevAvg, {required int minDelta}) {
  if (prevAvg <= 0) return UsageFlag.normal;
  if (used > prevAvg * kUsageSpikeFactor && used - prevAvg >= minDelta) {
    return UsageFlag.spike;
  }
  if (used < prevAvg * kUsageDropFactor && prevAvg - used >= minDelta) {
    return UsageFlag.drop;
  }
  return UsageFlag.normal;
}

/// Mô tả hàm cho Gemini Function Calling (REST `tools.functionDeclarations`).
const String _locationDesc =
    'Tùy chọn. Bỏ trống = địa điểm đang chọn; "all" = tất cả địa điểm; '
    'hoặc tên địa điểm.';

final List<Map<String, dynamic>> assistantFunctionDeclarations = [
  {
    'name': 'getUnpaidInvoices',
    'description':
        'Danh sách phòng còn nợ tiền (hóa đơn chưa thu đủ) của một tháng. '
            'Bỏ trống tháng/năm = tháng hiện tại.',
    'parameters': {
      'type': 'OBJECT',
      'properties': {
        'month': {'type': 'INTEGER', 'description': 'Tháng 1-12'},
        'year': {'type': 'INTEGER', 'description': 'Năm, vd 2026'},
        'location': {'type': 'STRING', 'description': _locationDesc},
      },
    },
  },
  {
    'name': 'getRoomHistory',
    'description':
        'Lịch sử hóa đơn (điện, nước, tổng tiền, tình trạng thu) của một '
            'phòng trong vài tháng gần nhất, kèm khách đang thuê.',
    'parameters': {
      'type': 'OBJECT',
      'properties': {
        'room': {'type': 'STRING', 'description': 'Số phòng, vd "201"'},
        'months': {
          'type': 'INTEGER',
          'description': 'Số tháng gần nhất (1-24), mặc định 6'
        },
        'location': {'type': 'STRING', 'description': _locationDesc},
      },
      'required': ['room'],
    },
  },
  {
    'name': 'getMonthlyFinanceSummary',
    'description':
        'Tổng hợp tài chính một tháng: doanh thu, thực thu, còn nợ, tổng chi, '
            'lợi nhuận.',
    'parameters': {
      'type': 'OBJECT',
      'properties': {
        'month': {'type': 'INTEGER', 'description': 'Tháng 1-12'},
        'year': {'type': 'INTEGER', 'description': 'Năm, vd 2026'},
        'location': {'type': 'STRING', 'description': _locationDesc},
      },
      'required': ['month', 'year'],
    },
  },
  {
    'name': 'getExpiringContracts',
    'description':
        'Hợp đồng của khách đang thuê sắp hết hạn trong N ngày tới (kèm các '
            'hợp đồng đã quá hạn).',
    'parameters': {
      'type': 'OBJECT',
      'properties': {
        'days': {
          'type': 'INTEGER',
          'description': 'Số ngày tới, mặc định 30'
        },
        'location': {'type': 'STRING', 'description': _locationDesc},
      },
    },
  },
  {
    'name': 'detectUsageAnomalies',
    'description':
        'Phòng dùng điện/nước bất thường trong một tháng: cao hơn 2.5 lần '
            'hoặc thấp hơn hẳn so với trung bình 3 tháng trước.',
    'parameters': {
      'type': 'OBJECT',
      'properties': {
        'month': {'type': 'INTEGER', 'description': 'Tháng 1-12'},
        'year': {'type': 'INTEGER', 'description': 'Năm, vd 2026'},
        'location': {'type': 'STRING', 'description': _locationDesc},
      },
      'required': ['month', 'year'],
    },
  },
];

/// Các hàm CHỈ ĐỌC trợ lý AI được gọi. Không có hàm ghi, không sinh SQL.
/// Kết quả gọn, KHÔNG chứa SĐT/CCCD (chỉ tên khách + số phòng).
class AssistantTools {
  static const int maxRows = 40;

  final AppState app;
  final DateTime Function() _now;

  AssistantTools(this.app, {DateTime Function()? now})
      : _now = now ?? DateTime.now;

  static const Set<String> toolNames = {
    'getUnpaidInvoices',
    'getRoomHistory',
    'getMonthlyFinanceSummary',
    'getExpiringContracts',
    'detectUsageAnomalies',
  };

  /// Chạy hàm [name]. Hàm không tồn tại / tham số sai -> `{'error': ...}`
  /// (để AI tự nói rõ với người dùng, không ném lỗi).
  Future<Map<String, dynamic>> execute(
      String name, Map<String, dynamic> args) async {
    try {
      switch (name) {
        case 'getUnpaidInvoices':
          return await getUnpaidInvoices(
              month: _int(args['month']),
              year: _int(args['year']),
              location: _str(args['location']));
        case 'getRoomHistory':
          return await getRoomHistory(
              room: _str(args['room']) ?? '',
              months: _int(args['months']) ?? 6,
              location: _str(args['location']));
        case 'getMonthlyFinanceSummary':
          return await getMonthlyFinanceSummary(
              month: _int(args['month']),
              year: _int(args['year']),
              location: _str(args['location']));
        case 'getExpiringContracts':
          return await getExpiringContracts(
              days: _int(args['days']) ?? 30, location: _str(args['location']));
        case 'detectUsageAnomalies':
          return await detectUsageAnomalies(
              month: _int(args['month']),
              year: _int(args['year']),
              location: _str(args['location']));
        default:
          return {'error': 'Không có hàm "$name".'};
      }
    } catch (_) {
      return {'error': 'Không đọc được dữ liệu cho hàm "$name".'};
    }
  }

  static int? _int(Object? v) {
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v.trim());
    return null;
  }

  static String? _str(Object? v) {
    final s = v?.toString().trim();
    return (s == null || s.isEmpty) ? null : s;
  }

  // ---- phạm vi địa điểm ----

  Future<_Scope> _scope(String? location) async {
    final loc = location?.toLowerCase();
    if (loc == 'all' || loc == 'tất cả' || loc == 'tat ca') {
      return _Scope(null, 'tất cả địa điểm', await app.roomRepo.getAll());
    }
    if (loc != null) {
      for (final l in app.locations) {
        if (l.name.toLowerCase().contains(loc)) {
          return _Scope(l.id, l.name, await app.roomRepo.getAll(locationId: l.id));
        }
      }
    }
    final cur = app.currentLocation;
    if (cur == null) {
      return _Scope(null, 'tất cả địa điểm', await app.roomRepo.getAll());
    }
    return _Scope(cur.id, cur.name, await app.roomRepo.getAll(locationId: cur.id));
  }

  Future<Map<int, String>> _tenantNames() async => {
        for (final t in await app.tenantRepo.getAll())
          if (t.id != null) t.id!: t.fullName
      };

  String? _checkMonth(int month, int year) {
    if (month < 1 || month > 12 || year < 2000 || year > 2100) {
      return 'Tháng/năm không hợp lệ.';
    }
    return null;
  }

  static String _status(Invoice i) {
    switch (i.paymentStatus) {
      case PaymentStatus.paid:
        return 'đã thu đủ';
      case PaymentStatus.partial:
        return 'thu một phần';
      case PaymentStatus.carried:
        return 'đã kết chuyển nợ sang tháng sau';
      case PaymentStatus.unpaid:
        return 'chưa thu';
    }
  }

  // ---- 5 hàm ----

  Future<Map<String, dynamic>> getUnpaidInvoices(
      {int? month, int? year, String? location}) async {
    final now = _now();
    final m = month ?? now.month;
    final y = year ?? now.year;
    final bad = _checkMonth(m, y);
    if (bad != null) return {'error': bad};
    final scope = await _scope(location);
    final byId = {for (final r in scope.rooms) r.id!: r};
    final invoices = await app.invoiceRepo
        .getByMonthAndRooms(m, y, byId.keys.toList());
    final names = await _tenantNames();
    final unpaid = invoices.where((i) => i.needsPayment).toList()
      ..sort((a, b) => byId[a.roomId]!.roomNumber
          .compareTo(byId[b.roomId]!.roomNumber));
    final total = unpaid.fold<int>(0, (s, i) => s + i.remaining);
    return {
      'scope': scope.label,
      'month': m,
      'year': y,
      'invoiceCountInMonth': invoices.length,
      'unpaidCount': unpaid.length,
      'totalRemainingVnd': total,
      'invoices': [
        for (final i in unpaid.take(maxRows))
          {
            'room': byId[i.roomId]!.roomNumber,
            'tenant': names[i.tenantId],
            'totalVnd': i.total,
            'previousDebtVnd': i.prevDebt,
            'paidVnd': i.paidAmount,
            'remainingVnd': i.remaining,
            'status': _status(i),
          }
      ],
      if (unpaid.length > maxRows) 'truncated': true,
    };
  }

  Future<Map<String, dynamic>> getRoomHistory(
      {required String room, int months = 6, String? location}) async {
    if (room.trim().isEmpty) return {'error': 'Thiếu số phòng.'};
    final n = months.clamp(1, 24);
    final scope = await _scope(location);
    final matches = scope.rooms
        .where((r) =>
            r.roomNumber.trim().toLowerCase() == room.trim().toLowerCase())
        .toList();
    if (matches.isEmpty) {
      return {'error': 'Không tìm thấy phòng "$room" (${scope.label}).'};
    }
    if (matches.length > 1) {
      return {
        'error': 'Có nhiều phòng "$room" ở các địa điểm khác nhau; hãy chỉ '
            'định tham số location.'
      };
    }
    final r = matches.single;
    final invoices = (await app.invoiceRepo.getByRoom(r.id!)).take(n).toList();
    final tenant = await app.tenantRepo.getCurrentByRoom(r.id!);
    return {
      'room': r.roomNumber,
      'scope': scope.label,
      'currentTenant': tenant?.fullName,
      'contractEnd': _date(tenant?.contractEnd),
      'invoices': [
        for (final i in invoices)
          {
            'month': i.month,
            'year': i.year,
            'electricityKwh': i.elecUsed,
            'waterM3': i.waterUsed,
            'totalVnd': i.total,
            'remainingVnd': i.remaining,
            'status': _status(i),
          }
      ],
    };
  }

  Future<Map<String, dynamic>> getMonthlyFinanceSummary(
      {int? month, int? year, String? location}) async {
    final now = _now();
    final m = month ?? now.month;
    final y = year ?? now.year;
    final bad = _checkMonth(m, y);
    if (bad != null) return {'error': bad};
    final scope = await _scope(location);
    final ids = scope.rooms.map((r) => r.id!).toList();
    final invoices = await app.invoiceRepo.getByMonthAndRooms(m, y, ids);
    final payments = await app.paymentRepo.listPaidInMonth(m, y, roomIds: ids);
    final List<Expense> expenses = scope.locationId == null
        ? await app.expenseRepo.listByMonth(m, y)
        : await app.expenseRepo.listByLocationMonth(scope.locationId!, m, y);
    final report = calcMonthReport(
        month: m, year: y, invoices: invoices, payments: payments);
    final spent = expenses.fold<int>(0, (s, e) => s + e.amount);
    final byCat = <String, int>{};
    for (final e in expenses) {
      final k = ExpenseCategory.label(e.category);
      byCat[k] = (byCat[k] ?? 0) + e.amount;
    }
    return {
      'scope': scope.label,
      'month': m,
      'year': y,
      'invoiceCount': invoices.length,
      'revenueVnd': report.revenue,
      'collectedVnd': report.collected,
      'outstandingVnd': report.outstanding,
      'expenseVnd': spent,
      'expenseByCategoryVnd': byCat,
      'netProfitVnd': report.collected - spent,
    };
  }

  Future<Map<String, dynamic>> getExpiringContracts(
      {int days = 30, String? location}) async {
    final n = days.clamp(0, 3650);
    final scope = await _scope(location);
    final byId = {for (final r in scope.rooms) r.id!: r};
    final today = DateTime(_now().year, _now().month, _now().day);
    final rows = <({Room room, Tenant tenant, int left})>[];
    for (final t in await app.tenantRepo.getAll(currentOnly: true)) {
      final room = byId[t.roomId];
      final end = t.contractEnd;
      if (room == null || end == null) continue;
      final left =
          DateTime(end.year, end.month, end.day).difference(today).inDays;
      if (left <= n) rows.add((room: room, tenant: t, left: left));
    }
    rows.sort((a, b) => a.left.compareTo(b.left));
    return {
      'scope': scope.label,
      'withinDays': n,
      'count': rows.length,
      'contracts': [
        for (final r in rows.take(maxRows))
          {
            'room': r.room.roomNumber,
            'tenant': r.tenant.fullName,
            'contractEnd': _date(r.tenant.contractEnd),
            'daysLeft': r.left,
            'status': r.left < 0 ? 'đã quá hạn' : 'sắp hết hạn',
          }
      ],
      if (rows.length > maxRows) 'truncated': true,
    };
  }

  Future<Map<String, dynamic>> detectUsageAnomalies(
      {int? month, int? year, String? location}) async {
    final now = _now();
    final m = month ?? now.month;
    final y = year ?? now.year;
    final bad = _checkMonth(m, y);
    if (bad != null) return {'error': bad};
    final scope = await _scope(location);
    final names = await _tenantNames();
    final key = y * 12 + (m - 1);
    final findings = <Map<String, dynamic>>[];
    var checked = 0;
    for (final r in scope.rooms) {
      final all = await app.invoiceRepo.getByRoom(r.id!);
      final cur = all.where((i) => i.year * 12 + i.month - 1 == key);
      if (cur.isEmpty) continue;
      final inv = cur.first;
      final prev = all.where((i) {
        final k = i.year * 12 + i.month - 1;
        return k >= key - 3 && k < key;
      }).toList();
      if (prev.isEmpty) continue;
      checked++;
      final avgE = prev.fold<int>(0, (s, i) => s + i.elecUsed) / prev.length;
      final avgW = prev.fold<int>(0, (s, i) => s + i.waterUsed) / prev.length;
      for (final (label, unit, used, avg, delta) in [
        ('điện', 'kWh', inv.elecUsed, avgE, kMinElecDelta),
        ('nước', 'm3', inv.waterUsed, avgW, kMinWaterDelta),
      ]) {
        final flag = classifyUsage(used, avg, minDelta: delta);
        if (flag == UsageFlag.normal) continue;
        findings.add({
          'room': r.roomNumber,
          'tenant': names[inv.tenantId],
          'type': label,
          'unit': unit,
          'usedThisMonth': used,
          'averagePrevMonths': double.parse(avg.toStringAsFixed(1)),
          'previousMonthsCount': prev.length,
          'anomaly': flag == UsageFlag.spike
              ? 'cao hơn 2.5 lần trung bình'
              : 'thấp hơn hẳn trung bình',
        });
      }
    }
    return {
      'scope': scope.label,
      'month': m,
      'year': y,
      'roomsCompared': checked,
      'anomalyCount': findings.length,
      'anomalies': findings.take(maxRows).toList(),
    };
  }

  static String? _date(DateTime? d) => d == null ? null : FormatUtils.date(d);
}

class _Scope {
  final int? locationId; // null = tất cả
  final String label;
  final List<Room> rooms;
  _Scope(this.locationId, this.label, this.rooms);
}
