import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../data/report_content.dart';
import '../../data/report_service.dart';
import 'pdf_printer.dart';

final pdfPrinterProvider = Provider<PdfPrinter>(
  (ref) => const PluginPdfPrinter(),
);

/// Các lượt đã xong của hồ sơ (mới nhất trước) để chọn lượt xuất.
final reportOptionsProvider = FutureProvider.autoDispose
    .family<List<ReportCheckOption>, String>(
      (ref, itemId) => ref.watch(reportServiceProvider).doneChecks(itemId),
      retry: noAutoRetry,
    );

/// PDF đã dựng của một lượt.
class ReportPdf {
  const ReportPdf({required this.bytes, required this.content});

  final Uint8List bytes;
  final ReportContent content;
}

/// Key là record (itemId, checkId) nên có value-equality.
final reportPdfProvider = FutureProvider.autoDispose
    .family<ReportPdf, (String, String)>((ref, key) async {
      final service = ref.watch(reportServiceProvider);
      final content = await service.buildContent(key.$1, checkId: key.$2);
      final bytes = await service.generatePdf(content);
      return ReportPdf(bytes: bytes, content: content);
    }, retry: noAutoRetry);
