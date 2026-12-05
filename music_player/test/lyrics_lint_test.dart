import 'package:flutter_test/flutter_test.dart';
import 'package:music_player/core/ai/ai_settings.dart';
import 'package:music_player/core/ai/gemini_client.dart';
import 'package:music_player/features/library/domain/song.dart';
import 'package:music_player/features/lyrics/data/ai_lyrics_service.dart';
import 'package:music_player/features/lyrics/domain/lrc_parser.dart';
import 'package:music_player/features/lyrics/domain/lyrics_data.dart';
import 'package:music_player/features/lyrics/domain/lyrics_lint.dart';

class _FakeClient extends GeminiClient {
  _FakeClient(this.reply);
  final dynamic Function(String prompt) reply;
  int calls = 0;
  String? lastPrompt;

  @override
  Future<dynamic> generateJson({
    required AiSettings settings,
    required String prompt,
    String? systemInstruction,
    double temperature = 0.2,
    Duration? timeout,
  }) async {
    calls++;
    lastPrompt = prompt;
    return reply(prompt);
  }
}

Song _song() => Song(
      id: 's',
      title: 'Bài',
      artist: 'Ca sĩ',
      album: '',
      filePath: '/x.mp3',
      durationMs: 1000,
      addedAt: DateTime(2026),
    );

List<LyricLine> _lines(List<String> texts) => [
      for (var i = 0; i < texts.length; i++)
        LyricLine(time: Duration(seconds: i * 10), text: texts[i]),
    ];

