import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

/// Xem trước và in/lưu PDF. Bọc `printing` để widget test không nạp plugin.
abstract class PdfPrinter {
  /// Khung xem trước PDF (cuộn, thu phóng).
  Widget preview(Uint8List bytes, String fileName);

  /// Mở hộp thoại in của hệ thống (có "Lưu thành PDF").
  Future<void> printPdf(Uint8List bytes, String fileName);
}

class PluginPdfPrinter implements PdfPrinter {
  const PluginPdfPrinter();

  @override
  Widget preview(Uint8List bytes, String fileName) => PdfPreview(
    build: (_) async => bytes,
    pdfFileName: fileName,
    allowPrinting: false,
    allowSharing: false,
    canChangePageFormat: false,
    canChangeOrientation: false,
    canDebug: false,
    useActions: false,
    maxPageWidth: 700,
  );

  @override
  Future<void> printPdf(Uint8List bytes, String fileName) async {
    await Printing.layoutPdf(onLayout: (_) async => bytes, name: fileName);
  }
}
