import 'dart:async';
import 'dart:convert';
import '../../../core/ai/ai_settings.dart';
import '../../../core/ai/gemini_client.dart';
import '../../library/domain/song.dart';
import '../domain/lrc_parser.dart';
import '../domain/lyrics_data.dart';
import '../domain/lyrics_proofread_guard.dart';
import 'audio_chunker.dart';
import 'lyrics_repo.dart';

final _mmSsRe = RegExp(r'^(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?$');

/// Đổi chuỗi `"mm:ss"` / `"mm:ss.d"` / `"mm:ss.xx"` hoặc số `timeMs` sang mili-giây.
int? parseAiTimestampMs(Object? rawTime, Object? rawTimeMs) {
  if (rawTime is String) {
    final clean = rawTime.trim().replaceAll('[', '').replaceAll(']', '');
    final m = _mmSsRe.firstMatch(clean);
    if (m != null) {
      final min = int.parse(m.group(1)!);
      final sec = int.parse(m.group(2)!);
      final frac = m.group(3);
      final ms = frac == null
          ? 0
          : int.parse(frac.padRight(3, '0').substring(0, 3));
      return (min * 60 + sec) * 1000 + ms;
    }
  }
  if (rawTimeMs is num) return rawTimeMs.round();
  if (rawTimeMs is String) return int.tryParse(rawTimeMs.trim());
  return null;
}

/// Parse JSON phản hồi từ Gemini thành danh sách [LyricLine] hợp lệ và đã sắp xếp.
/// Hỗ trợ cả `"time": "01:23.5"` lẫn `"timeMs": 83500`, có cộng [offsetMs] khi ghép khúc.
List<LyricLine> parseAiKaraokeJson(
  dynamic decoded, {
  int? maxDurationMs,
  int offsetMs = 0,
}) {
  final rawList = decoded is List
      ? decoded
      : (decoded is Map && decoded['lines'] is List
          ? decoded['lines'] as List
          : null);
  if (rawList == null) {
    throw const AiException('AI không trả về danh sách câu hát hợp lệ.');
  }

  final out = <LyricLine>[];
  for (final item in rawList) {
    if (item is! Map) continue;
    final text = item['text'];
    if (text is! String || text.trim().isEmpty) continue;
    final ms = parseAiTimestampMs(
      item['time'] ?? item['timestamp'],
      item['timeMs'] ?? item['time_ms'],
    );
    if (ms == null || ms < 0) continue;
    if (maxDurationMs != null &&
        maxDurationMs > 0 &&
        ms > maxDurationMs + 5000) {
      continue;
    }
    out.add(LyricLine(
      time: Duration(milliseconds: ms + offsetMs),
      text: text.trim(),
    ));
  }

  out.sort((a, b) => a.time!.compareTo(b.time!));
  return out;
}

final _fallbackPairRe = RegExp(
  r'"(?:time|timestamp|timeMs|time_ms)"\s*:\s*(?:"([^"]+)"|(\d+))\s*,\s*"text"\s*:\s*"((?:\\.|[^"\\])*)"',
);

/// Parse phản hồi thô từ Gemini: ưu tiên JSON chuẩn; nếu `flash-lite` gõ thiếu ngoặc `}`
/// ở cuối mảng thì tự động cứu toàn bộ các câu hợp lệ bằng Regex/LRC parser.
List<LyricLine> parseAiKaraokeRaw(
  String rawText, {
  int? maxDurationMs,
  int offsetMs = 0,
}) {
  try {
    final decoded = decodeAiJson(rawText);
    return parseAiKaraokeJson(
      decoded,
      maxDurationMs: maxDurationMs,
      offsetMs: offsetMs,
    );
  } on FormatException {
    final recovered = <LyricLine>[];
    for (final m in _fallbackPairRe.allMatches(rawText)) {
      final rawTime = m.group(1);
      final rawTimeMs = m.group(2);
      final rawStr = m.group(3);
      if (rawStr == null) continue;
      String text;
      try {
        text = jsonDecode('"$rawStr"') as String;
      } catch (_) {
        text = rawStr;
      }
      text = text.trim();
      if (text.isEmpty) continue;
      final ms = parseAiTimestampMs(rawTime, rawTimeMs);
      if (ms == null || ms < 0) continue;
      if (maxDurationMs != null &&
          maxDurationMs > 0 &&
          ms > maxDurationMs + 5000) {
        continue;
      }
      recovered.add(LyricLine(
        time: Duration(milliseconds: ms + offsetMs),
        text: text,
      ));
    }
    if (recovered.isNotEmpty) {
      recovered.sort((a, b) => a.time!.compareTo(b.time!));
      return recovered;
    }
    // Cuối cùng thử parse trực tiếp như LRC thuần (`[mm:ss.xx] text`).
    final lrcParsed = parseLrc(rawText);
    if (lrcParsed.hasTimestamps) {
      return lrcParsed.lines
          .map((l) => LyricLine(
                time: Duration(milliseconds: l.time!.inMilliseconds + offsetMs),
                text: l.text,
              ))
          .toList();
    }
    rethrow;
  }
}

