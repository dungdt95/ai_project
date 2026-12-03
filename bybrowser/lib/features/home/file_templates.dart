import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../excel_editor/xlsx/xlsx_model.dart';

/// Tạo nội dung mẫu tối thiểu hợp lệ cho các loại file khi người dùng chọn
/// "Tạo file mới" hoặc xuất CSV sang `.xlsx`.
class FileTemplates {
  FileTemplates._();

  static Uint8List blankText() => Uint8List.fromList(utf8.encode(''));

  static Uint8List blankMarkdown(String title) =>
      Uint8List.fromList(utf8.encode('# $title\n\n'));

  static Uint8List blankCsv() =>
      Uint8List.fromList(utf8.encode('Cột 1,Cột 2,Cột 3\n,,\n'));

  /// Tạo file `.xlsx` tối thiểu hợp lệ (1 sheet trống).
  static Uint8List blankXlsx({String sheetName = 'Sheet1'}) {
    final ws = Worksheet(name: sheetName, path: 'xl/worksheets/sheet1.xml', originalXml: '');
    return xlsxFromWorksheet(ws);
  }

  /// Xuất một [Worksheet] (ví dụ từ CSV) thành file `.xlsx` hợp lệ hoàn chỉnh.
  static Uint8List xlsxFromWorksheet(Worksheet ws) {
    final safeName = _escapeXml(ws.name.isEmpty ? 'Sheet1' : ws.name);
    final sheetDataBuf = StringBuffer('<sheetData>');
    final rowKeys = ws.cells.keys.toList()..sort();
    for (final r in rowKeys) {
      final rowMap = ws.cells[r]!;
      if (rowMap.isEmpty) continue;
      final colKeys = rowMap.keys.toList()..sort();
      sheetDataBuf.write('<row r="${r + 1}">');
      for (final c in colKeys) {
        final cell = rowMap[c]!;
        if (cell.isEmpty) continue;
        final ref = cellRef(r, c);
        if (cell.type == CellType.number && cell.raw != null) {
          sheetDataBuf.write('<c r="$ref"><v>${_escapeXml(cell.raw!)}</v></c>');
        } else if (cell.type == CellType.bool && cell.raw != null) {
          sheetDataBuf.write('<c r="$ref" t="b"><v>${cell.raw == '1' ? '1' : '0'}</v></c>');
        } else {
          final text = _escapeXml(cell.raw ?? '');
          sheetDataBuf.write(
            '<c r="$ref" t="inlineStr"><is><t xml:space="preserve">$text</t></is></c>',
          );
        }
      }
      sheetDataBuf.write('</row>');
    }
    sheetDataBuf.write('</sheetData>');

    final sheetXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '${sheetDataBuf.toString()}'
        '</worksheet>';

    final workbookXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<sheets><sheet name="$safeName" sheetId="1" r:id="rId1"/></sheets>'
        '</workbook>';

    const workbookRels =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
        '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
        '</Relationships>';

    const rootRels =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
        '</Relationships>';

    const stylesXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<fonts count="1"><font><sz val="11"/><name val="Calibri"/></font></fonts>'
        '<fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills>'
        '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
        '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
        '<cellXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/></cellXfs>'
        '</styleSheet>';

    const contentTypes =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
        '</Types>';

    return _zipParts({
      '[Content_Types].xml': contentTypes,
      '_rels/.rels': rootRels,
      'xl/workbook.xml': workbookXml,
      'xl/_rels/workbook.xml.rels': workbookRels,
      'xl/worksheets/sheet1.xml': sheetXml,
      'xl/styles.xml': stylesXml,
    });
  }

  /// Tạo file `.docx` tối thiểu hợp lệ (1 đoạn trống).
  static Uint8List blankDocx() {
    const contentTypes =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
        '<Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>'
        '</Types>';

    const rootRels =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
        '</Relationships>';

    const docRels =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
        '</Relationships>';

    const documentXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
        '<w:body><w:p/><w:sectPr/></w:body>'
        '</w:document>';

    const stylesXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
        '<w:style w:type="paragraph" w:default="1" w:styleId="Normal">'
        '<w:name w:val="Normal"/>'
        '</w:style>'
        '</w:styles>';

    return _zipParts({
      '[Content_Types].xml': contentTypes,
      '_rels/.rels': rootRels,
      'word/_rels/document.xml.rels': docRels,
      'word/document.xml': documentXml,
      'word/styles.xml': stylesXml,
    });
  }

  static Uint8List _zipParts(Map<String, String> parts) {
    final archive = Archive();
    for (final entry in parts.entries) {
      final bytes = utf8.encode(entry.value);
      archive.addFile(ArchiveFile(entry.key, bytes.length, bytes));
    }
    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  static String _escapeXml(String s) =>
      XmlText(s).toXmlString().replaceAll('"', '&quot;');
}
