import 'package:flutter/foundation.dart';

import '../editor/document_editor.dart';
import 'xlsx/formula_shift.dart';
import 'xlsx/number_format.dart';
import 'xlsx/xlsx_model.dart';
import 'xlsx/xlsx_writer.dart';

/// Vị trí ô đang chọn.
class CellPos {
  const CellPos(this.row, this.col);
  final int row;
  final int col;

  @override
  bool operator ==(Object other) =>
      other is CellPos && other.row == row && other.col == col;

  @override
  int get hashCode => Object.hash(row, col);
}

sealed class _UndoEntry {
  _UndoEntry(this.sheetIndex);

  /// Sheet đang mở lúc thao tác (để quay lại đúng sheet khi undo).
  final int sheetIndex;
}

class _CellEditEntry extends _UndoEntry {
  _CellEditEntry(
    super.sheetIndex, {
    required this.row,
    required this.col,
    required this.oldCell,
    required this.newCell,
  });

  final int row;
  final int col;
  final XlsxCell? oldCell;
  final XlsxCell? newCell;
}

class _SheetSnapshotEntry extends _UndoEntry {
  _SheetSnapshotEntry(super.sheetIndex, this.snapshots);

  /// Bản chụp của các sheet bị ảnh hưởng (chỉ số sheet → snapshot).
  final Map<int, Worksheet> snapshots;
}

/// Trạng thái sửa bảng tính: workbook, sheet đang mở, ô đang chọn, undo/redo.
class ExcelController extends DocumentEditorController {
  ExcelController(this.workbook);

  final Workbook workbook;
  int _sheetIndex = 0;
  CellPos _selected = const CellPos(0, 0);
  final List<_UndoEntry> _undo = [];
  final List<_UndoEntry> _redo = [];
  static const _maxUndo = 30;

  /// Chỉ số trong [_undo] khớp với bản đã lưu gần nhất (null nếu nhánh đã bị
  /// ghi đè hoặc bị đẩy khỏi lịch sử).
  int? _savedUndoIndex = 0;

  bool _hasPendingInput = false;
  int _revision = 0;

  /// Callback do UI (ExcelEditorPage) đăng ký để đẩy nội dung thanh công thức
  /// đang gõ dở vào ô hiện tại khi [commitPending] được gọi.
  VoidCallback? onCommitPending;

  /// Tăng mỗi khi cấu trúc/nội dung đổi ngoài thao tác gõ ở ô đang chọn
  /// (chèn/xóa dòng cột, undo/redo, đổi sheet) để UI nạp lại thanh công thức.
  int mutation = 0;

  int get revision => _revision;
  Worksheet get sheet => workbook.sheets[_sheetIndex];
  int get sheetIndex => _sheetIndex;
  XlsxStyles get styles => workbook.styles;
  CellPos get selected => _selected;
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  @override
  bool get isDirty => _savedUndoIndex != _undo.length;

  @override
  bool get hasPendingChanges => isDirty || _hasPendingInput;

  @override
  void commitPending() => onCommitPending?.call();

  void setPendingInput(bool value) {
    if (_hasPendingInput == value) return;
    _hasPendingInput = value;
    notifyListeners();
  }

  void _notifyModelChanged() {
    _revision++;
    notifyListeners();
  }

  @override
  String get saveMime =>
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

  @override
  Future<Uint8List> encode() => compute(XlsxWriter.write, workbook);

  @override
  void markSaved() {
    _hasPendingInput = false;
    _savedUndoIndex = _undo.length;
    for (final s in workbook.sheets) {
      s.unsaved = false;
    }
    _notifyModelChanged();
  }

  void selectSheet(int i) {
    if (i == _sheetIndex || i < 0 || i >= workbook.sheets.length) return;
    commitPending();
    _hasPendingInput = false;
    _sheetIndex = i;
    _selected = const CellPos(0, 0);
    mutation++;
    _notifyModelChanged();
  }

  void select(int row, int col) {
    // Chọn vào vùng gộp → chọn ô góc trên trái.
    final m = sheet.mergeAt(row, col);
    final pos = m == null ? CellPos(row, col) : CellPos(m.r1, m.c1);
    if (pos == _selected) return;
    _selected = pos;
    _notifyModelChanged();
  }

