// Xuất báo cáo ra file .xlsx (hàm thuần: nhận dữ liệu, trả bytes; không đụng DB).

import 'package:excel/excel.dart';

import '../models/expense.dart';
import '../models/invoice.dart';
import '../models/payment.dart';
import '../models/room.dart';

/// Tên 3 sheet của file xuất.
class ExcelSheetNames {
  static const String summary = 'Tổng hợp';
  static const String byLocation = 'Theo địa điểm';
  static const String expenses = 'Chi phí';
}

/// Dữ liệu đầu vào để xuất. Mọi danh sách đã được lọc theo kỳ báo cáo.
class ExcelExportData {
  /// Nhãn kỳ: "Tháng 11/2026" hoặc "Năm 2026".
  final String periodLabel;

  /// Hóa đơn của kỳ.
  final List<Invoice> invoices;

  /// Các khoản thu có `paid_at` trong kỳ (có thể thuộc hóa đơn kỳ trước).
  final List<Payment> payments;

  /// Các khoản chi của kỳ.
  final List<Expense> expenses;

  /// roomId -> phòng (mọi địa điểm).
  final Map<int, Room> rooms;

  /// locationId -> tên địa điểm, theo thứ tự hiển thị.
  final Map<int, String> locationNames;

  /// tenantId -> họ tên khách.
  final Map<int, String> tenantNames;

  /// invoiceId -> roomId của mọi hóa đơn (để quy khoản thu về địa điểm).
  final Map<int, int> invoiceRoomIds;

  const ExcelExportData({
    required this.periodLabel,
    required this.invoices,
    required this.payments,
    required this.expenses,
    required this.rooms,
    required this.locationNames,
    required this.tenantNames,
    required this.invoiceRoomIds,
  });
}

/// Nhãn trạng thái thanh toán của hóa đơn.
String invoiceStatusLabel(Invoice i) {
  switch (i.paymentStatus) {
    case PaymentStatus.paid:
      return 'Đã thu';
    case PaymentStatus.partial:
      return 'Thu một phần';
    case PaymentStatus.carried:
      return 'Đã kết chuyển nợ';
    case PaymentStatus.unpaid:
      return 'Chưa thu';
  }
}

/// Số còn thiếu của hóa đơn trong báo cáo (HĐ đã kết chuyển nợ = 0, để không
/// đếm trùng với hóa đơn nhận kết chuyển).
int invoiceOutstanding(Invoice i) =>
    i.debtCarriedTo != null ? 0 : i.remaining;

/// Dựng file .xlsx với 3 sheet. Tiền là số (định dạng #,##0), có dòng tổng.
List<int> buildReportExcel(ExcelExportData data) {
  final excel = Excel.createExcel();
  final defaultName = excel.getDefaultSheet();
  _buildSummary(excel[ExcelSheetNames.summary], data);
  _buildByLocation(excel[ExcelSheetNames.byLocation], data);
  _buildExpenses(excel[ExcelSheetNames.expenses], data);
  if (defaultName != null &&
      defaultName != ExcelSheetNames.summary &&
      excel.tables.containsKey(defaultName)) {
    excel.delete(defaultName);
  }
  excel.setDefaultSheet(ExcelSheetNames.summary);
  final bytes = excel.encode();
  if (bytes == null) {
    throw StateError('Không tạo được file Excel.');
  }
  return bytes;
}

// ── Kiểu ô ───────────────────────────────────────────────────────────────────

final CellStyle _titleStyle = CellStyle(bold: true, fontSize: 14);
final CellStyle _headerStyle = CellStyle(
  bold: true,
  backgroundColorHex: ExcelColor.fromHexString('#D9E8F5'),
  horizontalAlign: HorizontalAlign.Center,
  verticalAlign: VerticalAlign.Center,
  textWrapping: TextWrapping.WrapText,
);
final CellStyle _moneyStyle = CellStyle(numberFormat: NumFormat.standard_3);
final CellStyle _totalLabelStyle = CellStyle(
  bold: true,
  backgroundColorHex: ExcelColor.fromHexString('#F2F2F2'),
);
final CellStyle _totalMoneyStyle = CellStyle(
  bold: true,
  backgroundColorHex: ExcelColor.fromHexString('#F2F2F2'),
  numberFormat: NumFormat.standard_3,
);

void _put(Sheet sheet, int col, int row, CellValue? value, [CellStyle? style]) {
  final cell = sheet
      .cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row));
  cell.value = value;
  if (style != null) cell.cellStyle = style;
}

void _header(Sheet sheet, int row, List<String> labels) {
  for (var c = 0; c < labels.length; c++) {
    _put(sheet, c, row, TextCellValue(labels[c]), _headerStyle);
  }
}

