import 'dart:convert';

import '../models/tip.dart';
import '../models/tip_validator.dart';

/// Nạp nội dung mẹo bếp từ asset (offline), kiểm tra bằng [TipContentValidator].
class TipService {
  TipService({required this.loadAsset});

  static const String assetPath = 'assets/data/tips_vi.json';

  final Future<String> Function() loadAsset;

  TipContent? _cached;

  /// Nạp 1 lần; lỗi → ném [TipFormatException] (không cache lỗi).
  Future<TipContent> content() async {
    final cached = _cached;
    if (cached != null) return cached;
    final Object? decoded;
    try {
      decoded = jsonDecode(await loadAsset());
    } on FormatException {
      throw const TipFormatException('tips', 'File mẹo bếp bị hỏng.');
    }
    final loaded = TipContentValidator.parse(decoded);
    _cached = loaded;
    return loaded;
  }
}