  /// Chuỗi để đưa vào thanh công thức khi chọn ô.
  String inputFor(int row, int col) {
    final cell = sheet.cellAt(row, col);
    if (cell == null) return '';
    if (cell.formula != null) return '=${cell.formula}';
    return switch (cell.type) {
      CellType.empty => '',
      CellType.text => cell.raw ?? '',
      CellType.number => cell.raw ?? '',
      CellType.bool => (cell.raw == '1' || cell.raw == 'true') ? 'TRUE' : 'FALSE',
      CellType.error => cell.raw ?? '',
    };
  }

  String displayFor(int row, int col) {
    final cell = sheet.cellAt(row, col);
    return cell == null ? '' : XlsxNumberFormat.display(cell, styles);
  }

  /// Ghi giá trị người dùng nhập vào ô. Trả về false nếu không có gì đổi.
  bool setCellInput(int row, int col, String input) {
    if (inputFor(row, col) == input) {
      if (_hasPendingInput) {
        _hasPendingInput = false;
        notifyListeners();
      }
      return false;
    }
    _hasPendingInput = false;
    final oldCell = sheet.cellAt(row, col)?.copy();
    final cell = sheet.ensureCell(row, col);
    applyInput(cell, input);
    final newCell = cell.copy();
    _pushEntry(_CellEditEntry(
      _sheetIndex,
      row: row,
      col: col,
      oldCell: oldCell,
      newCell: newCell,
    ));
    _markChanged();
    return true;
  }

  /// Chuyển chuỗi người dùng nhập thành giá trị ô (số, bool, công thức, text).
  /// Lớp con có thể override (CSV giữ nguyên chuỗi).
  void applyInput(XlsxCell cell, String input) {
    cell.sharedIndex = null;
    cell.formula = null;
    final s = input.trim();
    if (s.isEmpty) {
      cell.type = CellType.empty;
      cell.raw = null;
    } else if (s.startsWith('=') && s.length > 1) {
      // Công thức: không tính được trong app, Excel sẽ tính khi mở.
      cell.formula = s.substring(1);
      cell.type = CellType.empty;
      cell.raw = null;
    } else if (s.toUpperCase() == 'TRUE' || s.toUpperCase() == 'FALSE') {
      cell.type = CellType.bool;
      cell.raw = s.toUpperCase() == 'TRUE' ? '1' : '0';
    } else if (_looksNumeric(s)) {
      cell.type = CellType.number;
      cell.raw = _normalizeNumber(s);
    } else {
      cell.type = CellType.text;
      cell.raw = input;
    }
  }

  /// Ô được căn phải khi không có căn lề riêng (mặc định như Excel: số, bool).
  bool alignRight(XlsxCell cell) =>
      cell.type == CellType.number || cell.type == CellType.bool;

  /// Xóa lịch sử undo/redo và đưa về ô A1 (sau khi nạp lại nội dung sheet).
  void resetHistory() {
    _undo.clear();
    _redo.clear();
    _hasPendingInput = false;
    _savedUndoIndex = 0;
    for (final s in workbook.sheets) {
      s.unsaved = false;
    }
    _selected = const CellPos(0, 0);
    mutation++;
    _notifyModelChanged();
  }

  static final _numRe = RegExp(r'^[+-]?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?$');

  static bool _looksNumeric(String s) => _numRe.hasMatch(s);

  static String _normalizeNumber(String s) {
    final v = double.parse(s);
    if (v == v.roundToDouble() && v.abs() < 1e15) return v.toInt().toString();
    return v.toString();
  }

  void insertRow(int at) {
    commitPending();
    _pushSnapshotAll();
    sheet.insertRow(at);
    _shiftFormulas(rows: true, insert: true, at: at);
    mutation++;
    _markChanged();
  }

