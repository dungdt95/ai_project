import 'dart:convert';

import 'item.dart';
import 'json_reader.dart';

enum CheckState {
  draft,
  analyzing,
  done,
  failed;

  static CheckState parse(String name) {
    for (final s in values) {
      if (s.name == name) return s;
    }
    throw DataFormatException('Trạng thái lượt kiểm tra "$name" không hợp lệ.');
  }
}

/// Kiểm tra câu trả lời ngữ cảnh: choice/text → String, multi → danh sách chuỗi, bool → bool.
Map<String, Object?> validateContextAnswers(Object? raw) {
  if (raw == null) return const {};
  final r = JsonReader.of(raw, 'câu trả lời ngữ cảnh');
  final result = <String, Object?>{};
  for (final e in r.json.entries) {
    final v = e.value;
    if (v is String || v is bool) {
      result[e.key] = v;
    } else if (v is List && v.every((x) => x is String)) {
      result[e.key] = List<String>.unmodifiable(v.cast<String>());
    } else {
      throw DataFormatException(
        'Câu trả lời "${e.key}" có kiểu không hợp lệ (chỉ chuỗi, danh sách chuỗi hoặc đúng/sai).',
      );
    }
  }
  return Map.unmodifiable(result);
}

/// Một lượt kiểm tra: ảnh + ngữ cảnh + (M2) kết quả AI, gắn với hồ sơ.
class Check {
  const Check({
    required this.id,
    required this.itemId,
    required this.state,
    required this.contextAnswers,
    this.model,
    this.promptVersion,
    this.identifyJson,
    this.resultJson,
    this.priceJson,
    this.policyNotes,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Check.fromJson(Object? raw) {
    final r = JsonReader.of(raw, 'lượt kiểm tra');
    return Check(
      id: r.nonEmptyString('id'),
      itemId: r.nonEmptyString('item_id'),
      state: CheckState.parse(r.string('state')),
      contextAnswers: validateContextAnswers(r.json['context_json']),
      model: r.optString('model'),
      promptVersion: r.optString('prompt_version'),
      identifyJson: r.optMap('identify_json'),
      resultJson: r.optMap('result_json'),
      priceJson: r.optMap('price_json'),
      policyNotes: r.json['policy_notes'] == null
          ? null
          : r.stringList('policy_notes'),
      createdAt: r.integer('created_at'),
      updatedAt: r.integer('updated_at'),
    );
  }

  /// Từ một dòng SQLite (các cột *_json là chuỗi JSON).
  factory Check.fromRow(Map<String, Object?> row) {
    return Check.fromJson({
      ...row,
      for (final c in _jsonColumns) c: decodeJsonColumn(row[c], c),
    });
  }

  static const _jsonColumns = [
    'context_json',
    'identify_json',
    'result_json',
    'price_json',
    'policy_notes',
  ];

  final String id;
  final String itemId;
  final CheckState state;
  final Map<String, Object?> contextAnswers;
  final String? model;
  final String? promptVersion;
  final Map<String, Object?>? identifyJson;
  final Map<String, Object?>? resultJson;
  final Map<String, Object?>? priceJson;
  final List<String>? policyNotes;
  final int createdAt;
  final int updatedAt;

  bool get isDraftLike =>
      state == CheckState.draft ||
      state == CheckState.failed ||
      state == CheckState.analyzing;

  Map<String, Object?> toJson() => {
    'id': id,
    'item_id': itemId,
    'state': state.name,
    'context_json': contextAnswers,
    'model': model,
    'prompt_version': promptVersion,
    'identify_json': identifyJson,
    'result_json': resultJson,
    'price_json': priceJson,
    'policy_notes': policyNotes,
    'created_at': createdAt,
    'updated_at': updatedAt,
  };

  Map<String, Object?> toRow() {
    final json = toJson();
    return {
      for (final e in json.entries)
        e.key: _jsonColumns.contains(e.key) && e.value != null
            ? jsonEncode(e.value)
            : e.value,
    };
  }
}
