import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../core/image/image_resize.dart';
import '../core/utils/clock.dart';
import '../core/utils/isolate_utils.dart';
import '../models/check.dart';
import '../models/json_reader.dart';
import 'category_repository.dart';
import 'item_repository.dart';
import 'photo_store.dart';
import 'report_content.dart';
import 'report_pdf.dart';

const String _regularFontAsset = 'assets/fonts/NotoSans-Regular.ttf';
const String _boldFontAsset = 'assets/fonts/NotoSans-Bold.ttf';

/// Cạnh dài tối đa của ảnh nhúng vào PDF: ô ảnh chỉ ~6 cm nên 800 px là đủ nét
/// và giữ file nhỏ (mục tiêu < 10 MB).
const int reportPhotoMaxSide = 800;
const int _reportPhotoQuality = 75;

/// Thu nhỏ ảnh JPEG để nhúng vào PDF; ảnh không giải mã được → null (bị bỏ qua).
/// Hàm top-level để chạy trong isolate.
List<Uint8List?> shrinkPhotosForReport(List<Uint8List> inputs) {
  return [
    for (final bytes in inputs)
      () {
        try {
          final decoded = img.decodeImage(bytes);
          if (decoded == null) return null;
          final size = fitWithin(
            decoded.width,
            decoded.height,
            reportPhotoMaxSide,
          );
          final resized =
              size.width == decoded.width && size.height == decoded.height
              ? decoded
              : img.copyResize(
                  decoded,
                  width: size.width,
                  height: size.height,
                  interpolation: img.Interpolation.average,
                );
          return Uint8List.fromList(
            img.encodeJpg(resized, quality: _reportPhotoQuality),
          );
        } on Object {
          return null;
        }
      }(),
  ];
}

/// Dữ liệu thuần gửi sang isolate dựng PDF.
class _ReportJob {
  const _ReportJob({
    required this.content,
    required this.ids,
    required this.inputs,
    required this.regular,
    required this.bold,
  });

  final ReportContent content;
  final List<String> ids;
  final List<Uint8List> inputs;
  final ByteData regular;
  final ByteData bold;
}

Future<Uint8List> _renderJob(_ReportJob job) async {
  final shrunk = shrinkPhotosForReport(job.inputs);
  final small = <String, Uint8List>{};
  for (var i = 0; i < job.ids.length; i++) {
    final s = shrunk[i];
    if (s != null) small[job.ids[i]] = s;
  }
  return renderReportPdf(
    job.content,
    regularFont: job.regular,
    boldFont: job.bold,
    photoBytes: small,
  );
}

/// Lựa chọn lượt kiểm tra có kết quả để xuất báo cáo.
class ReportCheckOption {
  const ReportCheckOption({required this.checkId, required this.createdAt});

  final String checkId;
  final int createdAt;
}

/// Dựng nội dung + PDF báo cáo của một hồ sơ (PLAN §6 M4).
class ReportService {
  ReportService({
    required this.items,
    required this.photos,
    required this.categories,
    required this.clock,
    required this.loadAsset,
    required this.tempDir,
  });

  final ItemRepository items;
  final PhotoStore photos;
  final CategoryRepository categories;
  final Clock clock;

  /// Nạp asset (thường là `rootBundle.load`); font đóng gói sẵn, không tải qua mạng.
  final Future<ByteData> Function(String path) loadAsset;

  /// Các lượt đã xong của hồ sơ, mới nhất trước.
  Future<List<ReportCheckOption>> doneChecks(String itemId) async {
    final checks = await items.checksOfItem(itemId);
    return [
      for (final c in checks.reversed)
        if (c.state == CheckState.done)
          ReportCheckOption(checkId: c.id, createdAt: c.createdAt),
    ];
  }

  /// Nội dung báo cáo cho [checkId] (mặc định lượt đã xong mới nhất).
  Future<ReportContent> buildContent(String itemId, {String? checkId}) async {
    final item = await items.getItem(itemId);
    if (item == null) {
      throw const DataFormatException(
        'Không tìm thấy hồ sơ này. Có thể hồ sơ đã bị xoá.',
      );
    }
    final checks = await items.checksOfItem(itemId);
    Check? pick;
    if (checkId != null) {
      pick = checks.where((c) => c.id == checkId).firstOrNull;
    }
    pick ??= checks.where((c) => c.state == CheckState.done).lastOrNull;
    if (pick == null) {
      throw const DataFormatException(
        'Hồ sơ này chưa có lần kiểm tra nào để xuất báo cáo.',
      );
    }
    final chosen = pick;
    final catalog = await categories.load();
    final allPhotos = await items.photosOfItem(itemId);
    return composeReport(
      item: item,
      category: catalog.byId(item.categoryId),
      check: chosen,
      photos: [
        for (final p in allPhotos)
          if (p.checkId == chosen.id) p,
      ],
      allChecks: checks,
      exportedAt: clock.now(),
    );
  }

  /// Vẽ PDF; thu nhỏ ảnh và dựng file chạy trong isolate riêng.
  Future<Uint8List> generatePdf(ReportContent content) async {
    final raw = <String, Uint8List>{};
    for (final p in content.photos) {
      try {
        final file = await photos.fileFor(content.itemId, p.fileName);
        if (await file.exists()) raw[p.photoId] = await file.readAsBytes();
      } on Object {
        // Ảnh thiếu/không đọc được: PDF hiện ô "Không có ảnh".
      }
    }
    final regular = await loadAsset(_regularFontAsset);
    final bold = await loadAsset(_boldFontAsset);
    final ids = raw.keys.toList();
    final inputs = [for (final id in ids) raw[id] ?? Uint8List(0)];
    return runIsolated(
      _renderJob,
      _ReportJob(
        content: content,
        ids: ids,
        inputs: inputs,
        regular: regular,
        bold: bold,
      ),
    );
  }

  /// Thư mục tạm để ghi PDF trước khi chia sẻ.
  final Future<Directory> Function() tempDir;

  /// Tên file gợi ý khi chia sẻ/lưu, ví dụ `bao-cao-giamdinh-20261205.pdf`.
  String fileName() {
    final t = clock.now();
    String two(int n) => n.toString().padLeft(2, '0');
    return 'bao-cao-giamdinh-${t.year}${two(t.month)}${two(t.day)}.pdf';
  }

  /// Ghi PDF ra thư mục tạm để chia sẻ.
  Future<File> writeTemp(Uint8List bytes) async {
    final dir = await tempDir();
    await dir.create(recursive: true);
    final file = File('${dir.path}${Platform.pathSeparator}${fileName()}');
    return file.writeAsBytes(bytes, flush: true);
  }
}
