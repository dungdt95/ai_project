import 'dart:convert';

import '../core/utils/formatters.dart';
import '../core/utils/json_utils.dart';
import 'meeting_status.dart';
import 'meeting_summary.dart';

/// Mô hình dữ liệu cuộc họp lưu cục bộ trong SQLite.
class Meeting {
  const Meeting({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.durationMs,
    this.audioPath,
    this.detectedLanguages = const [],
    this.tags = const [],
    this.status = MeetingStatus.recorded,
    this.summary,
    this.isStarred = false,
    this.errorMessage,
  });

  final String id;
  final String title;
  final DateTime createdAt;
  final int durationMs;
  final String? audioPath;
  final List<String> detectedLanguages;
  final List<String> tags;
  final MeetingStatus status;
  final MeetingSummary? summary;
  final bool isStarred;
  final String? errorMessage;

  Meeting copyWith({
    String? id,
    String? title,
    DateTime? createdAt,
    int? durationMs,
    String? audioPath,
    bool clearAudioPath = false,
    List<String>? detectedLanguages,
    List<String>? tags,
    MeetingStatus? status,
    MeetingSummary? summary,
    bool clearSummary = false,
    bool? isStarred,
    String? errorMessage,
    bool clearErrorMessage = false,
  }) {
    return Meeting(
      id: id ?? this.id,
      title: title ?? this.title,
      createdAt: createdAt ?? this.createdAt,
      durationMs: durationMs ?? this.durationMs,
      audioPath: clearAudioPath ? null : (audioPath ?? this.audioPath),
      detectedLanguages: detectedLanguages ?? this.detectedLanguages,
      tags: tags ?? this.tags,
      status: status ?? this.status,
      summary: clearSummary ? null : (summary ?? this.summary),
      isStarred: isStarred ?? this.isStarred,
      errorMessage:
          clearErrorMessage ? null : (errorMessage ?? this.errorMessage),
    );
  }

  factory Meeting.fromJson(Map<String, dynamic> json) {
    final id = (json['id'] ?? '').toString();
    final createdRaw = json['createdAt'] ?? json['created_at'];
    DateTime createdAt;
    if (createdRaw is int) {
      createdAt = DateTime.fromMillisecondsSinceEpoch(createdRaw);
    } else if (createdRaw is String) {
      createdAt = DateTime.tryParse(createdRaw) ?? DateTime.now();
    } else {
      createdAt = DateTime.now();
    }

    MeetingSummary? summary;
    final rawSummary = json['summary'];
    if (rawSummary is Map) {
      summary = MeetingSummary.fromJson(
        Map<String, dynamic>.from(rawSummary),
        fallbackMeetingId: id,
      );
    }

    final langs = JsonUtils.stringList(
      json['detectedLanguages'] ?? json['detected_languages'],
    ).map(AppFormatters.normalizeLangCode).toSet().toList();

    return Meeting(
      id: id,
      title: JsonUtils.nullableString(json['title']) ?? 'Cuộc họp mới',
      createdAt: createdAt,
      durationMs: JsonUtils.parseInt(json['durationMs'] ?? json['duration_ms']),
      audioPath: JsonUtils.nullableString(json['audioPath'] ?? json['audio_path']),
      detectedLanguages: langs,
      tags: JsonUtils.stringList(json['tags']),
      status: MeetingStatus.fromDbValue(json['status']?.toString()),
      summary: summary,
      isStarred: JsonUtils.parseBool(json['isStarred'] ?? json['is_starred']),
      errorMessage: JsonUtils.nullableString(
        json['errorMessage'] ?? json['error_message'],
      ),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'createdAt': createdAt.toIso8601String(),
        'durationMs': durationMs,
        'audioPath': audioPath,
        'detectedLanguages': detectedLanguages,
        'tags': tags,
        'status': status.dbValue,
        'summary': summary?.toJson(),
        'isStarred': isStarred,
        'errorMessage': errorMessage,
      };

  factory Meeting.fromMap(Map<String, dynamic> map) {
    final id = map['id'] as String;
    List<String> decodeStringList(dynamic raw) {
      if (raw is! String || raw.trim().isEmpty) return const [];
      try {
        final decoded = jsonDecode(raw);
        return JsonUtils.stringList(decoded);
      } catch (_) {
        return const [];
      }
    }

    MeetingSummary? summary;
    final summaryRaw = map['summary_json'] as String?;
    if (summaryRaw != null && summaryRaw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(summaryRaw);
        if (decoded is Map) {
          summary = MeetingSummary.fromJson(
            Map<String, dynamic>.from(decoded),
            fallbackMeetingId: id,
          );
        }
      } catch (_) {
        summary = null;
      }
    }

    return Meeting(
      id: id,
      title: map['title'] as String? ?? 'Cuộc họp mới',
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        JsonUtils.parseInt(map['created_at']),
      ),
      durationMs: JsonUtils.parseInt(map['duration_ms']),
      audioPath: JsonUtils.nullableString(map['audio_path']),
      detectedLanguages: decodeStringList(map['detected_languages'])
          .map(AppFormatters.normalizeLangCode)
          .toSet()
          .toList(),
      tags: decodeStringList(map['tags']),
      status: MeetingStatus.fromDbValue(map['status'] as String?),
      summary: summary,
      isStarred: JsonUtils.parseBool(map['is_starred']),
      errorMessage: JsonUtils.nullableString(map['error_message']),
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'created_at': createdAt.millisecondsSinceEpoch,
        'duration_ms': durationMs,
        'audio_path': audioPath,
        'detected_languages': jsonEncode(detectedLanguages),
        'tags': jsonEncode(tags),
        'status': status.dbValue,
        'summary_json': summary == null ? null : jsonEncode(summary!.toJson()),
        'is_starred': isStarred ? 1 : 0,
        'error_message': errorMessage,
      };
}