String _fmtMmSs(int ms) {
  final totalSec = (ms / 1000).round();
  final m = (totalSec ~/ 60).toString().padLeft(2, '0');
  final s = (totalSec % 60).toString().padLeft(2, '0');
  return '$m:$s';
}

/// Kết quả sửa chính tả (chưa lưu) kèm thống kê để xem trước.
class ProofreadResult {
  const ProofreadResult({
    required this.entry,
    required this.changedLines,
    required this.protectedWords,
    required this.revertedLines,
    required this.changes,
  });

  final LyricsEntry entry;
  final int changedLines;
  final int protectedWords;
  final int revertedLines;
  final List<(String before, String after)> changes;
}

/// Dùng Gemini Audio nghe trực tiếp file nhạc để tạo `.lrc` Karaoke.
/// - Chế độ **Nhanh (1 lượt API)**: gửi cả bài, dùng định dạng `"time": "mm:ss.d"` + `maxOutputTokens: 8192`.
/// - Chế độ **Chính xác (Cắt khúc 60s)**: cắt file nhạc thành từng đoạn 60s bằng Android MediaMuxer
///   để model nhẹ (`flash-lite`) khớp đều từ đầu đến cuối bài và không bỏ sót lời.
class AiLyricsService {
  AiLyricsService(this._client, {LyricsRepo? lyricsRepo})
      : _lyricsRepo = lyricsRepo ?? LyricsRepo();

  final GeminiClient _client;
  final LyricsRepo _lyricsRepo;

  /// Tự động lấy lời chuẩn chính tả từ LRCLIB (nếu chưa có lời tham khảo).
  /// Lỗi mạng hoặc không tìm thấy thì trả null, không làm gián đoạn quá trình tạo Karaoke.
  Future<String?> _fetchLrcLibReference(
    Song song,
    int totalDurationMs, {
    void Function(String stage)? onStage,
  }) async {
    try {
      onStage?.call('Đang lấy lời chuẩn từ LRCLIB để tránh sai chính tả...');
      final candidates = await _lyricsRepo.searchLrcLib(
        title: song.title,
        artist: song.artist,
        songDurationMs: totalDurationMs,
      );
      if (candidates.isEmpty) return null;
      final best = candidates.first;
      return best.hasPlain ? best.plainLyrics : best.syncedLyrics;
    } catch (_) {
      return null;
    }
  }