void main() {
  group('isValidVietnameseSyllable', () {
    test('hợp lệ', () {
      for (final w in [
        'nghiêng', 'khuya', 'người', 'quyến', 'anh', 'em', 'yêu', 'tôi', 'gì',
        'giữ', 'gió', 'gìn', 'quỳnh', 'quanh', 'quê', 'huyền', 'nguyện', 'ghét',
        'kiếp', 'việc', 'nước', 'đường', 'uống', 'thuở', 'ngoài', 'khuất',
        'ơi', 'ừ', 'mãi', 'trời', 'Nhớ', 'KHÔNG', 'xuân', 'tuyệt', 'cười',
        'ỉa', 'khoẻ', 'thương', 'chẳng', 'kỳ',
      ]) {
        expect(isValidVietnameseSyllable(w), isTrue, reason: w);
      }
    });

    test('không hợp lệ', () {
      for (final w in [
        'ngiêng', // ng + i
        'khôg', // âm cuối g
        'kà', // k + a
        'tớc', // ơ + c
        'tàc', // vần tắc + thanh huyền
        'dzậy', // dz không phải phụ âm đầu
        'cề', // c + ê
        'gha', // gh + a
        'nghà', // ngh + a
        'máảy', // hai dấu thanh
        'xyz',
        'iên', // thiếu phụ âm đầu
      ]) {
        expect(isValidVietnameseSyllable(w), isFalse, reason: w);
      }
    });

    test('từ ASCII viết không dấu được xem như tiếng Việt', () {
      for (final w in ['nghieng', 'yeu', 'toi', 'khong', 'nguoi', 'thuong']) {
        expect(isValidVietnameseSyllable(w), isTrue, reason: w);
      }
      expect(isValidVietnameseSyllable('khog'), isFalse);
    });
  });

  group('lintLine', () {
    test('bắt từ lặp liền kề', () {
      final r = lintLine('anh anh yêu em');
      expect(r, hasLength(1));
      expect(r.single.kind, LyricIssueKind.repeatedWord);
      expect(r.single.wordIndex, 1);
      expect(r.single.word, 'anh');
      expect(lintLine('Yêu, yêu em nhiều').single.kind,
          LyricIssueKind.repeatedWord);
    });

    test('không bắt láy/điệp hợp lệ', () {
      for (final s in [
        'mãi mãi bên nhau',
        'dần dần xa',
        'la la la',
        'anh anh anh',
        'oh oh oh',
        'yeah yeah',
        'ơi ơi em ơi',
        'baby baby',
        'hey hey',
      ]) {
        expect(lintLine(s), isEmpty, reason: s);
      }
    });

    test('bắt âm tiết sai có dấu', () {
      final r = lintLine('Em ngiêng đầu dzậy');
      expect(r.map((e) => e.word), ['ngiêng', 'dzậy']);
      expect(r.every((e) => e.kind == LyricIssueKind.invalidSyllable), isTrue);
    });

    test('bắt tiếng Việt thiếu dấu bị hỏng (ASCII bắt đầu nh/ng/kh)', () {
      expect(lintLine('em khog con').single.word, 'khog');
    });

    test('không báo nhầm tiếng Anh, tên riêng, từ đệm, dấu câu', () {
      for (final s in [
        "I love you baby, don't go",
        'Oh yeah, oh yeah',
        'Tonight we dance in the rain',
        "Let it go, let it go",
        'Hello hello (ooh) - why',
        'Em đi cùng Taylor Swift',
        'Anh gặp Khan ở Paris',
        'Shape of you, strong and bright',
        'Night and day, through the fire',
        'Sài Gòn ơi, Hà Nội ơi',
        'I\'m so lonely, why why why',
        'Mmm, na na na',
        'Một mình anh đứng nhìn trời mưa rơi',
        'Tôi yêu em, yêu em mãi mãi',
        '... - ...',
        '',
      ]) {
        expect(lintLine(s), isEmpty, reason: s);
      }
    });

    test('câu tiếng Việt thông thường không bị báo nhầm', () {
      for (final s in [
        'Người ơi người ở đừng về, người ơi người ở đừng về',
        'Nắng ấm xa dần, rồi chiều tắt nắng',
        'Có những khi anh chợt nhớ về em, quanh quẩn đâu đây',
        'Thuở ban đầu lưu luyến ngàn năm, quyến luyến khuya sớm',
        'Mùa thu lá vàng rơi, tuyết trắng xoá nghiêng',
        'Giữ gìn kỷ niệm, giấc mơ xuyên qua huyền thoại',
        'Chiếc khăn piêu, nước mắt người ngoài khoé mi',
        'Uống cạn ly này, buồn vui chẳng quản',
        'Ngẫm nghĩ thương nhau, nghiệp duyên quắt quéo',
        'Yêu đương xuân hạ thu đông, bông hoa lung linh',
      ]) {
        expect(lintLine(s), isEmpty, reason: s);
      }
    });

    test('wordIndex bỏ qua token toàn dấu câu', () {
      final r = lintLine('em - anh anh');
      expect(r.single.wordIndex, 2);
    });
  });

  group('dedupeAdjacentLines', () {
    LyricLine l(int sec, String t) =>
        LyricLine(time: Duration(seconds: sec), text: t);

    test('trùng chữ và cách < 4s thì bỏ, bỏ qua hoa/thường/dấu câu', () {
      final out = dedupeAdjacentLines(
          [l(10, 'Anh yêu em'), l(12, 'anh yêu em!'), l(20, 'Câu khác')]);
      expect(out.map((e) => e.text), ['Anh yêu em', 'Câu khác']);
      expect(out.first.time, const Duration(seconds: 10));
    });

    test('điệp khúc cách xa được giữ', () {
      final out = dedupeAdjacentLines([l(10, 'Anh yêu em'), l(30, 'Anh yêu em')]);
      expect(out, hasLength(2));
    });

    test('dòng một từ và dòng không mốc được giữ', () {
      expect(dedupeAdjacentLines([l(10, 'Ooh'), l(11, 'Ooh')]), hasLength(2));
      expect(
        dedupeAdjacentLines([
          const LyricLine(text: 'Anh yêu em'),
          const LyricLine(text: 'Anh yêu em'),
        ]),
        hasLength(2),
      );
    });

    test('có mốc cắt: chỉ bỏ cặp trùng quanh mốc, giữ câu điệp hát nhanh ở chỗ khác', () {
      final out = dedupeAdjacentLines(
        [
          l(20, 'Anh ơi anh'), l(22, 'Anh ơi anh'), // điệp thật, xa mốc 60s
          l(58, 'Mưa rơi trên phố'), l(60, 'Mưa rơi trên phố'), // trùng do ghép đoạn
        ],
        boundaries: const [Duration(seconds: 60)],
      );
      expect(out.map((e) => e.time!.inSeconds), [20, 22, 58]);
    });

    test('ba dòng trùng liên tiếp chỉ còn một', () {
      final out = dedupeAdjacentLines(
          [l(10, 'Em ơi em'), l(11, 'Em ơi em'), l(12, 'Em ơi em')]);
      expect(out, hasLength(1));
    });
  });

  group('finalReview', () {
    const settings = AiSettings(apiKey: 'k');

    test('không gọi AI khi lời sạch', () async {
      final client = _FakeClient((_) => {'lines': []});
      final r = await AiLyricsService(client).finalReview(
        settings: settings,
        song: _song(),
        lines: _lines(['Anh yêu em', 'Mãi mãi bên nhau']),
      );
      expect(client.calls, 0);
      expect(r.remaining, isEmpty);
      expect(r.failed, isFalse);
    });

    test('chỉ gửi dòng lỗi + ngữ cảnh, ghép qua guard, giữ mốc', () async {
      final lines = _lines(['Dòng một', 'anh anh yêu em', 'Dòng ba', 'Dòng bốn']);
      final client = _FakeClient((_) => {
            'lines': [
              {'i': 1, 'text': 'anh yêu em'},
              // Chỉ số không được gửi: phải bị bỏ qua.
              {'i': 3, 'text': 'Dòng bốn đã bị đổi'},
            ]
          });
      final r = await AiLyricsService(client).finalReview(
        settings: settings,
        song: _song(),
        lines: lines,
      );
      expect(client.calls, 1);
      final p = client.lastPrompt!;
      expect(p, contains('anh anh yêu em'));
      expect(p, contains('Dòng một')); // prev
      expect(p, contains('Dòng ba')); // next
      expect(p, isNot(contains('Dòng bốn')));
      expect(r.lines[1].text, 'anh yêu em');
      expect(r.lines[3].text, 'Dòng bốn');
      expect(r.lines.map((e) => e.time), lines.map((e) => e.time));
      expect(r.fixedLines, 1);
      expect(r.remaining, isEmpty);
    });

    test('guard giữ đại từ AI lỡ đổi', () async {
      final client = _FakeClient((_) => {
            'lines': [
              {'i': 0, 'text': 'em em yêu anh'}
            ]
          });
      final r = await AiLyricsService(client).finalReview(
        settings: settings,
        song: _song(),
        lines: _lines(['anh anh yêu em']),
      );
      expect(r.lines.single.text, isNot(contains('anh em')));
      expect(r.lines.single.text.split(' ').first, 'anh');
    });

    test('AI lỗi: giữ nguyên bản, đánh dấu failed, còn vấn đề', () async {
      final client = _FakeClient((_) => throw const AiException('mạng lỗi'));
      final lines = _lines(['anh anh yêu em']);
      final r = await AiLyricsService(client).finalReview(
        settings: settings,
        song: _song(),
        lines: lines,
      );
      expect(r.failed, isTrue);
      expect(r.lines.single.text, 'anh anh yêu em');
      expect(r.remaining, hasLength(1));
    });

    test('vẫn còn vấn đề sau rà soát thì báo remaining', () async {
      final client = _FakeClient((_) => {
            'lines': [
              {'i': 0, 'text': 'anh anh yêu em'}
            ]
          });
      final r = await AiLyricsService(client).finalReview(
        settings: settings,
        song: _song(),
        lines: _lines(['anh anh yêu em']),
      );
      expect(r.fixedLines, 0);
      expect(r.remaining, hasLength(1));
    });
  });
  group('allowedRepeats (từ láy có trong LRC)', () {
    test('repeatedPairsIn lấy cặp lặp liền kề của bản LRC', () {
      expect(repeatedPairsIn(['Đẹp đẹp lắm, em ơi', 'Anh yêu em']), {'dep'});
    });

    test('lintLine không báo khi LRC cũng lặp, vẫn báo khi không', () {
      expect(lintLine('đẹp đẹp lắm'), hasLength(1));
      expect(lintLine('đẹp đẹp lắm', allowedRepeats: {'dep'}), isEmpty);
      expect(lintLine('anh anh yêu em', allowedRepeats: {'dep'}), hasLength(1));
    });

    test('finalReview không gọi AI khi từ lặp có trong LRC', () async {
      final client = _FakeClient((_) => {'lines': []});
      final r = await AiLyricsService(client).finalReview(
        settings: const AiSettings(apiKey: 'k'),
        song: _song(),
        lines: _lines(['Đẹp đẹp lắm']),
        referencePlain: const ['Đẹp đẹp lắm'],
      );
      expect(client.calls, 0);
      expect(r.remaining, isEmpty);
    });

    test('prompt rà soát dặn giữ từ láy có trong LRC', () async {
      final client = _FakeClient((_) => {'lines': []});
      await AiLyricsService(client).finalReview(
        settings: const AiSettings(apiKey: 'k'),
        song: _song(),
        lines: _lines(['anh anh yêu em']),
        referencePlain: const ['Anh yêu em'],
      );
      expect(client.lastPrompt, contains('từ láy/điệp từ có trong BẢN LRC'));
    });
  });

  group('proofreadLyricsWithLrcLib + đối chiếu LRC', () {
    test('AI cắt mất "mãi" -> bước đối chiếu bổ sung lại; có bản đồ thay đổi so với gốc', () async {
      final client = _FakeClient((_) => {
            'lines': [
              {'i': 0, 'text': 'Anh yêu em mãi'},
              {'i': 1, 'text': 'Trời mưa rơi'},
            ]
          });
      final entry = LyricsEntry(
        raw: formatLrc(_lines(['Anh yêu em mãi mãi', 'Trời mưa rơi'])),
        offsetMs: 0,
        useSynced: true,
        source: 'ai_gemini',
      );
      final r = await AiLyricsService(client).proofreadLyricsWithLrcLib(
        settings: const AiSettings(apiKey: 'k'),
        song: _song(),
        currentEntry: entry,
        referenceLyrics: 'Anh yêu em mãi mãi\nTrời mưa rơi',
      );
      expect(r.reference, isNotNull);
      expect(r.reference!.addedWordCount, 1);
      expect(parseLrc(r.entry.raw).lines.map((e) => e.text),
          ['Anh yêu em mãi mãi', 'Trời mưa rơi']);
      expect(r.changedLines, 0); // so với gốc không đổi gì
    });
  });
}