void _widths(Sheet sheet, List<double> widths) {
  for (var c = 0; c < widths.length; c++) {
    sheet.setColumnWidth(c, widths[c]);
  }
}

String _two(int n) => n.toString().padLeft(2, '0');

String _dateText(DateTime? d) =>
    d == null ? '' : '${_two(d.day)}/${_two(d.month)}/${d.year}';

// ── Sheet "Tổng hợp" ─────────────────────────────────────────────────────────

void _buildSummary(Sheet sheet, ExcelExportData d) {
  _put(sheet, 0, 0, TextCellValue('BÁO CÁO TỔNG HỢP - ${d.periodLabel}'),
      _titleStyle);
  const headers = [
    'STT',
    'Địa điểm',
    'Phòng',
    'Khách thuê',
    'Kỳ',
    'Tiền phòng',
    'Internet',
    'Thang máy, vệ sinh',
    'Máy giặt',
    'Tiền điện',
    'Tiền nước',
    'Phụ phí / Giảm trừ',
    'Tổng tháng',
    'Nợ cũ',
    'Phải thu',
    'Đã thu',
    'Còn thiếu',
    'Trạng thái',
  ];
  _header(sheet, 2, headers);

  final locOrder = {
    for (final e in d.locationNames.keys.toList().asMap().entries)
      e.value: e.key
  };
  final sorted = [...d.invoices]..sort((a, b) {
      final ra = d.rooms[a.roomId];
      final rb = d.rooms[b.roomId];
      final la = locOrder[ra?.locationId] ?? 1 << 20;
      final lb = locOrder[rb?.locationId] ?? 1 << 20;
      if (la != lb) return la.compareTo(lb);
      final p = (a.year * 12 + a.month).compareTo(b.year * 12 + b.month);
      if (p != 0) return p;
      return (ra?.roomNumber ?? '').compareTo(rb?.roomNumber ?? '');
    });

  var row = 3;
  final sums = List<int>.filled(12, 0); // 5..16 -> 0..11
  for (var i = 0; i < sorted.length; i++) {
    final inv = sorted[i];
    final room = d.rooms[inv.roomId];
    final values = <int>[
      inv.rentFee,
      inv.internetFee,
      inv.elevatorFee,
      inv.washingFee,
      inv.elecFee,
      inv.waterFee,
      inv.extraFee,
      inv.total,
      inv.prevDebt,
      inv.amountDue,
      inv.paidAmount,
      invoiceOutstanding(inv),
    ];
    _put(sheet, 0, row, IntCellValue(i + 1));
    _put(sheet, 1, row, TextCellValue(d.locationNames[room?.locationId] ?? ''));
    _put(sheet, 2, row, TextCellValue(room?.roomNumber ?? '?'));
    _put(sheet, 3, row, TextCellValue(d.tenantNames[inv.tenantId] ?? ''));
    _put(sheet, 4, row, TextCellValue('${_two(inv.month)}/${inv.year}'));
    for (var k = 0; k < values.length; k++) {
      _put(sheet, 5 + k, row, IntCellValue(values[k]), _moneyStyle);
      sums[k] += values[k];
    }
    _put(sheet, 17, row, TextCellValue(invoiceStatusLabel(inv)));
    row++;
  }
  _put(sheet, 0, row, TextCellValue('TỔNG CỘNG'), _totalLabelStyle);
  for (var c = 1; c < 5; c++) {
    _put(sheet, c, row, null, _totalLabelStyle);
  }
  for (var k = 0; k < sums.length; k++) {
    _put(sheet, 5 + k, row, IntCellValue(sums[k]), _totalMoneyStyle);
  }
  _put(sheet, 17, row, null, _totalLabelStyle);

  _widths(sheet, [
    6, 18, 9, 22, 9, 13, 11, 14, 11, 12, 12, 14, 14, 12, 13, 13, 13, 18 //
  ]);
}

// ── Sheet "Theo địa điểm" ────────────────────────────────────────────────────

