import 'dart:convert';
import 'dart:io';
import 'package:excel/excel.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../data/models/transaction_filter.dart';
import '../data/repositories/deposit_repository.dart';
import '../data/repositories/loan_repository.dart';
import '../data/repositories/transaction_repository.dart';
import '../data/repositories/wallet_repository.dart';
import 'export_tables.dart';

enum ExportFormat { xlsx, csv }

const _xlsxMime = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

/// Tạo file .xlsx (mỗi [ExportSheet] một sheet) từ bảng đã dựng. Thuần, test được.
List<int> encodeXlsx(List<ExportSheet> sheets) {
  final excel = Excel.createExcel();
  // Sheet mặc định của gói excel: đổi tên thành sheet đầu thay vì để thừa sheet trống.
  excel.rename(excel.getDefaultSheet() ?? 'Sheet1', sheets.first.name);
  final headerStyle = CellStyle(bold: true, backgroundColorHex: ExcelColor.fromHexString('#E0E0E0'));
  final moneyStyle = CellStyle(numberFormat: NumFormat.standard_3);

  for (final s in sheets) {
    final sheet = excel[s.name];
    sheet.appendRow([for (final h in s.headers) TextCellValue(h)]);
    for (var c = 0; c < s.headers.length; c++) {
      sheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0)).cellStyle = headerStyle;
      sheet.setColumnWidth(c, s.headers[c].length < 12 ? 14 : s.headers[c].length + 4.0);
    }
    for (var r = 0; r < s.rows.length; r++) {
      sheet.appendRow([
        for (final v in s.rows[r])
          switch (v) {
            null => null,
            num n => DoubleCellValue(n.toDouble()),
            _ => TextCellValue(v.toString()),
          },
      ]);
      for (final c in s.moneyColumns) {
        sheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r + 1)).cellStyle = moneyStyle;
      }
    }
  }
  final bytes = excel.encode();
  if (bytes == null) throw StateError('Không tạo được file Excel');
  return bytes;
}

/// Đọc dữ liệu qua repository, dựng bảng, ghi file và mở bảng chia sẻ.
class ExportService {
  final _txRepo = TransactionRepository();
  final _walletRepo = WalletRepository();
  final _depositRepo = DepositRepository();
  final _loanRepo = LoanRepository();

  Future<ExportInput> load(ExportRange range) async {
    final txs = await _txRepo.getAll(TransactionFilter(startDate: range.start, endDate: range.end));
    final totals = <CategoryTotalRow>[];
    for (final type in const ['expense', 'income']) {
      final rows = await _txRepo.getCategoryTotals(type, range.queryStart, range.queryEnd);
      for (final r in rows) {
        totals.add(CategoryTotalRow(type, r['name'] as String, (r['total'] as num).toDouble()));
      }
    }
    return ExportInput(
      range: range,
      transactions: txs,
      categoryTotals: totals,
      wallets: await _walletRepo.balances(),
      deposits: await _depositRepo.getAll(),
      loans: await _loanRepo.getAll(),
    );
  }

  /// Xuất rồi chia sẻ. CSV: mỗi sheet một file, chia sẻ cùng lúc.
  Future<void> exportAndShare(ExportRange range, ExportFormat format, {DateTime? now}) async {
    final sheets = buildExportSheets(await load(range));
    final dir = await getTemporaryDirectory();
    final stamp = _stamp(now ?? DateTime.now());
    final files = <XFile>[];

    if (format == ExportFormat.xlsx) {
      final file = File('${dir.path}/quanlychitieu_$stamp.xlsx');
      await file.writeAsBytes(encodeXlsx(sheets), flush: true);
      files.add(XFile(file.path, mimeType: _xlsxMime));
    } else {
      for (var i = 0; i < sheets.length; i++) {
        final file = File('${dir.path}/quanlychitieu_${_csvNames[i]}_$stamp.csv');
        await file.writeAsBytes(utf8.encode(sheetToCsv(sheets[i])), flush: true);
        files.add(XFile(file.path, mimeType: 'text/csv'));
      }
    }
    await SharePlus.instance.share(
      ShareParams(files: files, text: 'Dữ liệu Quản lý Thu Chi (${range.label})'),
    );
  }

  static const _csvNames = ['giao_dich', 'tong_hop_danh_muc', 'vi', 'tien_gui', 'vay_no'];

  String _stamp(DateTime t) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${t.year}${two(t.month)}${two(t.day)}_${two(t.hour)}${two(t.minute)}';
  }
}
