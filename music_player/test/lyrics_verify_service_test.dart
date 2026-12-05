import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:music_player/core/ai/ai_settings.dart';
import 'package:music_player/core/ai/gemini_client.dart';
import 'package:music_player/features/library/domain/song.dart';
import 'package:music_player/features/lyrics/data/ai_lyrics_service.dart';
import 'package:music_player/features/lyrics/data/audio_chunker.dart';
import 'package:music_player/features/lyrics/domain/lrc_parser.dart';
import 'package:music_player/features/lyrics/domain/lyrics_reference_check.dart';

const _secret = 'SECRET-API-KEY-123';

class _AudioClient extends GeminiClient {
  _AudioClient(this.reply);

  /// Trả chuỗi JSON thô, hoặc ném lỗi.
  final String Function(String filePath, String prompt) reply;
  final calls = <({String filePath, String prompt, String? system})>[];

  @override
  Future<String> generateRawWithAudio({
    required AiSettings settings,
    required String filePath,
    required String prompt,
    String? systemInstruction,
    void Function(String stage)? onStage,
  }) async {
    calls.add((filePath: filePath, prompt: prompt, system: systemInstruction));
    return reply(filePath, prompt);
  }
}

Song _song() => Song(
      id: 's',
      title: 'Bài',
      artist: 'Ca sĩ',
      album: '',
      filePath: '/x.m4a',
      durationMs: 60000,
      addedAt: DateTime(2026),
    );

final _lines = [
  const LyricLine(time: Duration(seconds: 10), text: 'Trời hôm nay mưa'),
  const LyricLine(time: Duration(seconds: 20), text: 'Anh nhớ em nhiều lắm'),
  const LyricLine(time: Duration(seconds: 30), text: 'Em đi rồi'),
];

ReferenceCheckResult _ref({bool withAddition = false}) => ReferenceCheckResult(
      lines: _lines,
      missing: const [
        MissingRefLine(afterLineIndex: 0, refIndex: 5, text: 'Gió thổi qua đây'),
      ],
      additions: [
        if (withAddition)
          const ReferenceAddition(
            lineIndex: 2,
            before: 'Em đi',
            after: 'Em đi rồi',
            added: ['rồi'],
            addedIndexes: [2],
          ),
      ],
    );

const _settings = AiSettings(apiKey: _secret);

