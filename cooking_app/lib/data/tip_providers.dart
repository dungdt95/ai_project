import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/tip.dart';
import 'tip_service.dart';

/// Test override để không phụ thuộc rootBundle.
final tipAssetLoaderProvider = Provider<Future<String> Function()>(
  (ref) =>
      () => rootBundle.loadString(TipService.assetPath),
);

final tipServiceProvider = Provider<TipService>(
  (ref) => TipService(loadAsset: ref.watch(tipAssetLoaderProvider)),
);

final tipContentProvider = FutureProvider<TipContent>(
  (ref) => ref.watch(tipServiceProvider).content(),
);