  /// Sửa chính tả lời hiện tại (bản AI nghe) bằng [referenceLyrics] (LRCLIB).
  /// Bản nghe là nguồn sự thật về nội dung; bản LRCLIB chỉ là từ điển chính tả.
  /// AI chỉ trả chữ theo chỉ số dòng; mốc thời gian/số dòng do code giữ và có lưới an toàn
  /// đại từ (xem [mergeProofread]). Không lưu gì: trả kết quả để UI cho xem trước.
  Future<ProofreadResult> proofreadLyricsWithLrcLib({
    required AiSettings settings,
    required Song song,
    required LyricsEntry currentEntry,
    String? referenceLyrics,
    int? actualDurationMs,
    void Function(String stage)? onStage,
  }) async {
    final maxDur = (actualDurationMs != null && actualDurationMs > 0)
        ? actualDurationMs
        : song.durationMs;
    final lrcRef = (referenceLyrics != null && referenceLyrics.trim().isNotEmpty)
        ? referenceLyrics
        : await _fetchLrcLibReference(song, maxDur, onStage: onStage);
    final refPlain = lrcRef == null ? const <String>[] : extractPlainLines(lrcRef);
    final parsed = parseLrc(currentEntry.raw);
    if (parsed.lines.isEmpty) {
      throw const AiException('Chưa có câu hát nào để sửa chính tả.');
    }

    onStage?.call('AI đang sửa chính tả theo bản LRC...');
    final payload = jsonEncode([
      for (var i = 0; i < parsed.lines.length; i++)
        {'i': i, 'text': parsed.lines[i].text},
    ]);

    final prompt = StringBuffer()
      ..writeln('Bạn có 2 bản lời của bài hát "${song.title}" (${song.artist}):')
      ..writeln('- BẢN NGHE (do AI nghe file nhạc): là NỘI DUNG THẬT, ca sĩ hát từ nào thì giữ từ đó. Có thể sai dấu/nghe nhầm âm gần.')
      ..writeln('- BẢN LRC (từ LRCLIB): chỉ dùng làm TỪ ĐIỂN CHÍNH TẢ (dấu, cách viết). Bài có thể được ca sĩ khác hát lại nên không phải chỗ nào cũng giống.')
      ..writeln()
      ..writeln('NHIỆM VỤ: sửa chính tả từng dòng của BẢN NGHE.')
      ..writeln('CHỈ thay chữ khi: sai dấu/thiếu dấu (vd "toi yeu em" -> "tôi yêu em"), nghe nhầm âm gần (vd "dzậy" -> "vậy", "chời" -> "trời"), viết sai chính tả.')
      ..writeln('PHẢI GIỮ NGUYÊN theo BẢN NGHE khi từ phát âm khác rõ so với BẢN LRC, đặc biệt:')
      ..writeln('- Đại từ xưng hô (anh/em/tôi/ta/mình/người/cô/chàng/nàng/...): vd BẢN NGHE "anh yêu em" mà BẢN LRC là "em yêu anh" thì GIỮ "anh yêu em" (ca sĩ khác giới hát lại).')
      ..writeln('- Từ đệm thêm/bớt ("ơi", "à", "này"...), từ lặp, câu ad-lib/rap không có trong BẢN LRC.')
      ..writeln('KHÔNG thêm câu từ BẢN LRC mà BẢN NGHE không có; KHÔNG gộp/tách/đổi thứ tự dòng; mỗi dòng trả về đúng chỉ số "i" của nó.');

    if (refPlain.isNotEmpty) {
      prompt
        ..writeln()
        ..writeln('=== BẢN LRC (CHỈ ĐỂ THAM KHẢO CHÍNH TẢ) ===')
        ..writeln(refPlain.join('\n'));
    }

    prompt
      ..writeln()
      ..writeln('=== BẢN NGHE CẦN SỬA CHÍNH TẢ ===')
      ..writeln(payload)
      ..writeln()
      ..writeln('Trả về JSON đúng dạng: {"lines": [{"i": 0, "text": "..."}]}');

    final decoded = await _client.generateJson(
      settings: settings,
      prompt: prompt.toString(),
      systemInstruction:
          'Bạn là biên tập viên sửa chính tả lời bài hát tiếng Việt. Nội dung theo giọng hát thực tế, chỉ sửa dấu và chữ nghe nhầm; không đổi đại từ xưng hô hay thêm bớt từ. Trả về JSON hợp lệ.',
      temperature: 0.1,
    );

    final rawList = decoded is Map && decoded['lines'] is List
        ? decoded['lines'] as List
        : (decoded is List ? decoded : null);
    if (rawList == null) {
      throw const AiException('AI không trả về danh sách câu hợp lệ.');
    }
    final fixedByIndex = <int, String>{};
    for (final item in rawList) {
      if (item is! Map) continue;
      final rawI = item['i'];
      final idx = rawI is num ? rawI.toInt() : int.tryParse('$rawI');
      final text = item['text'];
      if (idx == null || text is! String) continue;
      fixedByIndex.putIfAbsent(idx, () => text);
    }
    if (fixedByIndex.isEmpty) {
      throw const AiException('AI không trả về lời đã sửa hợp lệ.');
    }

    final merge = mergeProofread(parsed.lines, fixedByIndex);
    final raw = parsed.hasTimestamps
        ? formatLrc(merge.lines)
        : merge.lines.map((l) => l.text).join('\n');
    return ProofreadResult(
      entry: currentEntry.copyWith(raw: raw),
      changedLines: merge.changedLines,
      protectedWords: merge.protectedWords,
      revertedLines: merge.revertedLines,
      changes: merge.changes,
    );
  }

