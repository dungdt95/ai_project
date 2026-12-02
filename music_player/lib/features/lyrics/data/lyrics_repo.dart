import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../../../core/database/hive_boxes.dart';
import '../../library/domain/title_cleaner.dart';
import '../domain/lrc_parser.dart';
import '../domain/lyrics_data.dart';

/// Một kết quả lời bài hát trả về từ LRCLIB (`https://lrclib.net`).
class LrcLibCandidate {
  const LrcLibCandidate({
    required this.id,
    required this.trackName,
    required this.artistName,
    this.durationSec,
    this.syncedLyrics,
    this.plainLyrics,
  });

  final int id;
  final String trackName;
  final String artistName;
  final int? durationSec;
  final String? syncedLyrics;
  final String? plainLyrics;

  bool get hasSynced => syncedLyrics != null && syncedLyrics!.trim().isNotEmpty;
  bool get hasPlain => plainLyrics != null && plainLyrics!.trim().isNotEmpty;

  String get durationLabel {
    final s = durationSec;
    if (s == null || s <= 0) return '';
    final m = (s ~/ 60).toString().padLeft(2, '0');
    final rem = (s % 60).toString().padLeft(2, '0');
    return '$m:$rem';
  }

  static LrcLibCandidate? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final track = raw['trackName'];
    if (id is! int || track is! String || track.trim().isEmpty) return null;
    final artist = raw['artistName'] is String ? raw['artistName'] as String : '';
    final dur = raw['duration'];
    final synced = raw['syncedLyrics'] is String ? raw['syncedLyrics'] as String : null;
    final plain = raw['plainLyrics'] is String ? raw['plainLyrics'] as String : null;
    if ((synced == null || synced.trim().isEmpty) &&
        (plain == null || plain.trim().isEmpty)) {
      return null;
    }
    return LrcLibCandidate(
      id: id,
      trackName: track.trim(),
      artistName: artist.trim(),
      durationSec: dur is num ? dur.round() : null,
      syncedLyrics: synced,
      plainLyrics: plain,
    );
  }
}

class LyricsRepo {
  LyricsRepo({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              baseUrl: 'https://lrclib.net',
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 15),
              headers: const {'User-Agent': 'MusicPlayerApp/1.0 (Personal)'},
            ));

  final Dio _dio;

  /// Tìm lời bài hát trên LRCLIB; tự làm sạch tiêu đề YouTube và xếp hạng theo
  /// (1) có mốc thời gian karaoke, (2) gần thời lượng bài hát nhất.
  Future<List<LrcLibCandidate>> searchLrcLib({
    required String title,
    required String artist,
    required int songDurationMs,
    String? customQuery,
  }) async {
    final queries = <String>[];
    if (customQuery != null && customQuery.trim().isNotEmpty) {
      queries.add(customQuery.trim());
    } else {
      final cleaned = cleanYoutubeTitle(title, artist);
      queries.add(cleaned.title);
      // Nếu tiêu đề vẫn còn "Tên bài - Ca sĩ" (ví dụ nghệ sĩ không phải kênh official),
      // thử thêm vế đầu để tăng tỷ lệ khớp trên LRCLIB.
      final dash = RegExp(r'\s[-–—|]\s').firstMatch(cleaned.title);
      if (dash != null) {
        final left = cleaned.title.substring(0, dash.start).trim();
        if (left.isNotEmpty && !queries.contains(left)) queries.add(left);
      }
    }

    final found = <int, LrcLibCandidate>{};
    for (final q in queries) {
      try {
        final res = await _dio.get<List<dynamic>>(
          '/api/search',
          queryParameters: {'q': q},
        );
        final list = res.data ?? const [];
        for (final item in list) {
          final c = LrcLibCandidate.fromJson(item);
          if (c != null) found[c.id] = c;
        }
        if (found.isNotEmpty) break;
      } catch (e) {
        debugPrint('LRCLIB search lỗi ($q): $e');
        if (q == queries.last && found.isEmpty) rethrow;
      }
    }

    final results = found.values.toList();
    results.sort((a, b) {
      // Ưu tiên bản có syncedLyrics
      if (a.hasSynced != b.hasSynced) return a.hasSynced ? -1 : 1;
      // Sau đó ưu tiên bản có thời lượng gần bài hát nhất
      final da = durationDiffSeconds(songDurationMs, a.durationSec) ?? 9999;
      final db = durationDiffSeconds(songDurationMs, b.durationSec) ?? 9999;
      return da.compareTo(db);
    });
    return results;
  }

  /// Đọc toàn bộ lời bài hát đã lưu offline trong Hive.
  Map<String, LyricsEntry> loadAll() {
    final out = <String, LyricsEntry>{};
    final box = HiveBoxes.lyrics;
    for (final key in box.keys) {
      if (key is! String) continue;
      final entry = LyricsEntry.fromMap(box.get(key));
      if (entry != null) out[key] = entry;
    }
    return out;
  }

  Future<void> save(String songId, LyricsEntry entry) =>
      HiveBoxes.lyrics.put(songId, entry.toMap());

  Future<void> delete(String songId) => HiveBoxes.lyrics.delete(songId);
}
