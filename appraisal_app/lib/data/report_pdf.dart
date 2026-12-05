import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'report_content.dart';

const _ink = PdfColor.fromInt(0xFF1B1B1F);
const _muted = PdfColor.fromInt(0xFF5F6368);
const _accent = PdfColor.fromInt(0xFF1B6B3A);
const _dangerBg = PdfColor.fromInt(0xFFFDE8E8);
const _dangerLine = PdfColor.fromInt(0xFFB3261E);
const _cautionBg = PdfColor.fromInt(0xFFFFF1D6);
const _cautionLine = PdfColor.fromInt(0xFF9A5B00);
const _boxBg = PdfColor.fromInt(0xFFF1F3F4);

/// Vẽ [content] thành PDF A4. [regularFont]/[boldFont] là dữ liệu TTF có đủ dấu
/// tiếng Việt; [photoBytes] là ảnh JPEG đã thu nhỏ theo `photoId`.
/// Chỉ nhận kiểu gửi được qua isolate để chạy ngoài UI isolate.
Future<Uint8List> renderReportPdf(
  ReportContent content, {
  required ByteData regularFont,
  required ByteData boldFont,
  required Map<String, Uint8List> photoBytes,
}) async {
  final regular = pw.Font.ttf(regularFont);
  final bold = pw.Font.ttf(boldFont);
  final doc = pw.Document(
    title: '$reportDocTitle – ${content.title}',
    author: 'Giám Định AI',
    creator: 'Giám Định AI',
    theme: pw.ThemeData.withFont(base: regular, bold: bold),
  );
  pw.TextStyle style({
    double size = 10.5,
    bool strong = false,
    PdfColor? color,
  }) => pw.TextStyle(
    fontSize: size,
    fontWeight: strong ? pw.FontWeight.bold : pw.FontWeight.normal,
    color: color ?? _ink,
    lineSpacing: 2,
  );

  pw.Widget lineWidget(ReportLine l) {
    switch (l.kind) {
      case ReportLineKind.text:
        return pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 3),
          child: pw.Text(l.text, style: style()),
        );
      case ReportLineKind.emphasis:
        return pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 3),
          child: pw.Text(l.text, style: style(size: 12, strong: true)),
        );
      case ReportLineKind.subheading:
        return pw.Padding(
          padding: const pw.EdgeInsets.only(top: 4, bottom: 2),
          child: pw.Text(l.text, style: style(strong: true, color: _muted)),
        );
      case ReportLineKind.bullet:
        return pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 2, left: 4),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.SizedBox(width: 12, child: pw.Text('•', style: style())),
              pw.Expanded(child: pw.Text(l.text, style: style())),
            ],
          ),
        );
      case ReportLineKind.detail:
        return pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 2, left: 20),
          child: pw.Text(l.text, style: style(size: 9.5, color: _muted)),
        );
    }
  }

  pw.Widget banner(ReportBanner b) {
    final bg = b.danger ? _dangerBg : _cautionBg;
    final line = b.danger ? _dangerLine : _cautionLine;
    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 8),
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        color: bg,
        border: pw.Border.all(color: line, width: 1.2),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            '[!] ${b.title}',
            style: style(size: 12, strong: true, color: line),
          ),
          pw.SizedBox(height: 2),
          pw.Text(b.message, style: style()),
        ],
      ),
    );
  }

  const photoWidth = 163.0;
  const photoHeight = 122.0;
  pw.Widget photoTile(ReportPhotoRef p) {
    final bytes = photoBytes[p.photoId];
    final pw.Widget picture = bytes == null
        ? pw.Center(
            child: pw.Text('Không có ảnh', style: style(color: _muted)),
          )
        : pw.Image(pw.MemoryImage(bytes), fit: pw.BoxFit.cover);
    return pw.SizedBox(
      width: photoWidth,
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Container(
            width: photoWidth,
            height: photoHeight,
            color: _boxBg,
            child: picture,
          ),
          pw.SizedBox(height: 2),
          pw.Text(p.caption, style: style(size: 9, color: _muted)),
        ],
      ),
    );
  }

  pw.Widget sectionTitle(ReportSection s) {
    final color = switch (s.tone) {
      ReportTone.danger => _dangerLine,
      ReportTone.caution => _cautionLine,
      ReportTone.normal => _accent,
    };
    return pw.Container(
      width: double.infinity,
      margin: const pw.EdgeInsets.only(top: 10, bottom: 4),
      padding: const pw.EdgeInsets.only(bottom: 2),
      decoration: pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(color: color, width: 1)),
      ),
      child: pw.Text(
        s.title,
        style: style(size: 13, strong: true, color: color),
      ),
    );
  }

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(36, 36, 36, 40),
      footer: (ctx) => pw.Container(
        margin: const pw.EdgeInsets.only(top: 8),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Expanded(
              child: pw.Text(
                reportFooterText,
                style: style(size: 8.5, color: _muted),
              ),
            ),
            pw.Text(
              'Trang ${ctx.pageNumber}/${ctx.pagesCount}',
              style: style(size: 8.5, color: _muted),
            ),
          ],
        ),
      ),
      build: (ctx) => [
        pw.Text(reportDocTitle, style: style(size: 10, color: _muted)),
        pw.SizedBox(height: 2),
        pw.Text(content.title, style: style(size: 20, strong: true)),
        pw.SizedBox(height: 6),
        for (final b in content.banners) banner(b),
        for (final i in content.infoLines)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 2),
            child: pw.Text(i, style: style()),
          ),
        if (content.photos.isNotEmpty) ...[
          pw.SizedBox(height: 8),
          pw.Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (final p in content.photos) photoTile(p)],
          ),
        ],
        for (final s in content.sections) ...[
          sectionTitle(s),
          for (final l in s.lines) lineWidget(l),
        ],
        pw.SizedBox(height: 14),
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.all(8),
          decoration: const pw.BoxDecoration(
            color: _boxBg,
            borderRadius: pw.BorderRadius.all(pw.Radius.circular(4)),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text('Miễn trừ trách nhiệm', style: style(strong: true)),
              pw.SizedBox(height: 3),
              for (final d in content.disclaimer)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 2),
                  child: pw.Text(d, style: style(size: 9.5, color: _muted)),
                ),
            ],
          ),
        ),
        pw.SizedBox(height: 6),
        pw.Text(content.exportedAtText, style: style(size: 8.5, color: _muted)),
      ],
    ),
  );
  return doc.save();
}