  Future<LyricsEntry> generateKaraokeLyrics({
    required AiSettings settings,
    required Song song,
    String? referenceLyrics,
    int? actualDurationMs,
    bool chunkedMode = false,
    void Function(String stage)? onStage,
  }) async {
    final maxDur = (actualDurationMs != null && actualDurationMs > 0)
        ? actualDurationMs
        : song.durationMs;

    // Nếu người dùng chưa có lời tham khảo, tự động lấy từ LRCLIB để tránh AI nghe sai chính tả.
    var effectiveRef = referenceLyrics;
    if (effectiveRef == null || extractPlainLines(effectiveRef).isEmpty) {
      effectiveRef = await _fetchLrcLibReference(song, maxDur, onStage: onStage);
    }

    if (chunkedMode) {
      return _generateChunked(
        settings: settings,
        song: song,
        referenceLyrics: effectiveRef,
        totalDurationMs: maxDur,
        onStage: onStage,
      );
    }

    return _generateFullSong(
      settings: settings,
      song: song,
      referenceLyrics: effectiveRef,
      totalDurationMs: maxDur,
      onStage: onStage,
    );
  }

  Future<LyricsEntry> _generateFullSong({
    required AiSettings settings,
    required Song song,
    String? referenceLyrics,
    required int totalDurationMs,
    void Function(String stage)? onStage,
  }) async {
    final plainRef = referenceLyrics == null
        ? const <String>[]
        : extractPlainLines(referenceLyrics);
    final durLabel =
        totalDurationMs > 0 ? _fmtMmSs(totalDurationMs) : 'hết bài';

    final prompt = StringBuffer()
      ..writeln('Nghe kỹ TOÀN BỘ file âm thanh bài hát "${song.title}" (${song.artist}), tổng thời lượng $durLabel.')
      ..writeln('Nhiệm vụ: Tạo lời Karaoke đồng bộ từng câu theo ĐÚNG giọng hát thực tế từ 00:00 cho đến hết bài ($durLabel).')
      ..writeln('QUY TẮC BẮT BUỘC:')
      ..writeln('1. PHẢI chép ĐẦY ĐỦ tất cả các câu hát từ đầu đến câu cuối cùng (đến tận $durLabel). TUYỆT ĐỐI KHÔNG tóm tắt, KHÔNG dừng giữa chừng, KHÔNG bỏ qua điệp khúc lặp.')
      ..writeln('2. Mỗi câu là 1 object JSON có "time" dạng "mm:ss.d" (ví dụ "00:14.5", "02:08.0") ghi đúng thời điểm ca sĩ BẮT ĐẦU hát câu đó, và "text" là câu hát.')
      ..writeln('3. Bỏ qua đoạn nhạc dạo không có lời. Sắp xếp tăng dần theo thời gian.')
      ..writeln('Trả về JSON đúng dạng: {"lines": [{"time": "00:14.5", "text": "..."}]}');

    if (plainRef.isNotEmpty) {
      prompt
        ..writeln()
        ..writeln('Lời tham khảo (CHỈ để viết đúng chính tả; nội dung, thứ tự, số lần lặp và mốc "time" PHẢI theo đúng giọng hát trong file âm thanh. Nếu ca sĩ hát khác bản tham khảo — đại từ anh/em, từ đệm "ơi/à/này", câu thêm/bớt — thì chép theo giọng hát, KHÔNG sửa theo bản tham khảo):')
        ..writeln(plainRef.join('\n'));
    }

    final rawText = await _client.generateRawWithAudio(
      settings: settings,
      filePath: song.filePath,
      prompt: prompt.toString(),
      systemInstruction:
          'Bạn là chuyên gia đồng bộ lời bài hát Karaoke (LRC). Luôn chép đầy đủ 100% bài hát và trả về JSON hợp lệ.',
      onStage: onStage,
    );

    final lines = parseAiKaraokeRaw(rawText, maxDurationMs: totalDurationMs);
    if (lines.isEmpty) {
      throw const AiException('AI không nhận diện được câu hát nào trong file nhạc.');
    }
    return LyricsEntry(
      raw: formatLrc(lines),
      offsetMs: 0,
      useSynced: true,
      source: 'ai_gemini',
    );
  }

