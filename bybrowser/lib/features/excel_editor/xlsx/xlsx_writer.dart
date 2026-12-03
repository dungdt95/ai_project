import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'xlsx_model.dart';

/// Ghi lại .xlsx theo cách "vá tại chỗ": chỉ thay `<sheetData>` (và `<cols>`,
/// `<mergeCells>`, `<dimension>` khi cần) trong XML gốc của các sheet đã sửa.
/// Mọi part khác của zip (styles, chart, drawing, định nghĩa tên…) được giữ
/// nguyên từng byte, nên định dạng không bị mất.
class XlsxWriter {
  XlsxWriter._();

  static Uint8List write(Workbook wb) {
    final parts = Map<String, List<int>>.of(wb.parts);
    var anyDirty = wb.sheetsChanged;
    for (final ws in wb.sheets) {
      if (!ws.dirty) continue;
      anyDirty = true;
      parts[ws.path] = utf8.encode(rewriteSheetXml(ws));
    }
    if (wb.sheetsChanged) {
      _rewriteWorkbookStructure(wb, parts);
    }
    if (anyDirty) {
      _dropCalcChain(parts);
      _forceFullCalc(parts);
    }
    final archive = Archive();
    for (final e in parts.entries) {
      archive.add(ArchiveFile.bytes(e.key, e.value));
    }
    return ZipEncoder().encodeBytes(archive);
  }

  /// Cập nhật `xl/workbook.xml`, `xl/_rels/workbook.xml.rels` và `[Content_Types].xml`
  /// khi người dùng thêm / đổi tên / xóa sheet.
  static void _rewriteWorkbookStructure(
    Workbook wb,
    Map<String, List<int>> parts,
  ) {
    final activePaths = wb.sheets.map((s) => s.path).toSet();
    // Xóa các worksheet part không còn trong danh sách sheet.
    parts.removeWhere(
      (k, _) => k.startsWith('xl/worksheets/sheet') && k.endsWith('.xml') && !activePaths.contains(k),
    );

    // Đọc rels hiện có để giữ nguyên các rel khác (styles, sharedStrings, theme...).
    final relsRaw = parts['xl/_rels/workbook.xml.rels'];
    var relsXml = relsRaw == null
        ? '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"></Relationships>'
        : utf8.decode(relsRaw, allowMalformed: true);
    // Loại bỏ mọi Relationship worksheet cũ rồi ghi lại theo danh sách mới.
    relsXml = relsXml.replaceAll(
      RegExp(
        r'<Relationship\b[^>]*Type="[^"]*relationships/worksheet"[^>]*/>',
      ),
      '',
    );
    var maxId = 0;
    for (final m in RegExp(r'Id="rId(\d+)"').allMatches(relsXml)) {
      final n = int.tryParse(m.group(1)!) ?? 0;
      if (n > maxId) maxId = n;
    }

    final sheetRelEntries = StringBuffer();
    final sheetXmlEntries = StringBuffer();
    final ctRaw = parts['[Content_Types].xml'];
    var ctXml = ctRaw == null ? null : utf8.decode(ctRaw, allowMalformed: true);

    for (var i = 0; i < wb.sheets.length; i++) {
      final ws = wb.sheets[i];
      final rid = 'rId${++maxId}';
      final target = ws.path.startsWith('xl/') ? ws.path.substring(3) : ws.path;
      sheetRelEntries.write(
        '<Relationship Id="$rid" '
        'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" '
        'Target="${_esc(target)}"/>',
      );
      sheetXmlEntries.write(
        '<sheet name="${_esc(ws.name)}" sheetId="${i + 1}" r:id="$rid"/>',
      );
      if (ctXml != null) {
        final partName = '/${ws.path}';
        if (!ctXml.contains('PartName="$partName"')) {
          ctXml = ctXml.replaceFirst(
            '</Types>',
            '<Override PartName="$partName" '
            'ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/></Types>',
          );
        }
      }
    }

    relsXml = relsXml.replaceFirst(
      '</Relationships>',
      '${sheetRelEntries.toString()}</Relationships>',
    );
    parts['xl/_rels/workbook.xml.rels'] = utf8.encode(relsXml);
    if (ctXml != null) {
      parts['[Content_Types].xml'] = utf8.encode(ctXml);
    }

    final wbRaw = parts['xl/workbook.xml'];
    if (wbRaw != null) {
      var wbXml = utf8.decode(wbRaw, allowMalformed: true);
      wbXml = wbXml.replaceFirst(
        RegExp(r'<sheets\b[^>]*>[\s\S]*?</sheets>|<sheets\b[^>]*/>'),
        '<sheets>${sheetXmlEntries.toString()}</sheets>',
      );
      parts['xl/workbook.xml'] = utf8.encode(wbXml);
    }
  }