void main() {
  late List<Directory> created;

  Future<Directory> makeDir() async {
    final d = await Directory.systemTemp.createTemp('verify_test_');
    created.add(d);
    return d;
  }

  setUp(() {
    created = [];
  });

  tearDown(() async {
    for (final d in created) {
      if (d.existsSync()) await d.delete(recursive: true);
    }
  });

  AiLyricsService service(
    GeminiClient client, {
    ClipCutter? cutter,
  }) =>
      AiLyricsService(
        client,
        clipCutter: cutter,
        tempDirFactory: makeDir,
        listenDelay: Duration.zero,
      );

  Future<AudioClip?> okCutter(String src, int s, int e, Directory dir) async {
    final f = File('${dir.path}/clip_$s.m4a')..writeAsBytesSync([1, 2, 3]);
    // AAC chỉ cắt ở ranh giới khung: đầu clip lệch 40ms so với mốc yêu cầu.
    return AudioClip(path: f.path, actualStartMs: s + 40, durationMs: e - s);
  }

  test('đường clip: nghe đúng đoạn, quy mốc theo actualStartMs, dọn thư mục tạm', () async {
    final client = _AudioClient((path, prompt) =>
        '{"answers":[{"q":0,"sung":true,"start":"05.0","text":"Gió thổi qua đây"}]}');
    final stages = <String>[];
    final o = await service(client, cutter: okCutter).verifyWithAudio(
      settings: _settings,
      song: _song(),
      lines: _lines,
      reference: _ref(),
      durationMs: 60000,
      onStage: stages.add,
    );
    expect(o, isNotNull);
    expect(client.calls, hasLength(1));
    expect(client.calls.single.filePath, contains('clip_9000.m4a'));
    // Cửa sổ [9000, 21000] -> actualStart 9040 + 5.0s = 14040ms.
    expect(o!.insertedCount, 1);
    expect(o.lines[1].text, 'Gió thổi qua đây');
    expect(o.lines[1].time, const Duration(milliseconds: 14040));
    expect(o.listens, 1);
    expect(o.usedFallback, isFalse);
    expect(stages.any((s) => s.contains('nghe lại đoạn 1/1')), isTrue);
    expect(created.single.existsSync(), isFalse, reason: 'clip tạm phải được dọn');
    for (final c in client.calls) {
      expect(c.prompt, isNot(contains(_secret)));
      expect(c.system ?? '', isNot(contains(_secret)));
    }
  });

  test('prompt nêu rõ câu hỏi loại A/B và nguyên tắc chép đúng giọng hát', () async {
    final client = _AudioClient((_, __) => '{"answers":[]}');
    await service(client, cutter: okCutter).verifyWithAudio(
      settings: _settings,
      song: _song(),
      lines: _lines,
      reference: _ref(withAddition: true),
    );
    final all = client.calls.map((c) => c.prompt).join('\n');
    expect(all, contains('Gió thổi qua đây'));
    expect(all, contains('phiên bản 1 «Em đi rồi»'));
    expect(all, contains('phiên bản 2 «Em đi»'));
    expect(all, contains('ĐÚNG TỪNG TỪ'));
  });

  test('không cắt được clip (null) -> một lượt dự phòng cả file, mốc tuyệt đối', () async {
    final client = _AudioClient((path, prompt) =>
        '{"answers":[{"q":0,"sung":true,"start":"00:14.2","text":"Gió thổi qua đây"}]}');
    final o = await service(client, cutter: (a, b, c, d) async => null).verifyWithAudio(
      settings: _settings,
      song: _song(),
      lines: _lines,
      reference: _ref(withAddition: true),
      durationMs: 60000,
    );
    expect(client.calls, hasLength(1), reason: 'gộp mọi câu hỏi vào một lượt');
    expect(client.calls.single.filePath, '/x.m4a');
    expect(client.calls.single.prompt, contains('Trong khoảng từ 00:09 đến 00:21'));
    expect(o!.usedFallback, isTrue);
    expect(o.lines[1].time, const Duration(milliseconds: 14200));
    expect(o.insertedCount, 1);
    // Câu hỏi loại B không có trả lời -> chưa xác nhận, chữ giữ nguyên.
    expect(o.unresolved, hasLength(1));
    expect(o.lines.last.text, 'Em đi rồi');
  });

  test('cutter ném lỗi -> cũng dùng dự phòng, không văng lỗi', () async {
    final client = _AudioClient((_, __) => '{"answers":[]}');
    final o = await service(client, cutter: (a, b, c, d) async => throw StateError('x'))
        .verifyWithAudio(
      settings: _settings,
      song: _song(),
      lines: _lines,
      reference: _ref(),
    );
    expect(o!.usedFallback, isTrue);
    expect(client.calls.single.filePath, '/x.m4a');
  });

  test('lỗi mạng ở một lượt: kết quả cũ giữ nguyên, thư mục tạm vẫn được dọn', () async {
    final client = _AudioClient((_, __) => throw const AiException('Mạng lỗi'));
    final o = await service(client, cutter: okCutter).verifyWithAudio(
      settings: _settings,
      song: _song(),
      lines: _lines,
      reference: _ref(),
    );
    expect(o, isNotNull);
    expect(o!.failedListens, 1);
    expect(o.lines.map((l) => l.text), _lines.map((l) => l.text));
    expect(o.unresolved, hasLength(1));
    expect(created.single.existsSync(), isFalse);
  });

  test('JSON trả về hỏng -> chưa xác nhận, không văng lỗi', () async {
    final client = _AudioClient((_, __) => 'không phải json {{{');
    final o = await service(client, cutter: okCutter).verifyWithAudio(
      settings: _settings,
      song: _song(),
      lines: _lines,
      reference: _ref(),
    );
    expect(o!.failedListens, 1);
    expect(o.insertedCount, 0);
  });

  test('một lượt lỗi không làm hỏng lượt khác', () async {
    final lines = [
      const LyricLine(time: Duration(seconds: 10), text: 'Trời hôm nay mưa'),
      const LyricLine(time: Duration(seconds: 20), text: 'Anh nhớ em nhiều lắm'),
      const LyricLine(time: Duration(seconds: 200), text: 'Em đi rồi'),
      const LyricLine(time: Duration(seconds: 210), text: 'Em về đây'),
    ];
    final ref = ReferenceCheckResult(
      lines: lines,
      missing: const [
        MissingRefLine(afterLineIndex: 0, refIndex: 5, text: 'Gió thổi qua đây'),
        MissingRefLine(afterLineIndex: 2, refIndex: 9, text: 'Mây trôi về xa'),
      ],
    );
    var n = 0;
    final client = _AudioClient((path, prompt) {
      n++;
      if (n == 1) throw const AiException('lỗi');
      return '{"answers":[{"q":0,"sung":true,"start":"05.0","text":"Mây trôi về xa"}]}';
    });
    final o = await service(client, cutter: okCutter).verifyWithAudio(
      settings: _settings,
      song: _song(),
      lines: lines,
      reference: ref,
    );
    expect(o!.listens, 2);
    expect(o.failedListens, 1);
    expect(o.insertedCount, 1);
    expect(o.lines.any((l) => l.text == 'Mây trôi về xa'), isTrue);
    expect(o.unresolved.single.text, 'Gió thổi qua đây');
  });

  test('tắt trong cài đặt -> không gọi AI, không cắt clip', () async {
    final client = _AudioClient((_, __) => '{"answers":[]}');
    var cuts = 0;
    final o = await service(client, cutter: (a, b, c, d) async {
      cuts++;
      return null;
    }).verifyWithAudio(
      settings: const AiSettings(apiKey: _secret, verifyWithAudio: false),
      song: _song(),
      lines: _lines,
      reference: _ref(),
    );
    expect(o, isNull);
    expect(client.calls, isEmpty);
    expect(cuts, 0);
    expect(created, isEmpty);
  });

  test('không có chỗ nghi vấn hoặc lời không mốc -> null, không tạo thư mục tạm', () async {
    final client = _AudioClient((_, __) => '{"answers":[]}');
    final s = service(client, cutter: okCutter);
    expect(
      await s.verifyWithAudio(
        settings: _settings,
        song: _song(),
        lines: _lines,
        reference: ReferenceCheckResult(lines: _lines),
      ),
      isNull,
    );
    final noTime = [const LyricLine(text: 'a'), const LyricLine(text: 'b')];
    expect(
      await s.verifyWithAudio(
        settings: _settings,
        song: _song(),
        lines: noTime,
        reference: _ref(),
      ),
      isNull,
    );
    expect(client.calls, isEmpty);
    expect(created, isEmpty);
  });

  test('AiSettings: field mới đọc tuỳ chọn, mặc định bật, có trong toMap', () {
    expect(const AiSettings().verifyWithAudio, isTrue);
    expect(AiSettings.fromMap({'apiKey': 'k', 'model': 'm'}).verifyWithAudio, isTrue);
    expect(AiSettings.fromMap({'verifyWithAudio': false}).verifyWithAudio, isFalse);
    expect(AiSettings.fromMap({'verifyWithAudio': 'x'}).verifyWithAudio, isTrue);
    final round = AiSettings.fromMap(
        const AiSettings(apiKey: 'k', verifyWithAudio: false).toMap());
    expect(round.verifyWithAudio, isFalse);
    expect(const AiSettings().toMap(includeApiKey: false).containsKey('apiKey'), isFalse);
    expect(const AiSettings().copyWith(verifyWithAudio: false).verifyWithAudio, isFalse);
  });
}
