import 'package:flutter_test/flutter_test.dart';
import 'package:music_player/core/ai/ai_settings.dart';
import 'package:music_player/core/ai/gemini_client.dart';
import 'package:music_player/features/library/data/ai_metadata_service.dart';
import 'package:music_player/features/library/data/ai_playlist_service.dart';
import 'package:music_player/features/lyrics/data/ai_lyrics_service.dart';
import 'package:music_player/features/youtube/data/ai_discovery_service.dart';

void main() {
  group('AiSettings & decodeAiJson', () {
    test('AiSettings round-trip và ẩn apiKey khi includeApiKey = false', () {
      const s = AiSettings(
        apiKey: 'AIzaTestKey123',
        model: 'gemini-2.5-pro',
        autoCleanOnDownload: true,
      );
      final withKey = AiSettings.fromMap(s.toMap(includeApiKey: true));
      expect(withKey.apiKey, 'AIzaTestKey123');
      expect(withKey.model, 'gemini-2.5-pro');
      expect(withKey.autoCleanOnDownload, isTrue);

      final withoutKey = AiSettings.fromMap(s.toMap(includeApiKey: false));
      expect(withoutKey.apiKey, isEmpty);
      expect(withoutKey.model, 'gemini-2.5-pro');
    });

    test('decodeAiJson bóc sạch markdown code fence ```json', () {
      final decoded = decodeAiJson('```json\n{"ok": true, "n": 3}\n```');
      expect(decoded, {'ok': true, 'n': 3});
    });
  });

  group('parseAiKaraokeJson', () {
    test('parse, lọc mốc âm/vượt thời lượng và sắp xếp tăng dần', () {
      final lines = parseAiKaraokeJson(
        {
          'lines': [
            {'timeMs': 20000, 'text': 'Câu 2'},
            {'timeMs': -500, 'text': 'Bỏ qua âm'},
            {'timeMs': 10500, 'text': 'Câu 1'},
            {'timeMs': 500000, 'text': 'Vượt độ dài bài'},
          ]
        },
        maxDurationMs: 240000,
      );
      expect(lines.length, 2);
      expect(lines[0].text, 'Câu 1');
      expect(lines[0].time, const Duration(milliseconds: 10500));
      expect(lines[1].text, 'Câu 2');
    });

    test('hỗ trợ định dạng time "mm:ss.d" và cộng offsetMs khi ghép khúc 60s', () {
      final lines = parseAiKaraokeJson(
        {
          'lines': [
            {'time': '00:15.5', 'text': 'Câu trong khúc 2'},
            {'time': '[00:04.20]', 'text': 'Đầu khúc 2'},
          ]
        },
        maxDurationMs: 60000,
        offsetMs: 60000,
      );
      expect(lines.length, 2);
      expect(lines[0].text, 'Đầu khúc 2');
      expect(lines[0].time, const Duration(minutes: 1, seconds: 4, milliseconds: 200));
      expect(lines[1].text, 'Câu trong khúc 2');
      expect(lines[1].time, const Duration(minutes: 1, seconds: 15, milliseconds: 500));
    });

    test('parseAiKaraokeRaw tự cứu toàn bộ câu khi flash-lite thiếu ngoặc } ở cuối JSON', () {
      const broken = '''
{"lines": [
  {"time": "00:14.5", "text": "Câu đầu tiên"},
  {"time": "04:13.3", "text": "Nguyện yêu đến bất tận."]
''';
      final lines = parseAiKaraokeRaw(broken, maxDurationMs: 260000);
      expect(lines.length, 2);
      expect(lines[0].text, 'Câu đầu tiên');
      expect(lines[1].text, 'Nguyện yêu đến bất tận.');
      expect(lines[1].time, const Duration(minutes: 4, seconds: 13, milliseconds: 300));
    });
  });

  group('parseAiPlaylistJson', () {
    test('chỉ giữ songIds hợp lệ trong thư viện và khử trùng', () {
      final draft = parseAiPlaylistJson(
        {
          'name': 'Chill Đêm',
          'reason': 'Nhẹ nhàng dễ ngủ',
          'songIds': ['s1', 'fake_id', 's2', 's1'],
        },
        validSongIds: {'s1', 's2', 's3'},
      );
      expect(draft.name, 'Chill Đêm');
      expect(draft.songIds, ['s1', 's2']);
    });
  });

  group('parseAiMetadataBatchJson', () {
    test('chỉ giữ id hợp lệ và trim sạch tiêu đề', () {
      final list = parseAiMetadataBatchJson(
        {
          'items': [
            {'id': 'a', 'title': ' Hạt Mưa Vương Vấn (Lofi) ', 'artist': 'Đinh Hoàng Quốc'},
            {'id': 'unknown', 'title': 'Bỏ qua', 'artist': 'X'},
          ]
        },
        validIds: {'a', 'b'},
      );
      expect(list.length, 1);
      expect(list.first.title, 'Hạt Mưa Vương Vấn (Lofi)');
      expect(list.first.artist, 'Đinh Hoàng Quốc');
    });
  });

  group('parseAiSuggestionsJson', () {
    test('parse gợi ý bài hát và tự sinh searchQuery nếu thiếu', () {
      final list = parseAiSuggestionsJson({
        'suggestions': [
          {
            'title': 'Địa Đàng',
            'artist': 'Hoàng Oanh',
            'reason': 'Cùng mood lofi buồn',
          },
          {
            'title': 'Bài 2',
            'artist': 'Ca sĩ B',
            'reason': 'Giai điệu nhẹ',
            'searchQuery': 'Bai 2 acoustic',
          },
        ],
      });
      expect(list.length, 2);
      expect(list[0].searchQuery, 'Địa Đàng Hoàng Oanh');
      expect(list[1].searchQuery, 'Bai 2 acoustic');
    });
  });
}
