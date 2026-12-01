import 'dart:convert';

import 'meter_ocr_service.dart';

/// Một ảnh đã chụp nhưng chưa quét AI (mất mạng / AI quá tải).
/// [roomId] null = ảnh chụp hàng loạt chưa biết phòng (khớp theo nhãn khi quét).
class PendingScan {
  final String id;
  final String imagePath; // tương đối, dưới media/pending/
  final int? roomId;
  final MeterType meterType;
  final int month;
  final int year;
  final DateTime createdAt;

  const PendingScan({
    required this.id,
    required this.imagePath,
    required this.roomId,
    required this.meterType,
    required this.month,
    required this.year,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'image_path': imagePath,
        'room_id': roomId,
        'meter_type': meterType.name,
        'month': month,
        'year': year,
        'created_at': createdAt.toIso8601String(),
      };

  static PendingScan? fromJson(Object? j) {
    if (j is! Map) return null;
    try {
      return PendingScan(
        id: j['id'] as String,
        imagePath: j['image_path'] as String,
        roomId: (j['room_id'] as num?)?.toInt(),
        meterType: MeterType.values.byName(j['meter_type'] as String),
        month: (j['month'] as num).toInt(),
        year: (j['year'] as num).toInt(),
        createdAt: DateTime.parse(j['created_at'] as String),
      );
    } catch (_) {
      return null;
    }
  }
}

/// Hàng đợi lưu dạng JSON trong bảng `settings` (khóa `ai_pending_scans`).
/// Chọn settings thay vì bảng riêng: danh sách nhỏ, không cần truy vấn/join,
/// không đổi schema v4 và tự đi theo file DB khi backup/restore.
class PendingScanQueue {
  static const String settingsKey = 'ai_pending_scans';

  final Future<String?> Function() _read;
  final Future<void> Function(String) _write;

  PendingScanQueue({
    required Future<String?> Function() read,
    required Future<void> Function(String) write,
  })  : _read = read,
        _write = write;

  Future<List<PendingScan>> all() async {
    final raw = await _read();
    if (raw == null || raw.isEmpty) return [];
    try {
      return (jsonDecode(raw) as List)
          .map(PendingScan.fromJson)
          .whereType<PendingScan>()
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<List<PendingScan>> forMonth(int month, int year) async =>
      (await all()).where((p) => p.month == month && p.year == year).toList();

  Future<void> add(PendingScan item) async {
    final list = await all();
    list.add(item);
    await _save(list);
  }

  Future<void> remove(String id) async {
    final list = await all();
    list.removeWhere((p) => p.id == id);
    await _save(list);
  }

  Future<void> _save(List<PendingScan> list) =>
      _write(jsonEncode(list.map((e) => e.toJson()).toList()));
}
