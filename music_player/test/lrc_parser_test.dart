import 'package:flutter_test/flutter_test.dart';
import 'package:music_player/features/lyrics/domain/lrc_parser.dart';
import 'package:music_player/features/lyrics/domain/lyrics_data.dart';

void main() {
  group('parseLrc', () {
    test('phân tích chuẩn [mm:ss.xx] và bỏ metadata tag', () {
      const raw = '''
[ti:Hạt Mưa Vương Vấn]
[ar:Đinh Hoàng Quốc]
[00:12.50] Câu hát đầu tiên
[00:18.00] Câu hát thứ hai
''';
      final parsed = parseLrc(raw);
      expect(parsed.hasTimestamps, isTrue);
      expect(parsed.lines.length, 2);
      expect(parsed.lines[0].time, const Duration(seconds: 12, milliseconds: 500));
      expect(parsed.lines[0].text, 'Câu hát đầu tiên');
      expect(parsed.lines[1].time, const Duration(seconds: 18));
    });

    test('hỗ trợ nhiều mốc thời gian trên cùng 1 dòng và tự sắp xếp', () {
      const raw = '''
[01:00.00][00:10.00] Điệp khúc lặp
[00:30.250] Giữa bài
''';
      final parsed = parseLrc(raw);
      expect(parsed.lines.map((l) => l.text).toList(), [
        'Điệp khúc lặp',
        'Giữa bài',
        'Điệp khúc lặp',
      ]);
      expect(parsed.lines[1].time, const Duration(seconds: 30, milliseconds: 250));
    });

    test('lời thường không có timestamp trả hasTimestamps = false', () {
      const raw = 'Dòng một\n\nDòng hai\nDòng ba';
      final parsed = parseLrc(raw);
      expect(parsed.hasTimestamps, isFalse);
      expect(parsed.lines.length, 3);
      expect(parsed.lines.every((l) => l.time == null), isTrue);
    });
  });

  group('formatLrc & extractPlainLines', () {
    test('formatLrc tạo lại LRC chuẩn và parse lại khớp', () {
      const lines = [
        LyricLine(text: 'Dòng A', time: Duration(seconds: 5, milliseconds: 400)),
        LyricLine(text: 'Dòng B', time: Duration(minutes: 1, seconds: 2, milliseconds: 50)),
      ];
      final lrc = formatLrc(lines);
      expect(lrc, '[00:05.40] Dòng A\n[01:02.05] Dòng B');
      final reparsed = parseLrc(lrc);
      expect(reparsed.hasTimestamps, isTrue);
      expect(reparsed.lines.length, 2);
      expect(reparsed.lines[1].text, 'Dòng B');
    });

    test('extractPlainLines bỏ toàn bộ tag LRC và metadata', () {
      const raw = '[ar:Ca sĩ]\n[00:10.00] Câu 1\n[00:20.00] Câu 2';
      expect(extractPlainLines(raw), ['Câu 1', 'Câu 2']);
    });
  });

  group('activeLineIndex', () {
    final lines = parseLrc('''
[00:10.00] Câu 1
[00:20.00] Câu 2
[00:30.00] Câu 3
''').lines;

    test('trước câu đầu trả -1, giữa các câu trả đúng chỉ số', () {
      expect(activeLineIndex(lines, const Duration(seconds: 5)), -1);
      expect(activeLineIndex(lines, const Duration(seconds: 10)), 0);
      expect(activeLineIndex(lines, const Duration(seconds: 25)), 1);
      expect(activeLineIndex(lines, const Duration(seconds: 40)), 2);
    });

    test('offset dương làm lời chạy sớm hơn, âm làm lời chậm lại', () {
      expect(activeLineIndex(lines, const Duration(seconds: 19), offsetMs: 1500), 1);
      expect(activeLineIndex(lines, const Duration(seconds: 21), offsetMs: -1500), 0);
    });
  });

  group('durationDiffSeconds & isDurationMismatch', () {
    test('phát hiện lệch quá 5 giây (ví dụ 273s vs 258s)', () {
      expect(durationDiffSeconds(273000, 258), 15);
      expect(isDurationMismatch(273000, 258), isTrue);
      expect(isDurationMismatch(260000, 258), isFalse);
      expect(isDurationMismatch(0, 258), isFalse);
    });
  });

  group('LyricsEntry', () {
    test('toMap / fromMap round-trip và bỏ qua dữ liệu hỏng', () {
      const entry = LyricsEntry(
        raw: '[00:01.00] Hi',
        offsetMs: -500,
        useSynced: false,
        source: 'lrclib',
        lrcDurationSec: 258,
      );
      final restored = LyricsEntry.fromMap(entry.toMap());
      expect(restored, isNotNull);
      expect(restored!.raw, entry.raw);
      expect(restored.offsetMs, -500);
      expect(restored.useSynced, isFalse);
      expect(restored.source, 'lrclib');
      expect(restored.lrcDurationSec, 258);

      expect(LyricsEntry.fromMap(null), isNull);
      expect(LyricsEntry.fromMap({'raw': '   '}), isNull);
    });
  });
}
