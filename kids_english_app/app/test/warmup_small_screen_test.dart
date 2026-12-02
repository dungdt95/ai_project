import 'package:be_vui_tieng_anh/data/languages.dart';
import 'package:be_vui_tieng_anh/data/models.dart';
import 'package:be_vui_tieng_anh/features/activities/warmup_activity.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Điện thoại nhỏ để ngang: vùng nội dung bài học chỉ còn ~200–300dp chiều cao.
/// Nút "I'm Ready!" phải luôn nằm trọn trong màn hình và bấm được (không bị tràn/cắt).
void main() {
  const lesson = Lesson(id: 'l1', order: 1, newWords: [], sentenceId: null, steps: [], parentTip: null);

  for (final size in const [Size(568, 200), Size(640, 260), Size(1280, 700)]) {
    for (final lang in kSupportedLanguages) {
      testWidgets('vùng ${size.width.toInt()}x${size.height.toInt()} (${lang.code}): thấy và bấm được nút Ready',
          (tester) async {
        var finished = 0;
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox.fromSize(
                size: size,
                child: WarmupActivity(
                  lesson: lesson,
                  lang: lang,
                  onFinished: () => finished++,
                  playAudio: (path, text, {viText}) {},
                ),
              ),
            ),
          ),
        ));
        await tester.pump(const Duration(seconds: 2)); // chờ hiệu ứng xuất hiện của nút

        expect(tester.takeException(), isNull, reason: 'không được tràn khung (RenderFlex overflow)');

        final button = find.text(lang.prompts.readyButton);
        expect(button, findsOneWidget);
        final rect = tester.getRect(button);
        expect(rect.top >= 0 && rect.bottom <= size.height, isTrue, reason: 'nút nằm ngoài vùng hiển thị: $rect');

        await tester.tap(button);
        expect(finished, 1);
      });
    }
  }
}
