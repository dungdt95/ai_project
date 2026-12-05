import 'dart:convert';

import 'json_reader.dart';

/// Hồ sơ: một cái cây / con vật / món đồ (PLAN §3.1).
class Item {
  const Item({
    required this.id,
    required this.title,
    required this.categoryId,
    required this.notes,
    required this.tags,
    required this.isFavorite,
    this.purchasePrice,
    this.purchaseCurrency,
    this.latestCheckId,
    this.statusLabel,
    required this.searchText,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Item.fromJson(Object? raw) {
    final r = JsonReader.of(raw, 'hồ sơ');
    return Item(
      id: r.nonEmptyString('id'),
      title: r.optString('title') ?? '',
      categoryId: r.nonEmptyString('category_id'),
      notes: r.optString('notes') ?? '',
      tags: r.stringList('tags'),
      isFavorite: r.boolean('is_favorite', orElse: false),
      purchasePrice: r.optInt('purchase_price'),
      purchaseCurrency: r.optString('purchase_currency'),
      latestCheckId: r.optString('latest_check_id'),
      statusLabel: r.optString('status_label'),
      searchText: r.optString('search_text') ?? '',
      createdAt: r.integer('created_at'),
      updatedAt: r.integer('updated_at'),
    );
  }

  /// Từ một dòng SQLite (tags là chuỗi JSON, is_favorite là 0/1).
  factory Item.fromRow(Map<String, Object?> row) {
    return Item.fromJson({
      ...row,
      'tags': decodeJsonColumn(row['tags'], 'tags') ?? const <String>[],
      'is_favorite': row['is_favorite'] == 1 || row['is_favorite'] == true,
    });
  }

  final String id;
  final String title;
  final String categoryId;
  final String notes;
  final List<String> tags;
  final bool isFavorite;
  final int? purchasePrice;
  final String? purchaseCurrency;
  final String? latestCheckId;
  final String? statusLabel;
  final String searchText;
  final int createdAt;
  final int updatedAt;

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'category_id': categoryId,
    'notes': notes,
    'tags': tags,
    'is_favorite': isFavorite,
    'purchase_price': purchasePrice,
    'purchase_currency': purchaseCurrency,
    'latest_check_id': latestCheckId,
    'status_label': statusLabel,
    'search_text': searchText,
    'created_at': createdAt,
    'updated_at': updatedAt,
  };

  Map<String, Object?> toRow() => {
    ...toJson(),
    'tags': jsonEncode(tags),
    'is_favorite': isFavorite ? 1 : 0,
  };
}

/// Giải mã cột JSON (chuỗi) của SQLite; null/rỗng → null, hỏng → [DataFormatException].
Object? decodeJsonColumn(Object? value, String column) {
  if (value == null) return null;
  if (value is! String) return value;
  if (value.isEmpty) return null;
  try {
    return jsonDecode(value);
  } on FormatException {
    throw DataFormatException('Cột "$column" chứa dữ liệu JSON hỏng.');
  }
}
