import 'package:doctruyen/core/theme/app_theme.dart';
import 'package:doctruyen/domain/models/reading_settings.dart';
import 'package:doctruyen/domain/reader/auto_scroll_logic.dart';
import 'package:doctruyen/features/reader/auto_scroll_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget buildSubject({
    double speed = AutoScrollLogic.defaultSpeed,
    bool paused = false,
    bool expanded = false,
    ReaderThemeId themeId = ReaderThemeId.light,
    VoidCallback? onDecrease,
    VoidCallback? onIncrease,
    ValueChanged<double>? onSpeedChanged,
    VoidCallback? onTogglePause,
    VoidCallback? onStop,
  }) {
    final palette = ReaderPalette.of(themeId);
    return MaterialApp(
      theme: AppTheme.build(palette.brightness),
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
            child: AutoScrollBar(
              speed: speed,
              paused: paused,
              expanded: expanded,
              palette: palette,
              onDecrease: onDecrease ?? () {},
              onIncrease: onIncrease ?? () {},
              onSpeedChanged: onSpeedChanged ?? (_) {},
              onTogglePause: onTogglePause ?? () {},
              onStop: onStop ?? () {},
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('hiển thị nhãn tốc độ và gọi đúng callback khi bấm các nút', (
    t,
  ) async {
    var decreased = 0;
    var increased = 0;
    var toggled = 0;
    var stopped = 0;

    await t.pumpWidget(
      buildSubject(
        speed: 50.0,
        paused: false,
        expanded: false,
        onDecrease: () => decreased++,
        onIncrease: () => increased++,
        onTogglePause: () => toggled++,
        onStop: () => stopped++,
      ),
    );

    expect(find.text('1.0x'), findsOneWidget);
    expect(find.byIcon(Icons.pause), findsOneWidget);
    expect(find.byIcon(Icons.play_arrow), findsNothing);

    await t.tap(find.byTooltip('Giảm tốc độ'));
    await t.tap(find.byTooltip('Tăng tốc độ'));
    await t.tap(find.byTooltip('Tạm dừng cuộn'));
    await t.tap(find.byTooltip('Tắt tự động cuộn'));
    await t.pump();

    expect(decreased, 1);
    expect(increased, 1);
    expect(toggled, 1);
    expect(stopped, 1);
  });

  testWidgets('hiển thị nút Tiếp tục khi paused = true và gọi onTogglePause', (
    t,
  ) async {
    var toggled = 0;
    await t.pumpWidget(
      buildSubject(paused: true, onTogglePause: () => toggled++),
    );

    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    expect(find.byIcon(Icons.pause), findsNothing);

    await t.tap(find.byTooltip('Tiếp tục cuộn'));
    await t.pump();

    expect(toggled, 1);
  });

  testWidgets('vô hiệu hóa nút - tại minSpeed và nút + tại maxSpeed', (
    t,
  ) async {
    var decreased = 0;
    var increased = 0;

    await t.pumpWidget(
      buildSubject(
        speed: AutoScrollLogic.minSpeed,
        onDecrease: () => decreased++,
        onIncrease: () => increased++,
      ),
    );

    expect(find.text('0.2x'), findsOneWidget);
    final decAtMin = t.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.remove),
    );
    final incAtMin = t.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.add),
    );
    expect(decAtMin.onPressed, isNull);
    expect(incAtMin.onPressed, isNotNull);

    await t.tap(find.byIcon(Icons.remove));
    await t.tap(find.byIcon(Icons.add));
    expect(decreased, 0);
    expect(increased, 1);

    await t.pumpWidget(
      buildSubject(
        speed: AutoScrollLogic.maxSpeed,
        onDecrease: () => decreased++,
        onIncrease: () => increased++,
      ),
    );

    expect(find.text('4.0x'), findsOneWidget);
    final decAtMax = t.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.remove),
    );
    final incAtMax = t.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.add),
    );
    expect(decAtMax.onPressed, isNotNull);
    expect(incAtMax.onPressed, isNull);

    await t.tap(find.byIcon(Icons.add));
    await t.tap(find.byIcon(Icons.remove));
    expect(increased, 1);
    expect(decreased, 1);
  });

  testWidgets('kẹp tốc độ ngoài biên khi render nhãn và trạng thái nút', (
    t,
  ) async {
    await t.pumpWidget(buildSubject(speed: -10.0));
    expect(find.text('0.2x'), findsOneWidget);
    expect(
      t
          .widget<IconButton>(find.widgetWithIcon(IconButton, Icons.remove))
          .onPressed,
      isNull,
    );

    await t.pumpWidget(buildSubject(speed: 999.0));
    expect(find.text('4.0x'), findsOneWidget);
    expect(
      t
          .widget<IconButton>(find.widgetWithIcon(IconButton, Icons.add))
          .onPressed,
      isNull,
    );
  });

  testWidgets(
    'ẩn Slider khi expanded = false và hiện Slider khi expanded = true',
    (t) async {
      await t.pumpWidget(buildSubject(expanded: false));
      expect(find.byType(Slider), findsNothing);
      expect(find.text('Tốc độ cuộn'), findsNothing);

      double? changedSpeed;
      await t.pumpWidget(
        buildSubject(
          expanded: true,
          speed: 50.0,
          onSpeedChanged: (v) => changedSpeed = v,
        ),
      );

      expect(find.byType(Slider), findsOneWidget);
      expect(find.text('Tốc độ cuộn'), findsOneWidget);
      expect(find.text('0.2x'), findsOneWidget);
      expect(find.text('4.0x'), findsOneWidget);

      await t.drag(find.byType(Slider), const Offset(80, 0));
      await t.pump();

      expect(changedSpeed, isNotNull);
      expect(changedSpeed!, greaterThan(50.0));
      expect(changedSpeed!, lessThanOrEqualTo(AutoScrollLogic.maxSpeed));
    },
  );

  testWidgets(
    'không tràn bố cục ở màn 360x640 dp cho cả dạng gọn và mở rộng trên 4 theme',
    (t) async {
      t.view.physicalSize = const Size(360, 640);
      t.view.devicePixelRatio = 1.0;
      addTearDown(() {
        t.view.resetPhysicalSize();
        t.view.resetDevicePixelRatio();
      });

      for (final themeId in ReaderThemeId.values) {
        for (final expanded in [false, true]) {
          await t.pumpWidget(
            buildSubject(expanded: expanded, themeId: themeId, speed: 120.0),
          );
          expect(t.takeException(), isNull);
          final size = t.getSize(find.byType(AutoScrollBar));
          expect(size.width, lessThanOrEqualTo(360.0));
        }
      }
    },
  );
}
