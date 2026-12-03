/// Giá dùng để ước tính tiền tiết kiệm (PLAN_PHASE3 §4.1). Thuần Dart.
class StatsSettings {
  const StatsSettings({
    this.outsideMealPrice = defaultOutsidePrice,
    this.homeMealPrice = defaultHomePrice,
  });

  static const int minPrice = 0;
  static const int maxPrice = 1000000;
  static const int defaultOutsidePrice = 40000;
  static const int defaultHomePrice = 20000;

  /// Giá một suất ăn ngoài (đồng).
  final int outsideMealPrice;

  /// Chi phí tự nấu một suất (đồng).
  final int homeMealPrice;

  /// Tiết kiệm mỗi suất; không bao giờ âm.
  int get savingPerServing {
    final d = outsideMealPrice - homeMealPrice;
    return d > 0 ? d : 0;
  }

  StatsSettings copyWith({int? outsideMealPrice, int? homeMealPrice}) =>
      StatsSettings(
        outsideMealPrice: _clamp(outsideMealPrice ?? this.outsideMealPrice),
        homeMealPrice: _clamp(homeMealPrice ?? this.homeMealPrice),
      );

  static int _clamp(int v) => v.clamp(minPrice, maxPrice);

  Map<String, Object?> toJson() => {
    'outsideMealPrice': outsideMealPrice,
    'homeMealPrice': homeMealPrice,
  };

  /// Dữ liệu hỏng/thiếu → mặc định; ngoài 0–1.000.000 thì kẹp lại.
  factory StatsSettings.fromJson(Object? json) {
    if (json is! Map) return const StatsSettings();
    int read(Object? v, int fallback) =>
        v is int ? _clamp(v) : (v is num ? _clamp(v.round()) : fallback);
    return StatsSettings(
      outsideMealPrice: read(json['outsideMealPrice'], defaultOutsidePrice),
      homeMealPrice: read(json['homeMealPrice'], defaultHomePrice),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is StatsSettings &&
      other.outsideMealPrice == outsideMealPrice &&
      other.homeMealPrice == homeMealPrice;

  @override
  int get hashCode => Object.hash(outsideMealPrice, homeMealPrice);
}