  void deleteRow(int at) {
    commitPending();
    _pushSnapshotAll();
    sheet.deleteRow(at);
    _shiftFormulas(rows: true, insert: false, at: at);
    mutation++;
    if (_selected.row > 0 && _selected.row > sheet.maxRow) {
      _selected = CellPos(_selected.row - 1, _selected.col);
    }
    _markChanged();
  }

  void insertColumn(int at) {
    commitPending();
    _pushSnapshotAll();
    sheet.insertColumn(at);
    _shiftFormulas(rows: false, insert: true, at: at);
    mutation++;
    _markChanged();
  }

  void deleteColumn(int at) {
    commitPending();
    _pushSnapshotAll();
    sheet.deleteColumn(at);
    _shiftFormulas(rows: false, insert: false, at: at);
    mutation++;
    if (_selected.col > 0 && _selected.col > sheet.maxCol) {
      _selected = CellPos(_selected.row, _selected.col - 1);
    }
    _markChanged();
  }

  /// Thêm một sheet trống mới vào cuối workbook và chuyển sang sheet đó.
  void addSheet(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    commitPending();
    var idx = workbook.sheets.length + 1;
    var path = 'xl/worksheets/sheet$idx.xml';
    final used = workbook.sheets.map((s) => s.path).toSet();
    while (used.contains(path)) {
      idx++;
      path = 'xl/worksheets/sheet$idx.xml';
    }
    const emptyXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<dimension ref="A1"/><sheetData/></worksheet>';
    final ws = Worksheet(name: trimmed, path: path, originalXml: emptyXml)
      ..dirty = true
      ..unsaved = true;
    workbook.sheets.add(ws);
    workbook.sheetsChanged = true;
    _sheetIndex = workbook.sheets.length - 1;
    _selected = const CellPos(0, 0);
    _savedUndoIndex = -1;
    mutation++;
    _notifyModelChanged();
  }

  /// Đổi tên sheet tại chỉ số [index].
  void renameSheet(int index, String newName) {
    final trimmed = newName.trim();
    if (trimmed.isEmpty || index < 0 || index >= workbook.sheets.length) return;
    if (workbook.sheets[index].name == trimmed) return;
    commitPending();
    workbook.sheets[index]
      ..name = trimmed
      ..unsaved = true;
    workbook.sheetsChanged = true;
    _savedUndoIndex = -1;
    mutation++;
    _notifyModelChanged();
  }

  /// Xóa sheet tại chỉ số [index] (chỉ khi workbook còn > 1 sheet).
  bool deleteSheet(int index) {
    if (workbook.sheets.length <= 1 ||
        index < 0 ||
        index >= workbook.sheets.length) {
      return false;
    }
    commitPending();
    workbook.sheets.removeAt(index);
    workbook.sheetsChanged = true;
    if (_sheetIndex >= workbook.sheets.length) {
      _sheetIndex = workbook.sheets.length - 1;
    }
    _selected = const CellPos(0, 0);
    _undo.clear();
    _redo.clear();
    _savedUndoIndex = -1;
    mutation++;
    _notifyModelChanged();
    return true;
  }

  void undo() => _step(_undo, _redo, isUndo: true);

  void redo() => _step(_redo, _undo, isUndo: false);

  /// Lấy mục cuối của [from], đẩy thao tác nghịch đảo vào [to], rồi khôi phục.
  void _step(List<_UndoEntry> from, List<_UndoEntry> to, {required bool isUndo}) {
    if (from.isEmpty) return;
    final entry = from.removeLast();
    switch (entry) {
      case _CellEditEntry():
        final ws = workbook.sheets[entry.sheetIndex];
        final cell = isUndo ? entry.oldCell : entry.newCell;
        ws.setCell(entry.row, entry.col, cell?.copy());
        ws.dirty = true;
        to.add(entry);
      case _SheetSnapshotEntry():
        to.add(_SheetSnapshotEntry(_sheetIndex, {
          for (final i in entry.snapshots.keys) i: workbook.sheets[i].snapshot(),
        }));
        for (final s in entry.snapshots.entries) {
          workbook.sheets[s.key].restore(s.value);
        }
    }
    _hasPendingInput = false;
    _sheetIndex = entry.sheetIndex;
    _recomputeUnsaved(fallbackSheetIndex: entry.sheetIndex);
    mutation++;
    _notifyModelChanged();
  }

