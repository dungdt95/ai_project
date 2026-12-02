import '../core/utils/formatters.dart';
import '../data/models/bank_deposit.dart';
import '../data/models/loan.dart';
import '../data/models/transaction.dart';
import '../data/models/wallet.dart';

/// Khoảng thời gian xuất dữ liệu; [start]/[end] dạng `yyyy-MM-dd`, null = không giới hạn.
class ExportRange {
  final String label;
  final String? start;
  final String? end;
  const ExportRange._(this.label, this.start, this.end);

  const ExportRange.all() : this._('Tất cả', null, null);

  factory ExportRange.thisMonth(DateTime now) => ExportRange._(
        'Tháng ${formatMonth(now)}',
        toIso(DateTime(now.year, now.month, 1)),
        toIso(DateTime(now.year, now.month + 1, 0)),
      );

  factory ExportRange.thisYear(DateTime now) => ExportRange._(
        'Năm ${now.year}',
        toIso(DateTime(now.year, 1, 1)),
        toIso(DateTime(now.year, 12, 31)),
      );

  factory ExportRange.custom(DateTime from, DateTime to) => ExportRange._(
        '${formatDate(from)} - ${formatDate(to)}',
        toIso(from),
        toIso(to),
      );

  /// Mốc dùng cho câu truy vấn tổng hợp (cần cả hai đầu).
  String get queryStart => start ?? '0000-01-01';
  String get queryEnd => end ?? '9999-12-31';
}

/// Một bảng trong file xuất. Ô là `String`, `num` hoặc `null`.
class ExportSheet {
  final String name;
  final List<String> headers;
  final List<List<Object?>> rows;

  /// Chỉ số cột chứa số tiền (xlsx định dạng #,##0).
  final Set<int> moneyColumns;

  const ExportSheet(this.name, this.headers, this.rows, {this.moneyColumns = const {}});
}

/// Một dòng của sheet "Tổng hợp danh mục".
class CategoryTotalRow {
  final String type; // 'expense' | 'income'
  final String name;
  final double total;
  const CategoryTotalRow(this.type, this.name, this.total);
}

/// Dữ liệu thô đã đọc từ repository; [buildExportSheets] chỉ biến đổi, không chạm DB.
class ExportInput {
  final ExportRange range;
  final List<Transaction> transactions;
  final List<CategoryTotalRow> categoryTotals;
  final List<WalletBalance> wallets;
  final List<BankDeposit> deposits;
  final List<Loan> loans;

  const ExportInput({
    required this.range,
    required this.transactions,
    required this.categoryTotals,
    required this.wallets,
    required this.deposits,
    required this.loans,
  });
}

String _typeLabel(String type) => switch (type) {
      'income' => 'Thu nhập',
      'expense' => 'Chi tiêu',
      _ => 'Chuyển tiền',
    };

String _loanStatus(String s) => switch (s) {
      'paid' => 'Đã tất toán',
      'partial' => 'Trả một phần',
      'overdue' => 'Quá hạn',
      _ => 'Chưa trả',
    };

List<ExportSheet> buildExportSheets(ExportInput input) {
  return [
    _transactionsSheet(input.transactions),
    _categorySheet(input.categoryTotals),
    _walletsSheet(input.wallets),
    _depositsSheet(input.deposits),
    _loansSheet(input.loans),
  ];
}

ExportSheet _transactionsSheet(List<Transaction> txs) {
  final rows = <List<Object?>>[];
  for (final t in txs) {
    final transfer = t.isTransfer;
    // Chuyển tiền một phía NULL (sổ tiết kiệm / khoản vay) hiện tên phía ngoài.
    final ext = TxRef.externalLabel(t.refType);
    rows.add([
      formatDateFromString(t.date),
      _typeLabel(t.type),
      transfer ? 'Chuyển tiền' : (t.category?.name ?? ''),
      t.walletId == null ? (transfer ? ext : '') : (t.walletName ?? ''),
      transfer ? (t.targetWalletId == null ? ext : (t.targetWalletName ?? '')) : '',
      t.amount,
      t.note ?? '',
    ]);
  }
  return ExportSheet(
    'Giao dịch',
    const ['Ngày', 'Loại', 'Danh mục', 'Ví', 'Ví đích', 'Số tiền', 'Ghi chú'],
    rows,
    moneyColumns: const {5},
  );
}

