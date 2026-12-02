import 'package:be_vui_tieng_anh/data/languages.dart';
import 'package:be_vui_tieng_anh/data/models.dart';
import 'package:be_vui_tieng_anh/features/activities/balloon_pop_activity.dart';
import 'package:be_vui_tieng_anh/features/activities/celebrate_activity.dart';
import 'package:be_vui_tieng_anh/features/activities/discover_activity.dart';
import 'package:be_vui_tieng_anh/features/activities/drag_drop_activity.dart';
import 'package:be_vui_tieng_anh/features/activities/feed_momo_activity.dart';
import 'package:be_vui_tieng_anh/features/activities/memory_match_activity.dart';
import 'package:be_vui_tieng_anh/features/activities/repeat_record_activity.dart';
import 'package:be_vui_tieng_anh/features/activities/simon_says_activity.dart';
import 'package:be_vui_tieng_anh/features/activities/speech_capture.dart';
import 'package:be_vui_tieng_anh/features/activities/tap_find_activity.dart';
import 'package:be_vui_tieng_anh/features/activities/warmup_activity.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Bố cục mọi màn hoạt động ở nhiều cỡ màn hình (vùng nội dung bên dưới thanh tiêu đề bài học).
/// Yêu cầu: không tràn khung, nút chính nằm trọn trong vùng hiển thị (không phải cuộn mới thấy).
const sizes = <Size>[
  Size(568, 260), // điện thoại nhỏ để ngang (iPhone SE 1 / Android 5")
  Size(640, 300), // điện thoại phổ thông nhỏ
  Size(1280, 640), // máy tính bảng
];

class _NoMic implements SpeechCapture {
  @override
  Future<bool> ensurePermission() async => false;
  @override
  Future<void> start(void Function(double dbfs) onLevel) async {}
  @override
  Future<String?> stop() async => null;
  @override
  Future<void> playBack(String path) async {}
  @override
  Future<void> dispose() async {}
}

List<Word> wordsFor(LanguageConfig lang) {
  final texts = lang.code == 'ja'
      ? ['アイスクリーム', 'しょうぼうしゃ', 'ヘリコプター', 'てんとうむし', 'おばあちゃん', 'パイナップル']
      : ['Strawberry', 'Ice cream', 'Helicopter', 'Fire truck', 'Grandmother', 'Watermelon'];
  return [
    for (var i = 0; i < texts.length; i++)
      Word(
        id: 'w$i',
        text: texts[i],
        image: '',
        audio: '',
        sentence: lang.code == 'ja' ? '${texts[i]}が だいすき！ わくわく するね！' : 'I really love my big ${texts[i]} so much!',
        sentenceAudio: '',
        vi: 'Nghĩa tiếng Việt khá dài của từ',
        reading: lang.code == 'ja' ? 'romaji reading' : null,
      ),
  ];
}

final commands = [
  for (var i = 0; i < 2; i++)
    Command(id: 'c$i', text: 'Stretch up tall like a giraffe and touch the sky!', image: '', audio: ''),
];

void ignore(String? p, String t) {}
void ignoreVi(String? p, String t, {String? viText}) {}

/// Dựng một hoạt động trong khung [size]; trả về danh sách lỗi bố cục.
Future<void> pumpIn(WidgetTester tester, Size size, Widget child) async {
  await tester.binding.setSurfaceSize(Size(size.width, size.height + 100));
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: Align(
        alignment: Alignment.topLeft,
        child: SizedBox.fromSize(size: size, child: child),
      ),
    ),
  ));
  await tester.pump(const Duration(milliseconds: 1500));
}

void expectVisible(WidgetTester tester, Finder f, Size size, String what) {
  expect(f, findsWidgets, reason: 'không thấy $what');
  final r = tester.getRect(f.first);
  expect(r.top >= -0.5 && r.bottom <= size.height + 0.5 && r.left >= -0.5 && r.right <= size.width + 0.5, isTrue,
      reason: '$what nằm ngoài vùng hiển thị $size: $r');
}