void _buildByLocation(Sheet sheet, ExcelExportData d) {
  _put(sheet, 0, 0, TextCellValue('THEO ĐỊA ĐIỂM - ${d.periodLabel}'),
      _titleStyle);
  _header(sheet, 2, const [
    'STT',
    'Địa điểm',
    'Doanh thu',
    'Thực thu',
    'Còn nợ',
    'Tổng chi',
    'Lợi nhuận',
  ]);

  int? locOfRoom(int? roomId) => roomId == null ? null : d.rooms[roomId]?.locationId;

  var row = 3;
  var sRev = 0, sCol = 0, sDebt = 0, sExp = 0;
  var idx = 0;
  for (final entry in d.locationNames.entries) {
    final locId = entry.key;
    final revenue = d.invoices
        .where((i) => locOfRoom(i.roomId) == locId)
        .fold<int>(0, (s, i) => s + i.total);
    final debt = d.invoices
        .where((i) => locOfRoom(i.roomId) == locId)
        .fold<int>(0, (s, i) => s + invoiceOutstanding(i));
    final collected = d.payments
        .where((p) => locOfRoom(d.invoiceRoomIds[p.invoiceId]) == locId)
        .fold<int>(0, (s, p) => s + p.amount);
    final spent = d.expenses
        .where((e) => e.locationId == locId)
        .fold<int>(0, (s, e) => s + e.amount);
    idx++;
    _put(sheet, 0, row, IntCellValue(idx));
    _put(sheet, 1, row, TextCellValue(entry.value));
    _put(sheet, 2, row, IntCellValue(revenue), _moneyStyle);
    _put(sheet, 3, row, IntCellValue(collected), _moneyStyle);
    _put(sheet, 4, row, IntCellValue(debt), _moneyStyle);
    _put(sheet, 5, row, IntCellValue(spent), _moneyStyle);
    _put(sheet, 6, row, IntCellValue(collected - spent), _moneyStyle);
    sRev += revenue;
    sCol += collected;
    sDebt += debt;
    sExp += spent;
    row++;
  }
  _put(sheet, 0, row, TextCellValue('TỔNG CỘNG'), _totalLabelStyle);
  _put(sheet, 1, row, null, _totalLabelStyle);
  _put(sheet, 2, row, IntCellValue(sRev), _totalMoneyStyle);
  _put(sheet, 3, row, IntCellValue(sCol), _totalMoneyStyle);
  _put(sheet, 4, row, IntCellValue(sDebt), _totalMoneyStyle);
  _put(sheet, 5, row, IntCellValue(sExp), _totalMoneyStyle);
  _put(sheet, 6, row, IntCellValue(sCol - sExp), _totalMoneyStyle);

  _put(
      sheet,
      0,
      row + 2,
      TextCellValue('Doanh thu = tổng hóa đơn của kỳ (không gồm nợ cũ). '
          'Thực thu = tiền đã thu trong kỳ. Lợi nhuận = Thực thu − Tổng chi.'));
  _widths(sheet, [6, 24, 15, 15, 15, 15, 15]);
}

// ── Sheet "Chi phí" ──────────────────────────────────────────────────────────

void _buildExpenses(Sheet sheet, ExcelExportData d) {
  _put(sheet, 0, 0, TextCellValue('CHI PHÍ - ${d.periodLabel}'), _titleStyle);
  _header(sheet, 2, const [
    'STT',
    'Địa điểm',
    'Kỳ',
    'Ngày chi',
    'Hạng mục',
    'Nội dung',
    'Số tiền',
    'Ghi chú',
  ]);
  final locOrder = {
    for (final e in d.locationNames.keys.toList().asMap().entries)
      e.value: e.key
  };
  final sorted = [...d.expenses]..sort((a, b) {
      final p = (a.year * 12 + a.month).compareTo(b.year * 12 + b.month);
      if (p != 0) return p;
      final la = locOrder[a.locationId] ?? 1 << 20;
      final lb = locOrder[b.locationId] ?? 1 << 20;
      if (la != lb) return la.compareTo(lb);
      return (a.id ?? 0).compareTo(b.id ?? 0);
    });
  var row = 3;
  var sum = 0;
  for (var i = 0; i < sorted.length; i++) {
    final e = sorted[i];
    _put(sheet, 0, row, IntCellValue(i + 1));
    _put(sheet, 1, row, TextCellValue(d.locationNames[e.locationId] ?? ''));
    _put(sheet, 2, row, TextCellValue('${_two(e.month)}/${e.year}'));
    _put(sheet, 3, row, TextCellValue(_dateText(e.expenseDate)));
    _put(sheet, 4, row, TextCellValue(e.categoryLabel));
    _put(sheet, 5, row, TextCellValue(e.title));
    _put(sheet, 6, row, IntCellValue(e.amount), _moneyStyle);
    _put(sheet, 7, row, TextCellValue(e.notes ?? ''));
    sum += e.amount;
    row++;
  }
  _put(sheet, 0, row, TextCellValue('TỔNG CỘNG'), _totalLabelStyle);
  for (var c = 1; c < 6; c++) {
    _put(sheet, c, row, null, _totalLabelStyle);
  }
  _put(sheet, 6, row, IntCellValue(sum), _totalMoneyStyle);
  _put(sheet, 7, row, null, _totalLabelStyle);
  _widths(sheet, [6, 22, 9, 12, 18, 36, 15, 28]);
}