  // ------------------------------------------------------------- sheet xml

  static String rewriteSheetXml(Worksheet ws) {
    var xml = ws.originalXml;

    // 1. sheetData
    final sheetData = _buildSheetData(ws);
    final sdSelf = RegExp(r'<sheetData\b[^>]*/>');
    final sdFull = RegExp(r'<sheetData\b[^>]*>[\s\S]*?</sheetData>');
    if (sdFull.hasMatch(xml)) {
      xml = xml.replaceFirst(sdFull, sheetData);
    } else if (sdSelf.hasMatch(xml)) {
      xml = xml.replaceFirst(sdSelf, sheetData);
    } else {
      throw StateError('Sheet "${ws.name}" không có <sheetData>');
    }

    // 2. dimension
    final dim = ws.maxRow < 0 ? 'A1' : 'A1:${cellRef(ws.maxRow, ws.maxCol)}';
    xml = xml.replaceFirst(RegExp(r'<dimension\b[^>]*/>'), '<dimension ref="$dim"/>');

    if (ws.structureChanged) {
      // 3. cols (đứng trước sheetData)
      final colsRe = RegExp(r'<cols\b[^>]*>[\s\S]*?</cols>|<cols\b[^>]*/>');
      final colsXml = _buildCols(ws);
      if (colsRe.hasMatch(xml)) {
        xml = xml.replaceFirst(colsRe, colsXml);
      } else if (colsXml.isNotEmpty) {
        final i = xml.indexOf('<sheetData');
        xml = xml.substring(0, i) + colsXml + xml.substring(i);
      }

      // 4. mergeCells (đứng sau sheetData và vài phần tử tùy chọn)
      final mergeRe = RegExp(r'<mergeCells\b[^>]*>[\s\S]*?</mergeCells>|<mergeCells\b[^>]*/>');
      final mergeXml = _buildMerges(ws);
      if (mergeRe.hasMatch(xml)) {
        xml = xml.replaceFirst(mergeRe, mergeXml);
      } else if (mergeXml.isNotEmpty) {
        final i = _mergeInsertIndex(xml);
        xml = xml.substring(0, i) + mergeXml + xml.substring(i);
      }
    }
    return xml;
  }

  /// Vị trí chèn `<mergeCells>`: sau `</sheetData>` và sau các phần tử
  /// (nếu có) mà schema quy định đứng trước mergeCells.
  static int _mergeInsertIndex(String xml) {
    var idx = _endOfElement(xml, 'sheetData', 0);
    const before = [
      'sheetCalcPr', 'sheetProtection', 'protectedRanges', 'scenarios',
      'autoFilter', 'sortState', 'dataConsolidate', 'customSheetViews',
    ];
    for (final name in before) {
      final start = xml.indexOf('<$name', idx);
      if (start >= 0) idx = _endOfElement(xml, name, start);
    }
    return idx;
  }

  /// Chỉ số ngay sau thẻ đóng của phần tử [name] bắt đầu tìm từ [from].
  static int _endOfElement(String xml, String name, int from) {
    final start = xml.indexOf('<$name', from);
    if (start < 0) return from;
    final gt = xml.indexOf('>', start);
    if (gt > 0 && xml[gt - 1] == '/') return gt + 1;
    final close = xml.indexOf('</$name>', gt);
    return close < 0 ? gt + 1 : close + name.length + 3;
  }

  static String _buildSheetData(Worksheet ws) {
    final sb = StringBuffer('<sheetData>');
    final rows = ws.cells.keys.toSet()..addAll(ws.rowAttrs.keys);
    final sortedRows = rows.toList()..sort();
    for (final r in sortedRows) {
      final cells = ws.cells[r];
      final attrs = ws.rowAttrs[r];
      final cellXml = StringBuffer();
      if (cells != null) {
        final cols = cells.keys.toList()..sort();
        for (final c in cols) {
          _writeCell(cellXml, r, c, cells[c]!);
        }
      }
      if (cellXml.isEmpty && (attrs == null || attrs.isEmpty)) continue;
      sb.write('<row r="${r + 1}"');
      attrs?.forEach((k, v) => sb.write(' $k="${_esc(v)}"'));
      if (cellXml.isEmpty) {
        sb.write('/>');
      } else {
        sb..write('>')..write(cellXml)..write('</row>');
      }
    }
    sb.write('</sheetData>');
    return sb.toString();
  }