void main() {
  for (final size in sizes) {
    for (final lang in kSupportedLanguages) {
      final tag = '${size.width.toInt()}x${size.height.toInt()} ${lang.code}';
      final words = wordsFor(lang);
      final p = lang.prompts;

      testWidgets('Warmup $tag', (t) async {
        await pumpIn(
            t,
            size,
            WarmupActivity(
                lesson: const Lesson(id: 'l', order: 1, newWords: [], sentenceId: null, steps: [], parentTip: null),
                lang: lang,
                onFinished: () {},
                playAudio: ignoreVi));
        expect(t.takeException(), isNull);
        expectVisible(t, find.text(p.readyButton), size, 'nút Ready');
      });

      testWidgets('Discover $tag', (t) async {
        await pumpIn(
            t,
            size,
            DiscoverActivity(
                words: words.take(3).toList(),
                baseDir: null,
                lang: lang,
                showViHint: true,
                onFinished: () {},
                playAudio: ignoreVi));
        expect(t.takeException(), isNull);
      });

      testWidgets('TapFind $tag', (t) async {
        await pumpIn(
            t,
            size,
            TapFindActivity(
                words: words,
                allTopicWords: words,
                rounds: 6,
                baseDir: null,
                lang: lang,
                onWordAttempt: (_, _) {},
                onFinished: () {},
                playAudio: ignore));
        expect(t.takeException(), isNull);
      });

      testWidgets('MemoryMatch $tag', (t) async {
        await pumpIn(
            t,
            size,
            MemoryMatchActivity(
                words: words.take(3).toList(), baseDir: null, lang: lang, onFinished: () {}, playAudio: ignore));
        expect(t.takeException(), isNull);
      });

      testWidgets('DragDrop $tag', (t) async {
        await pumpIn(
            t,
            size,
            DragDropActivity(
                words: words.take(4).toList(),
                baseDir: null,
                lang: lang,
                onWordAttempt: (_, _) {},
                onFinished: () {},
                playAudio: ignore));
        expect(t.takeException(), isNull);
        expectVisible(t, find.text(p.dropHere), size, 'hộp thả');
      });

      testWidgets('RepeatRecord $tag', (t) async {
        await pumpIn(
            t,
            size,
            RepeatRecordActivity(
                words: words.take(2).toList(),
                baseDir: null,
                lang: lang,
                capture: _NoMic(),
                onFinished: () {},
                playAudio: (_, _) async {}));
        expect(t.takeException(), isNull);
        expectVisible(t, find.byKey(const Key('repeat_record_mic')), size, 'nút micro');
      });

      testWidgets('SimonSays $tag', (t) async {
        await pumpIn(
            t, size, SimonSaysActivity(commands: commands, baseDir: null, lang: lang, onFinished: () {}, playAudio: ignore));
        expect(t.takeException(), isNull);
        expectVisible(t, find.text(p.simonDone), size, 'nút "I did it!"');
      });

      testWidgets('Celebrate $tag', (t) async {
        await pumpIn(
            t,
            size,
            CelebrateActivity(
                stickerPath: 'images/stickers/x.png', baseDir: null, lang: lang, onFinished: () {}, playAudio: ignoreVi));
        expect(t.takeException(), isNull);
        expectVisible(t, find.text(p.finishButton), size, 'nút Finish');
      });

      testWidgets('BalloonPop $tag', (t) async {
        await pumpIn(
            t,
            size,
            BalloonPopActivity(
                words: words,
                allTopicWords: words,
                baseDir: null,
                lang: lang,
                onWordAttempt: (_, _) {},
                onFinished: () {},
                playAudio: ignore));
        expect(t.takeException(), isNull);
        expectVisible(t, find.byKey(const Key('balloon_speaker')), size, 'nút loa');
      });

      testWidgets('FeedMomo $tag', (t) async {
        await pumpIn(
            t,
            size,
            FeedMomoActivity(
                words: words.take(4).toList(),
                baseDir: null,
                lang: lang,
                onWordAttempt: (_, _) {},
                onFinished: () {},
                playAudio: ignore));
        expect(t.takeException(), isNull);
      });
    }
  }
}
