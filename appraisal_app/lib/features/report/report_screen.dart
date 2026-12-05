import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../data/providers.dart';
import '../../data/report_service.dart';
import '../shared/error_view.dart';
import 'report_providers.dart';

/// Màn `/item/:itemId/report`: chọn lượt (mặc định lượt đang xem), xem trước PDF,
/// chia sẻ, lưu/in.
class ReportScreen extends ConsumerStatefulWidget {
  const ReportScreen({super.key, required this.itemId, this.initialCheckId});

  final String itemId;
  final String? initialCheckId;

  @override
  ConsumerState<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends ConsumerState<ReportScreen> {
  String? _selected;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _selected = widget.initialCheckId;
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _share(ReportPdf pdf) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final service = ref.read(reportServiceProvider);
      final file = await service.writeTemp(pdf.bytes);
      await ref
          .read(shareServiceProvider)
          .shareFile(
            path: file.path,
            mimeType: 'application/pdf',
            subject: 'Báo cáo Giám Định AI',
          );
    } on Object catch (e) {
      debugPrint('Lỗi chia sẻ báo cáo: ${e.runtimeType}');
      if (mounted) _snack('Không chia sẻ được báo cáo. Hãy thử lại.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _print(ReportPdf pdf) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(pdfPrinterProvider)
          .printPdf(pdf.bytes, ref.read(reportServiceProvider).fileName());
    } on Object catch (e) {
      debugPrint('Lỗi in/lưu báo cáo: ${e.runtimeType}');
      if (mounted) _snack('Không mở được hộp thoại in/lưu. Hãy thử lại.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final options = ref.watch(reportOptionsProvider(widget.itemId));
    return Scaffold(
      appBar: AppBar(title: const Text('Báo cáo PDF')),
      body: options.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorView(
          message: friendlyError(e, fallback: 'Không mở được báo cáo.'),
          onRetry: () => ref.invalidate(reportOptionsProvider(widget.itemId)),
        ),
        data: (list) {
          if (list.isEmpty) {
            return const _EmptyReport();
          }
          final effective = list.any((o) => o.checkId == _selected)
              ? _selected ?? list.first.checkId
              : list.first.checkId;
          return _ReportBody(
            itemId: widget.itemId,
            options: list,
            checkId: effective,
            busy: _busy,
            onSelect: (id) => setState(() => _selected = id),
            onShare: _share,
            onPrint: _print,
          );
        },
      ),
    );
  }
}

class _EmptyReport extends StatelessWidget {
  const _EmptyReport();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.picture_as_pdf_outlined, size: 48),
            SizedBox(height: 12),
            Text(
              'Hồ sơ này chưa có kết quả phân tích để xuất báo cáo.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _ReportBody extends ConsumerWidget {
  const _ReportBody({
    required this.itemId,
    required this.options,
    required this.checkId,
    required this.busy,
    required this.onSelect,
    required this.onShare,
    required this.onPrint,
  });

  final String itemId;
  final List<ReportCheckOption> options;
  final String checkId;
  final bool busy;
  final void Function(String checkId) onSelect;
  final Future<void> Function(ReportPdf pdf) onShare;
  final Future<void> Function(ReportPdf pdf) onPrint;

  String _label(ReportCheckOption o, bool latest) {
    final date = DateFormat('dd/MM/yyyy HH:mm')
        .format(DateTime.fromMillisecondsSinceEpoch(o.createdAt));
    return latest ? '$date (mới nhất)' : date;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pdf = ref.watch(reportPdfProvider((itemId, checkId)));
    final ready = pdf.value;
    return Column(
      children: [
        if (options.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: DropdownButtonFormField<String>(
              key: ValueKey('report_check_$checkId'),
              initialValue: checkId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Lần kiểm tra',
                border: OutlineInputBorder(),
              ),
              items: [
                for (var i = 0; i < options.length; i++)
                  DropdownMenuItem(
                    value: options[i].checkId,
                    child: Text(_label(options[i], i == 0)),
                  ),
              ],
              onChanged: (v) {
                if (v != null) onSelect(v);
              },
            ),
          ),
        Expanded(
          child: pdf.when(
            loading: () => const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 12),
                  Text('Đang tạo báo cáo…'),
                ],
              ),
            ),
            error: (e, _) => ErrorView(
              message: friendlyError(e, fallback: 'Không tạo được báo cáo.'),
              onRetry: () =>
                  ref.invalidate(reportPdfProvider((itemId, checkId))),
            ),
            data: (d) => ref
                .watch(pdfPrinterProvider)
                .preview(d.bytes, ref.read(reportServiceProvider).fileName()),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    key: const Key('report_share_button'),
                    onPressed: ready == null || busy
                        ? null
                        : () => onShare(ready),
                    icon: const Icon(Icons.share),
                    label: const Text('Chia sẻ'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('report_print_button'),
                    onPressed: ready == null || busy
                        ? null
                        : () => onPrint(ready),
                    icon: const Icon(Icons.print_outlined),
                    label: const Text('Lưu / In'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