  static void _writeCell(StringBuffer sb, int r, int c, XlsxCell cell) {
    final style = cell.styleIndex == null ? '' : ' s="${cell.styleIndex}"';
    final ref = cellRef(r, c);
    if (cell.formula != null) {
      final t = switch (cell.type) {
        CellType.text => ' t="str"',
        CellType.bool => ' t="b"',
        CellType.error => ' t="e"',
        _ => '',
      };
      sb.write('<c r="$ref"$style$t><f>${_esc(cell.formula!)}</f>');
      if (cell.type != CellType.empty && cell.raw != null) {
        sb.write('<v>${_esc(cell.raw!)}</v>');
      }
      sb.write('</c>');
      return;
    }
    switch (cell.type) {
      case CellType.empty:
        if (cell.styleIndex != null) sb.write('<c r="$ref"$style/>');
      case CellType.text:
        if (cell.sharedIndex != null) {
          sb.write('<c r="$ref"$style t="s"><v>${cell.sharedIndex}</v></c>');
        } else {
          sb.write('<c r="$ref"$style t="inlineStr"><is><t xml:space="preserve">'
              '${_esc(cell.raw ?? '')}</t></is></c>');
        }
      case CellType.number:
        sb.write('<c r="$ref"$style><v>${_esc(cell.raw ?? '0')}</v></c>');
      case CellType.bool:
        sb.write('<c r="$ref"$style t="b"><v>${cell.raw == '1' || cell.raw == 'true' ? 1 : 0}</v></c>');
      case CellType.error:
        sb.write('<c r="$ref"$style t="e"><v>${_esc(cell.raw ?? '#N/A')}</v></c>');
    }
  }

  static String _buildCols(Worksheet ws) {
    if (ws.cols.isEmpty) return '';
    final sb = StringBuffer('<cols>');
    for (final s in ws.cols) {
      if (s.max < s.min) continue;
      sb.write('<col min="${s.min + 1}" max="${s.max + 1}"');
      s.attrs.forEach((k, v) => sb.write(' $k="${_esc(v)}"'));
      sb.write('/>');
    }
    sb.write('</cols>');
    return sb.toString();
  }

  static String _buildMerges(Worksheet ws) {
    final valid = ws.merges.where((m) => m.r2 > m.r1 || m.c2 > m.c1).toList();
    if (valid.isEmpty) return '';
    final sb = StringBuffer('<mergeCells count="${valid.length}">');
    for (final m in valid) {
      sb.write('<mergeCell ref="${m.toRef()}"/>');
    }
    sb.write('</mergeCells>');
    return sb.toString();
  }

  static String _esc(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

  // ------------------------------------------------------------ workbook

  /// calcChain.xml liệt kê các ô công thức; nếu lệch với sheetData Excel sẽ
  /// báo "repair". Bỏ nó đi, Excel tự tạo lại khi mở.
  static void _dropCalcChain(Map<String, List<int>> parts) {
    if (!parts.containsKey('xl/calcChain.xml')) return;
    parts.remove('xl/calcChain.xml');
    _patchText(parts, 'xl/_rels/workbook.xml.rels', (s) =>
        s.replaceAll(RegExp(r'<Relationship\b[^>]*Target="[^"]*calcChain\.xml"[^>]*/>'), ''));
    _patchText(parts, '[Content_Types].xml', (s) =>
        s.replaceAll(RegExp(r'<Override\b[^>]*PartName="/xl/calcChain\.xml"[^>]*/>'), ''));
  }

  /// Yêu cầu Excel tính lại toàn bộ công thức khi mở (vì app không tính).
  static void _forceFullCalc(Map<String, List<int>> parts) {
    _patchText(parts, 'xl/workbook.xml', (s) {
      final calcPr = RegExp(r'<calcPr\b[^>]*/>');
      final m = calcPr.firstMatch(s);
      if (m != null) {
        var tag = m.group(0)!;
        tag = tag.contains('fullCalcOnLoad=')
            ? tag.replaceFirst(RegExp(r'fullCalcOnLoad="[^"]*"'), 'fullCalcOnLoad="1"')
            : tag.replaceFirst('/>', ' fullCalcOnLoad="1"/>');
        return s.replaceRange(m.start, m.end, tag);
      }
      for (final anchor in ['</definedNames>', '</externalReferences>', '</sheets>']) {
        final i = s.indexOf(anchor);
        if (i >= 0) {
          final at = i + anchor.length;
          return '${s.substring(0, at)}<calcPr fullCalcOnLoad="1"/>${s.substring(at)}';
        }
      }
      return s;
    });
  }

  static void _patchText(
      Map<String, List<int>> parts, String path, String Function(String) f) {
    final b = parts[path];
    if (b == null) return;
    parts[path] = utf8.encode(f(utf8.decode(b, allowMalformed: true)));
  }
}
