import 'dart:typed_data';

import 'package:appraisal_app/core/image/image_picker_service.dart';
import 'package:appraisal_app/core/image/image_processor.dart';
import 'package:appraisal_app/data/item_repository.dart';
import 'package:appraisal_app/data/onboarding_repository.dart';
import 'package:appraisal_app/models/check.dart';
import 'package:appraisal_app/models/check_photo.dart';
import 'package:appraisal_app/models/image_quality.dart';
import 'package:appraisal_app/models/item.dart';
import 'package:flutter_test/flutter_test.dart';

/// Repository giả trong bộ nhớ: future hoàn tất ngay nên dùng được trong testWidgets.
class FakeItemRepository extends Fake implements ItemRepository {
  final Map<String, Item> items = {};
  final Map<String, Check> checks = {};
  final Map<String, List<CheckPhoto>> photos = {};
  final List<String> createdCategories = [];
  final List<String> deleted = [];
  final List<ItemFilter> listCalls = [];
  Map<String, Object?>? lastContext;
  final List<String> recheckCalls = [];
  final List<String> deletedChecks = [];
  final List<({String itemId, int? price, String? currency})> purchases = [];
  Object? deleteCheckError;
  Object? listError;
  var _n = 0;

  @override
  Future<({Item item, Check check})> createDraft(String categoryId) async {
    createdCategories.add(categoryId);
    final id = ++_n;
    final item = Item(
      id: 'item$id',
      title: '',
      categoryId: categoryId,
      notes: '',
      tags: const [],
      isFavorite: false,
      searchText: '',
      createdAt: 1,
      updatedAt: 1,
    );
    final check = Check(
      id: 'check$id',
      itemId: item.id,
      state: CheckState.draft,
      contextAnswers: const {},
      createdAt: 1,
      updatedAt: 1,
    );
    items[item.id] = item;
    checks[check.id] = check;
    return (item: item, check: check);
  }

  @override
  Future<Item?> getItem(String itemId) async => items[itemId];

  @override
  Future<Check?> getCheck(String checkId) async => checks[checkId];

  @override
  Future<List<CheckPhoto>> photosOfCheck(String checkId) async =>
      List.of(photos[checkId] ?? const []);

  @override
  Future<List<Check>> checksOfItem(String itemId) async => [
    for (final c in checks.values)
      if (c.itemId == itemId) c,
  ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  @override
  Future<List<CheckPhoto>> photosOfItem(String itemId) async => [
    for (final c in checks.values)
      if (c.itemId == itemId) ...?photos[c.id],
  ];

  @override
  Future<Check> startRecheck(String itemId) async {
    recheckCalls.add(itemId);
    final check = Check(
      id: 'recheck${recheckCalls.length}',
      itemId: itemId,
      state: CheckState.draft,
      contextAnswers: const {},
      createdAt: 99,
      updatedAt: 99,
    );
    checks[check.id] = check;
    return check;
  }

  @override
  Future<void> deleteCheck(String checkId) async {
    final error = deleteCheckError;
    if (error != null) throw error;
    deletedChecks.add(checkId);
    checks.remove(checkId);
  }

  @override
  Future<void> updateInfo(
    String itemId, {
    required String title,
    String notes = '',
    List<String> tags = const [],
  }) async {}

  @override
  Future<void> setPurchase(
    String itemId, {
    int? price,
    String? currency,
  }) async {
    purchases.add((itemId: itemId, price: price, currency: currency));
  }

  @override
  Future<void> updateContext(
    String checkId,
    Map<String, Object?> answers,
  ) async {
    lastContext = Map.of(answers);
  }

  @override
  Future<CheckPhoto> addPhoto({
    required String checkId,
    String? slotId,
    required Uint8List jpegBytes,
    required int width,
    required int height,
    required ImageQuality quality,
  }) async {
    final list = photos.putIfAbsent(checkId, () => []);
    final photo = CheckPhoto(
      id: 'photo${list.length + 1}${slotId ?? 'x'}',
      checkId: checkId,
      slotId: slotId,
      fileName: 'f${list.length}.jpg',
      width: width,
      height: height,
      quality: quality,
      sortOrder: list.length,
      createdAt: 1,
    );
    list.add(photo);
    return photo;
  }

  @override
  Future<void> removePhoto(String photoId) async {
    for (final list in photos.values) {
      list.removeWhere((p) => p.id == photoId);
    }
  }

  @override
  Future<List<ItemSummary>> listItems([
    ItemFilter filter = const ItemFilter(),
  ]) async {
    listCalls.add(filter);
    final error = listError;
    if (error != null) throw error;
    return [
      for (final item in items.values)
        if (filter.categoryId == null || item.categoryId == filter.categoryId)
          ItemSummary(
            item: item,
            latestCheck: checks.values
                .where((c) => c.itemId == item.id)
                .firstOrNull,
          ),
    ];
  }

  @override
  Future<void> deleteItem(String itemId) async {
    deleted.add(itemId);
    items.remove(itemId);
    checks.removeWhere((_, c) => c.itemId == itemId);
  }

  @override
  Future<void> setFavorite(String itemId, bool value) async {}
}

class FakeImagePickerService implements ImagePickerService {
  final List<PickSource> calls = [];
  Uint8List? result = Uint8List.fromList([1, 2, 3]);

  @override
  Future<Uint8List?> pick(PickSource source) async {
    calls.add(source);
    return result;
  }
}

class FakeImageProcessor extends ImageProcessor {
  FakeImageProcessor({this.quality = ImageQuality.unknown});

  final ImageQuality quality;

  @override
  Future<ProcessedPhoto> processPickedPhoto(Uint8List raw) async =>
      ProcessedPhoto(bytes: raw, width: 800, height: 600, quality: quality);
}

class FakeOnboardingRepository extends Fake implements OnboardingRepository {
  FakeOnboardingRepository({this.accepted = false});

  bool accepted;

  @override
  bool get isAccepted => accepted;

  @override
  Future<void> accept() async => accepted = true;
}
