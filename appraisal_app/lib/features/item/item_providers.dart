import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/price_service.dart';
import '../../data/providers.dart';
import '../../models/ai_validators.dart';
import '../../models/analysis_result.dart';
import '../../models/category.dart';
import '../../models/check.dart';
import '../../models/check_photo.dart';
import '../../models/identify_result.dart';
import '../../models/item.dart';
import '../../models/json_reader.dart';
import '../../models/price_estimate.dart';
import '../../models/timeline.dart';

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
    this.price,
    this.wantsPrice = false,
    this.checks = const [],
    this.allPhotos = const [],
    this.timeline = const [],
    this.pendingCheck,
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

  /// Ước giá đã lưu của lượt đang xem (null = chưa có hoặc lưu không đọc được).
  final PriceEstimate? price;

  /// Lượt đang xem có bật "ước giá" (quần áo) nên phải hiện thẻ Giá.
  final bool wantsPrice;

  /// Mọi lượt kiểm tra (cũ → mới), mọi ảnh và dòng thời gian của hồ sơ.
  final List<Check> checks;
  final List<CheckPhoto> allPhotos;
  final List<TimelineEntry> timeline;

  /// Lượt "kiểm tra lại" đang dở (nháp / lỗi) nếu có.
  final Check? pendingCheck;

  /// Đang xem lượt mới nhất của hồ sơ (mặc định).
  bool get isViewingLatest => check == null || check?.id == item.latestCheckId;

  CheckPhoto? photoById(String? id) {
    if (id == null) return null;
    for (final p in photos) {
      if (p.id == id) return p;
    }
    return null;
  }
}

/// Lượt kiểm tra đang được chọn xem ở màn Hồ sơ; null = mới nhất (PLAN §4.8).
class SelectedCheckNotifier extends Notifier<String?> {
  SelectedCheckNotifier(this.itemId);

  final String itemId;

  @override
  String? build() => null;

  void select(String? checkId) => state = checkId;
}

final selectedCheckProvider = NotifierProvider.autoDispose
    .family<SelectedCheckNotifier, String?, String>(SelectedCheckNotifier.new);

/// Hồ sơ đang trong thao tác "Kiểm tra lại" (tạo nháp + đang ở màn Chụp): chặn bấm đúp.
/// Nằm trong ProviderScope (không phải biến static) nên không rò giữa các test/phiên.
class RecheckBusyNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  /// true nếu giành được quyền; false nếu hồ sơ này đang bận.
  bool acquire(String itemId) {
    if (state.contains(itemId)) return false;
    state = {...state, itemId};
    return true;
  }

  void release(String itemId) => state = {...state}..remove(itemId);
}

final recheckBusyProvider = NotifierProvider<RecheckBusyNotifier, Set<String>>(
  RecheckBusyNotifier.new,
);

/// Key là `itemId` (String) nên có value-equality.
final itemDetailProvider = FutureProvider.autoDispose
    .family<ItemDetail, String>((ref, itemId) async {
      final repo = ref.watch(itemRepositoryProvider);
      final catalogFuture = ref.watch(categoryCatalogProvider.future);
      final selectedId = ref.watch(selectedCheckProvider(itemId));
      final item = await repo.getItem(itemId);
      if (item == null) {
        throw const DataFormatException(
          'Không tìm thấy hồ sơ này. Có thể hồ sơ đã bị xoá.',
        );
      }
      final catalog = await catalogFuture;
      final checks = await repo.checksOfItem(itemId);
      final allPhotos = await repo.photosOfItem(itemId);
      Check? byId(String? id) {
        if (id == null) return null;
        for (final c in checks) {
          if (c.id == id) return c;
        }
        return null;
      }

      final check =
          byId(selectedId) ?? byId(item.latestCheckId) ?? checks.lastOrNull;
      final photos = check == null
          ? const <CheckPhoto>[]
          : [
              for (final p in allPhotos)
                if (p.checkId == check.id) p,
            ];
      final pending = checks
          .where((c) => c.state != CheckState.done)
          .lastOrNull;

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
      final category = catalog.byId(item.categoryId);
      PriceEstimate? price;
      final priceJson = check?.priceJson;
      if (priceJson != null) {
        try {
          price = PriceEstimate.fromJson(priceJson);
        } on DataFormatException {
          price = null; // lưu hỏng: hiện thẻ "Không ước giá được" để thử lại
        }
      }
      return ItemDetail(
        item: item,
        category: category,
        check: check,
        photos: photos,
        identify: identify,
        result: result,
        policyNotes: check?.policyNotes ?? const [],
        resultError: error,
        price: price,
        wantsPrice:
            check != null &&
            check.state == CheckState.done &&
            category != null &&
            PriceService.appliesTo(category, check.contextAnswers),
        checks: checks,
        allPhotos: allPhotos,
        timeline: buildTimeline(checks),
        pendingCheck: pending,
      );
    }, retry: noAutoRetry);