ExportSheet _categorySheet(List<CategoryTotalRow> totals) {
  // Tỷ lệ tính trong từng loại (thu / chi), không trộn hai loại.
  final sumByType = <String, double>{};
  for (final r in totals) {
    sumByType[r.type] = (sumByType[r.type] ?? 0) + r.total;
  }
  final ordered = [
    ...totals.where((r) => r.type == 'expense'),
    ...totals.where((r) => r.type == 'income'),
  ];
  return ExportSheet(
    'Tổng hợp danh mục',
    const ['Loại', 'Danh mục', 'Tổng tiền', 'Tỷ lệ (%)'],
    [
      for (final r in ordered)
        [
          _typeLabel(r.type),
          r.name,
          r.total,
          (sumByType[r.type] ?? 0) > 0
              ? double.parse((r.total / sumByType[r.type]! * 100).toStringAsFixed(1))
              : 0,
        ],
    ],
    moneyColumns: const {2},
  );
}

ExportSheet _walletsSheet(List<WalletBalance> wallets) {
  return ExportSheet(
    'Ví',
    const ['Tên ví', 'Loại', 'Số dư', 'Hạn mức', 'Ghi chú'],
    [
      for (final b in wallets)
        [
          b.wallet.name,
          WalletTypes.label(b.wallet.type),
          b.balance,
          b.wallet.creditLimit,
          [
            if (b.wallet.isDefault) 'Mặc định',
            if (b.wallet.isArchived) 'Đã lưu trữ',
            if (b.wallet.isCredit) 'Số âm = đang nợ',
          ].join(', '),
        ],
    ],
    moneyColumns: const {2, 3},
  );
}

ExportSheet _depositsSheet(List<BankDeposit> deposits) {
  return ExportSheet(
    'Tiền gửi',
    const [
      'Ngân hàng', 'Số tiền gốc', 'Lãi suất (%/năm)', 'Ngày gửi', 'Ngày đáo hạn',
      'Trạng thái', 'Lãi dự kiến', 'Lãi thực nhận', 'Ghi chú',
    ],
    [
      for (final d in deposits)
        [
          d.bank?.name ?? '',
          d.amount,
          d.interestRate,
          formatDateFromString(d.startDate),
          formatDateFromString(d.dueDate),
          d.status == 'closed' ? 'Đã tất toán' : 'Đang gửi',
          d.estimatedInterest,
          d.actualInterest,
          d.note ?? '',
        ],
    ],
    moneyColumns: const {1, 6, 7},
  );
}

ExportSheet _loansSheet(List<Loan> loans) {
  return ExportSheet(
    'Vay nợ',
    const [
      'Chiều', 'Đối tượng', 'Số tiền gốc', 'Đã trả/thu', 'Còn lại', 'Lãi suất (%/năm)',
      'Ngày vay', 'Hạn trả', 'Trạng thái', 'Ghi chú',
    ],
    [
      for (final l in loans)
        [
          l.isBorrow ? 'Đi vay' : 'Cho vay',
          l.borrower?.name ?? '',
          l.amount,
          l.totalPaid,
          l.remaining < 0 ? 0 : l.remaining,
          l.interestRate,
          formatDateFromString(l.loanDate),
          formatDateFromString(l.expectedReturnDate),
          _loanStatus(l.status),
          l.note ?? '',
        ],
    ],
    moneyColumns: const {2, 3, 4},
  );
}

// ── CSV ──────────────────────────────────────────────────────────────────────

/// Escape một ô CSV (RFC 4180): bọc ngoặc kép nếu có `,` `"` hoặc xuống dòng; nhân đôi `"`.
String csvEscape(String value) {
  if (value.contains(RegExp(r'[,"\r\n]'))) {
    return '"${value.replaceAll('"', '""')}"';
  }
  return value;
}

String _cellText(Object? v) {
  if (v == null) return '';
  if (v is num) {
    return v == v.roundToDouble() ? v.round().toString() : v.toString();
  }
  final s = v.toString();
  // Chữ do người dùng nhập bắt đầu bằng = + - @ bị Excel hiểu là công thức → thêm dấu '.
  return RegExp(r'^[=+\-@]').hasMatch(s) ? "'$s" : s;
}

/// CSV UTF-8 có BOM (`﻿`) để Excel đọc đúng tiếng Việt; dòng kết thúc `\r\n`.
String sheetToCsv(ExportSheet sheet) {
  final lines = <String>[
    sheet.headers.map(csvEscape).join(','),
    for (final row in sheet.rows) row.map((c) => csvEscape(_cellText(c))).join(','),
  ];
  return '﻿${lines.join('\r\n')}\r\n';
}
