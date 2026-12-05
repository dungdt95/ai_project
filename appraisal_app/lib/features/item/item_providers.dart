import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../models/ai_validators.dart';
import '../../models/analysis_result.dart';
import '../../models/category.dart';
import '../../models/check.dart';
import '../../models/check_photo.dart';
import '../../models/identify_result.dart';
import '../../models/item.dart';
import '../../models/json_reader.dart';

/// Dữ liệu màn Kết quả / Hồ sơ: hồ sơ + lượt kiểm tra mới nhất + kết quả đã qua policy.
class ItemDetail {
  const ItemDetail({
    required this.item,
    required this.category,
    this.check,
    this.photos = const [],
    this.identify,
    this.result,
    this.policyNotes = const [],
    this.resultError,
  });

  final Item item;
  final Category? category;
  final Check? check;
  final List<CheckPhoto> photos;
  final IdentifyResult? identify;
  final AnalysisResult? result;
  final List<String> policyNotes;

  /// Kết quả đã lưu nhưng không đọc được.
  final String? resultError;

  CheckPhoto? photoById(String? id) {
    if (id == null) return null;
    for (final p in photos) {
      if (p.id == id) return p;
    }
    return null;
  }
}

/// Key là `itemId` (String) nên có value-equality.
final itemDetailProvider = FutureProvider.autoDispose
    .family<ItemDetail, String>((ref, itemId) async {
      final repo = ref.watch(itemRepositoryProvider);
      final catalogFuture = ref.watch(categoryCatalogProvider.future);
      final item = await repo.getItem(itemId);
      if (item == null) {
        throw const DataFormatException(
          'Không tìm thấy hồ sơ này. Có thể hồ sơ đã bị xoá.',
        );
      }
      final catalog = await catalogFuture;
      final checkId = item.latestCheckId;
      final check = checkId == null ? null : await repo.getCheck(checkId);
      final photos = check == null
          ? const <CheckPhoto>[]
          : await repo.photosOfCheck(check.id);

      IdentifyResult? identify;
      AnalysisResult? result;
      String? error;
      if (check != null && check.state == CheckState.done) {
        try {
          final identifyJson = check.identifyJson;
          if (identifyJson != null) {
            identify = parseIdentify(
              identifyJson,
              fallbackCategoryId: item.categoryId,
            );
          }
          final resultJson = check.resultJson;
          if (resultJson != null) result = parseAnalysis(resultJson);
        } on FormatException {
          error =
              'Kết quả đã lưu bị hỏng và không đọc được. Hãy phân tích lại.';
        }
      }
      return ItemDetail(
        item: item,
        category: catalog.byId(item.categoryId),
        check: check,
        photos: photos,
        identify: identify,
        result: result,
        policyNotes: check?.policyNotes ?? const [],
        resultError: error,
      );
    }, retry: noAutoRetry);
