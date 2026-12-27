import 'package:doctruyen/features/reader/reader_controls.dart';
import 'package:doctruyen/services/tts_audio_handler.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<double> barHeight(
    WidgetTester tester,
    TtsUiState? tts, {
    bool showAutoScroll = false,
    bool autoScrollActive = false,
    VoidCallback? onAutoScrollToggle,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: ReaderBottomBar(
              tts: tts,
              color: Colors.white,
              textColor: Colors.black,
              hasPrevious: true,
              hasNext: true,
              showAutoScroll: showAutoScroll,
              autoScrollActive: autoScrollActive,
              onAutoScrollToggle: onAutoScrollToggle,
              onPreviousChapter: () {},
              onNextChapter: () {},
              onPlayPause: () {},
              onPreviousSentence: () {},
              onNextSentence: () {},
              onStop: () {},
              onSpeedChanged: (_) {},
              onSleepTimer: () {},
              onVoiceSettings: () {},
            ),
          ),
        ),
      ),
    );
    return tester.getSize(find.byType(ReaderBottomBar)).height;
  }

  testWidgets('chừa chỗ đủ cho thanh điều khiển ở mọi trạng thái', (t) async {
    expect(
      await barHeight(t, null),
      lessThanOrEqualTo(ReaderBottomBar.maxContentHeight),
    );
    expect(
      await barHeight(t, const TtsUiState(chapterId: 1, loading: true)),
      lessThanOrEqualTo(ReaderBottomBar.maxContentHeight),
    );
    expect(
      await barHeight(t, const TtsUiState(chapterId: 1, playing: true)),
      lessThanOrEqualTo(ReaderBottomBar.maxContentHeight),
    );
  });

  testWidgets(
    'nút tự động cuộn chỉ hiện khi showAutoScroll = true và TTS không active',
    (t) async {
      await barHeight(t, null, showAutoScroll: false);
      expect(find.byTooltip('Tự động cuộn'), findsNothing);

      await barHeight(
        t,
        const TtsUiState(chapterId: 1, playing: true),
        showAutoScroll: true,
      );
      expect(find.byTooltip('Tự động cuộn'), findsNothing);

      var tapped = 0;
      final height = await barHeight(
        t,
        null,
        showAutoScroll: true,
        autoScrollActive: true,
        onAutoScrollToggle: () => tapped++,
      );
      expect(height, lessThanOrEqualTo(ReaderBottomBar.maxContentHeight));
      expect(find.byTooltip('Tự động cuộn'), findsOneWidget);

      await t.tap(find.byTooltip('Tự động cuộn'));
      await t.pump();
      expect(tapped, 1);
    },
  );

  testWidgets(
    'không tràn và vẫn <= maxContentHeight khi showAutoScroll = true trên 360dp',
    (t) async {
      t.view.physicalSize = const Size(360, 640);
      t.view.devicePixelRatio = 1.0;
      addTearDown(() {
        t.view.resetPhysicalSize();
        t.view.resetDevicePixelRatio();
      });

      final height = await barHeight(t, null, showAutoScroll: true);
      expect(t.takeException(), isNull);
      expect(height, lessThanOrEqualTo(ReaderBottomBar.maxContentHeight));
    },
  );
}