  Future<LyricsEntry> _generateChunked({
    required AiSettings settings,
    required Song song,
    String? referenceLyrics,
    required int totalDurationMs,
    void Function(String stage)? onStage,
  }) async {
    onStage?.call('Đang cắt file nhạc thành từng đoạn 60 giây...');
    final split = await AudioChunker.splitToChunks(song.filePath, chunkSeconds: 60);
    if (split == null || split.chunks.length <= 1) {
      // File ngắn <= 60s hoặc định dạng không cắt được bằng MediaMuxer -> chạy toàn bài.
      return _generateFullSong(
        settings: settings,
        song: song,
        referenceLyrics: referenceLyrics,
        totalDurationMs: totalDurationMs,
        onStage: onStage,
      );
    }

    final plainRef = referenceLyrics == null
        ? const <String>[]
        : extractPlainLines(referenceLyrics);
    final allLines = <LyricLine>[];

    try {
      final total = split.chunks.length;
      for (var i = 0; i < total; i++) {
        final chunk = split.chunks[i];
        final startLabel = _fmtMmSs(chunk.offsetMs);
        final endLabel = _fmtMmSs(chunk.offsetMs + chunk.durationMs);
        onStage?.call('Đoạn ${i + 1}/$total ($startLabel – $endLabel): Đang gửi AI...');

        final prompt = StringBuffer()
          ..writeln('Đây là đoạn ${i + 1}/$total của bài hát "${song.title}" (${song.artist}), độ dài đoạn này là ${_fmtMmSs(chunk.durationMs)}.')
          ..writeln('Hãy chép ĐẦY ĐỦ tất cả các câu hát nghe được trong đoạn âm thanh này (từ 00:00.0 đến ${_fmtMmSs(chunk.durationMs)}).')
          ..writeln('Mốc "time" tính TỪ ĐẦU ĐOẠN ÂM THANH NÀY (bắt đầu từ "00:00.0") theo dạng "mm:ss.d".')
          ..writeln('Nếu đoạn này chỉ có nhạc dạo không có lời hát, trả về {"lines": []}.')
          ..writeln('Trả về JSON đúng dạng: {"lines": [{"time": "00:05.2", "text": "..."}]}');

        if (plainRef.isNotEmpty) {
          prompt
            ..writeln()
            ..writeln('Lời tham khảo cả bài (CHỈ để viết đúng chính tả câu nghe được trong đoạn này; nếu ca sĩ hát khác — đại từ anh/em, từ đệm "ơi/à/này", câu thêm/bớt — thì chép theo giọng hát, KHÔNG sửa theo bản tham khảo):')
            ..writeln(plainRef.join('\n'));
        }

        final rawText = await _client.generateRawWithAudio(
          settings: settings,
          filePath: chunk.path,
          prompt: prompt.toString(),
          systemInstruction:
              'Bạn là chuyên gia chép lời Karaoke chính xác từng giây. Chỉ chép những câu thật sự hát trong đoạn âm thanh này, trả về JSON hợp lệ.',
          onStage: (sub) =>
              onStage?.call('Đoạn ${i + 1}/$total ($startLabel – $endLabel): $sub'),
        );

        final chunkLines = parseAiKaraokeRaw(
          rawText,
          maxDurationMs: chunk.durationMs + 2000,
          offsetMs: chunk.offsetMs,
        );
        allLines.addAll(chunkLines);

        // Giãn cách ngắn giữa các đoạn để tránh chạm giới hạn RPM của free tier.
        if (i < total - 1) {
          await Future<void>.delayed(const Duration(seconds: 2));
        }
      }
    } finally {
      await AudioChunker.cleanupDir(split.tempDir);
    }

    allLines.sort((a, b) => a.time!.compareTo(b.time!));
    if (allLines.isEmpty) {
      throw const AiException('AI không nhận diện được câu hát nào trong file nhạc.');
    }

    return LyricsEntry(
      raw: formatLrc(allLines),
      offsetMs: 0,
      useSynced: true,
      source: 'ai_gemini_chunked',
    );
  }
}