  void _recomputeUnsaved({required int fallbackSheetIndex}) {
    final saved = _savedUndoIndex;
    if (saved == null) {
      workbook.sheets[fallbackSheetIndex].unsaved = true;
      return;
    }
    for (final s in workbook.sheets) {
      s.unsaved = false;
    }
    if (_undo.length > saved) {
      for (var i = saved; i < _undo.length; i++) {
        _markEntryUnsaved(_undo[i]);
      }
    } else if (_undo.length < saved) {
      final stepsIntoRedo = saved - _undo.length;
      for (var k = 0; k < stepsIntoRedo && k < _redo.length; k++) {
        _markEntryUnsaved(_redo[_redo.length - 1 - k]);
      }
    }
  }

  void _markEntryUnsaved(_UndoEntry entry) {
    switch (entry) {
      case _CellEditEntry():
        workbook.sheets[entry.sheetIndex].unsaved = true;
      case _SheetSnapshotEntry():
        for (final i in entry.snapshots.keys) {
          workbook.sheets[i].unsaved = true;
        }
    }
  }

  /// Cập nhật tham chiếu trong công thức của MỌI sheet trỏ tới sheet hiện tại.
  void _shiftFormulas({required bool rows, required bool insert, required int at}) {
    final target = sheet.name;
    for (final ws in workbook.sheets) {
      var changed = false;
      for (final row in ws.cells.values) {
        for (final cell in row.values) {
          final f = cell.formula;
          if (f == null) continue;
          final nf = FormulaShift.shift(f,
              ownSheet: ws.name, targetSheet: target, rows: rows, insert: insert, at: at);
          if (nf != f) {
            cell.formula = nf;
            changed = true;
          }
        }
      }
      if (changed) {
        ws.dirty = true;
        ws.unsaved = true;
      }
    }
  }

  /// Tìm ô kế tiếp (theo hàng) có nội dung chứa [query], bắt đầu sau ô đang
  /// chọn; quay vòng về đầu. Trả về null nếu không có.
  CellPos? findNext(String query, {bool backward = false}) {
    final q = query.toLowerCase();
    if (q.isEmpty) return null;
    final positions = <CellPos>[];
    final rows = sheet.cells.keys.toList()..sort();
    for (final r in rows) {
      final cols = sheet.cells[r]!.keys.toList()..sort();
      for (final c in cols) {
        final cell = sheet.cells[r]![c]!;
        if (cell.isEmpty) continue;
        final hay = '${XlsxNumberFormat.display(cell, styles)}\n${cell.raw ?? ''}\n${cell.formula ?? ''}'
            .toLowerCase();
        if (hay.contains(q)) positions.add(CellPos(r, c));
      }
    }
    if (positions.isEmpty) return null;
    int cmp(CellPos a, CellPos b) =>
        a.row != b.row ? a.row.compareTo(b.row) : a.col.compareTo(b.col);
    if (!backward) {
      for (final p in positions) {
        if (cmp(p, _selected) > 0) return p;
      }
      return positions.first;
    }
    for (final p in positions.reversed) {
      if (cmp(p, _selected) < 0) return p;
    }
    return positions.last;
  }

  void _pushSnapshotAll() {
    _pushEntry(_SheetSnapshotEntry(_sheetIndex, {
      for (var i = 0; i < workbook.sheets.length; i++)
        i: workbook.sheets[i].snapshot(),
    }));
  }

  void _pushEntry(_UndoEntry entry) {
    if (_savedUndoIndex != null && _savedUndoIndex! > _undo.length) {
      _savedUndoIndex = null;
    }
    _undo.add(entry);
    if (_undo.length > _maxUndo) {
      _undo.removeAt(0);
      if (_savedUndoIndex != null) {
        _savedUndoIndex = _savedUndoIndex == 0 ? null : _savedUndoIndex! - 1;
      }
    }
    _redo.clear();
  }

  void _markChanged() {
    sheet.dirty = true;
    sheet.unsaved = true;
    _notifyModelChanged();
  }
}
