import 'dart:convert';

import 'image_quality.dart';
import 'item.dart';
import 'json_reader.dart';

/// Một ảnh của lượt kiểm tra; [slotId] null = "ảnh khác" do người dùng thêm.
class CheckPhoto {
  const CheckPhoto({
    required this.id,
    required this.checkId,
    this.slotId,
    required this.fileName,
    required this.width,
    required this.height,
    required this.quality,
    required this.sortOrder,
    required this.createdAt,
  });

  factory CheckPhoto.fromJson(Object? raw) {
    final r = JsonReader.of(raw, 'ảnh');
    return CheckPhoto(
      id: r.nonEmptyString('id'),
      checkId: r.nonEmptyString('check_id'),
      slotId: r.optString('slot_id'),
      fileName: r.nonEmptyString('file_name'),
      width: r.integer('width'),
      height: r.integer('height'),
      quality: r.json['quality_json'] == null
          ? ImageQuality.unknown
          : ImageQuality.fromJson(r.json['quality_json']),
      sortOrder: r.integer('sort_order'),
      createdAt: r.integer('created_at'),
    );
  }

  factory CheckPhoto.fromRow(Map<String, Object?> row) {
    return CheckPhoto.fromJson({
      ...row,
      'quality_json': decodeJsonColumn(row['quality_json'], 'quality_json'),
    });
  }

  final String id;
  final String checkId;
  final String? slotId;
  final String fileName;
  final int width;
  final int height;
  final ImageQuality quality;
  final int sortOrder;
  final int createdAt;

  Map<String, Object?> toJson() => {
    'id': id,
    'check_id': checkId,
    'slot_id': slotId,
    'file_name': fileName,
    'width': width,
    'height': height,
    'quality_json': quality.toJson(),
    'sort_order': sortOrder,
    'created_at': createdAt,
  };

  Map<String, Object?> toRow() => {
    ...toJson(),
    'quality_json': jsonEncode(quality.toJson()),
  };
}
