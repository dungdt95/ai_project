import 'package:doctruyen/domain/reader/auto_scroll_logic.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AutoScrollLogic.clampSpeed', () {
    test('giữ nguyên giá trị hợp lệ trong khoảng min..max', () {
      expect(AutoScrollLogic.clampSpeed(50.0), 50.0);
      expect(AutoScrollLogic.clampSpeed(123.5), 123.5);
    });

    test('giữ nguyên đúng hai mốc biên minSpeed và maxSpeed', () {
      expect(
        AutoScrollLogic.clampSpeed(AutoScrollLogic.minSpeed),
        AutoScrollLogic.minSpeed,
      );
      expect(
        AutoScrollLogic.clampSpeed(AutoScrollLogic.maxSpeed),
        AutoScrollLogic.maxSpeed,
      );
    });

    test('kẹp giá trị nhỏ hơn minSpeed về minSpeed', () {
      expect(AutoScrollLogic.clampSpeed(9.9), AutoScrollLogic.minSpeed);
      expect(AutoScrollLogic.clampSpeed(0.0), AutoScrollLogic.minSpeed);
      expect(AutoScrollLogic.clampSpeed(-50.0), AutoScrollLogic.minSpeed);
    });

    test('kẹp giá trị lớn hơn maxSpeed về maxSpeed', () {
      expect(AutoScrollLogic.clampSpeed(200.1), AutoScrollLogic.maxSpeed);
      expect(AutoScrollLogic.clampSpeed(999.0), AutoScrollLogic.maxSpeed);
    });

    test('trả về defaultSpeed với NaN, infinity và negativeInfinity', () {
      expect(
        AutoScrollLogic.clampSpeed(double.nan),
        AutoScrollLogic.defaultSpeed,
      );
      expect(
        AutoScrollLogic.clampSpeed(double.infinity),
        AutoScrollLogic.defaultSpeed,
      );
      expect(
        AutoScrollLogic.clampSpeed(double.negativeInfinity),
        AutoScrollLogic.defaultSpeed,
      );
    });
  });

  group('AutoScrollLogic.increaseSpeed & decreaseSpeed', () {
    test('tăng từng bước và kẹp đúng tại maxSpeed', () {
      expect(AutoScrollLogic.increaseSpeed(50.0), 60.0);
      expect(
        AutoScrollLogic.increaseSpeed(AutoScrollLogic.maxSpeed - 5.0),
        AutoScrollLogic.maxSpeed,
      );
      expect(
        AutoScrollLogic.increaseSpeed(AutoScrollLogic.maxSpeed),
        AutoScrollLogic.maxSpeed,
      );
      expect(AutoScrollLogic.increaseSpeed(500.0), AutoScrollLogic.maxSpeed);
    });

    test('giảm từng bước và kẹp đúng tại minSpeed', () {
      expect(AutoScrollLogic.decreaseSpeed(50.0), 40.0);
      expect(
        AutoScrollLogic.decreaseSpeed(AutoScrollLogic.minSpeed + 5.0),
        AutoScrollLogic.minSpeed,
      );
      expect(
        AutoScrollLogic.decreaseSpeed(AutoScrollLogic.minSpeed),
        AutoScrollLogic.minSpeed,
      );
      expect(AutoScrollLogic.decreaseSpeed(-20.0), AutoScrollLogic.minSpeed);
    });

    test('xử lý giá trị không hữu hạn từ defaultSpeed khi tăng/giảm', () {
      expect(
        AutoScrollLogic.increaseSpeed(double.nan),
        AutoScrollLogic.defaultSpeed + AutoScrollLogic.speedStep,
      );
      expect(
        AutoScrollLogic.decreaseSpeed(double.infinity),
        AutoScrollLogic.defaultSpeed - AutoScrollLogic.speedStep,
      );
    });
  });

  group('AutoScrollLogic.stepOffsetPx', () {
    test('tính đúng quãng đường theo tốc độ và thời lượng', () {
      expect(AutoScrollLogic.stepOffsetPx(50.0, 250), closeTo(12.5, 1e-9));
      expect(AutoScrollLogic.stepOffsetPx(100.0, 1000), closeTo(100.0, 1e-9));
      expect(AutoScrollLogic.stepOffsetPx(10.0, 500), closeTo(5.0, 1e-9));
    });

    test('trả về 0.0 khi durationMs <= 0', () {
      expect(AutoScrollLogic.stepOffsetPx(50.0, 0), 0.0);
      expect(AutoScrollLogic.stepOffsetPx(50.0, -250), 0.0);
    });

    test('chuẩn hóa tốc độ ngoài biên trước khi tính bước cuộn', () {
      expect(
        AutoScrollLogic.stepOffsetPx(0.0, 1000),
        closeTo(AutoScrollLogic.minSpeed, 1e-9),
      );
      expect(
        AutoScrollLogic.stepOffsetPx(999.0, 1000),
        closeTo(AutoScrollLogic.maxSpeed, 1e-9),
      );
      expect(
        AutoScrollLogic.stepOffsetPx(double.nan, 1000),
        closeTo(AutoScrollLogic.defaultSpeed, 1e-9),
      );
    });
  });

  group('AutoScrollLogic.formatSpeedLabel', () {
    test('định dạng đúng các mốc chuẩn 0.2x, 1.0x, 4.0x', () {
      expect(AutoScrollLogic.formatSpeedLabel(10.0), '0.2x');
      expect(AutoScrollLogic.formatSpeedLabel(50.0), '1.0x');
      expect(AutoScrollLogic.formatSpeedLabel(200.0), '4.0x');
    });

    test('kẹp giá trị ngoài biên hoặc không hữu hạn trước khi định dạng', () {
      expect(AutoScrollLogic.formatSpeedLabel(-10.0), '0.2x');
      expect(AutoScrollLogic.formatSpeedLabel(500.0), '4.0x');
      expect(AutoScrollLogic.formatSpeedLabel(double.nan), '1.0x');
      expect(AutoScrollLogic.formatSpeedLabel(double.infinity), '1.0x');
    });
  });

  group('AutoScrollLogic.shouldKeepScreenOn', () {
    test('phủ đủ 4 tổ hợp (settingKeepScreenOn, autoScrolling)', () {
      expect(
        AutoScrollLogic.shouldKeepScreenOn(
          settingKeepScreenOn: false,
          autoScrolling: false,
        ),
        isFalse,
      );
      expect(
        AutoScrollLogic.shouldKeepScreenOn(
          settingKeepScreenOn: false,
          autoScrolling: true,
        ),
        isTrue,
      );
      expect(
        AutoScrollLogic.shouldKeepScreenOn(
          settingKeepScreenOn: true,
          autoScrolling: false,
        ),
        isTrue,
      );
      expect(
        AutoScrollLogic.shouldKeepScreenOn(
          settingKeepScreenOn: true,
          autoScrolling: true,
        ),
        isTrue,
      );
    });
  });

  group('AutoScrollLogic.onSingleTap', () {
    test('trả về stopAutoScroll khi đang cuộn và không tạm dừng', () {
      expect(
        AutoScrollLogic.onSingleTap(
          autoScrollActive: true,
          autoScrollPaused: false,
        ),
        ScrollGestureAction.stopAutoScroll,
      );
    });

    test('trả về toggleBars khi chưa bật hoặc đang tạm dừng', () {
      expect(
        AutoScrollLogic.onSingleTap(
          autoScrollActive: false,
          autoScrollPaused: false,
        ),
        ScrollGestureAction.toggleBars,
      );
      expect(
        AutoScrollLogic.onSingleTap(
          autoScrollActive: false,
          autoScrollPaused: true,
        ),
        ScrollGestureAction.toggleBars,
      );
      expect(
        AutoScrollLogic.onSingleTap(
          autoScrollActive: true,
          autoScrollPaused: true,
        ),
        ScrollGestureAction.toggleBars,
      );
    });
  });

  group('AutoScrollLogic.onDoubleTap', () {
    test('trả về none khi đang ở chế độ lật trang', () {
      for (final active in [false, true]) {
        for (final paused in [false, true]) {
          expect(
            AutoScrollLogic.onDoubleTap(
              pageMode: true,
              autoScrollActive: active,
              autoScrollPaused: paused,
            ),
            ScrollGestureAction.none,
          );
        }
      }
    });

    test('trả về none khi đang cuộn ở chế độ cuộn dọc', () {
      expect(
        AutoScrollLogic.onDoubleTap(
          pageMode: false,
          autoScrollActive: true,
          autoScrollPaused: false,
        ),
        ScrollGestureAction.none,
      );
    });

    test('trả về resumeAutoScroll khi đang tạm dừng ở chế độ cuộn dọc', () {
      expect(
        AutoScrollLogic.onDoubleTap(
          pageMode: false,
          autoScrollActive: true,
          autoScrollPaused: true,
        ),
        ScrollGestureAction.resumeAutoScroll,
      );
    });

    test('trả về startAutoScroll khi chưa bật cuộn ở chế độ cuộn dọc', () {
      expect(
        AutoScrollLogic.onDoubleTap(
          pageMode: false,
          autoScrollActive: false,
          autoScrollPaused: false,
        ),
        ScrollGestureAction.startAutoScroll,
      );
      expect(
        AutoScrollLogic.onDoubleTap(
          pageMode: false,
          autoScrollActive: false,
          autoScrollPaused: true,
        ),
        ScrollGestureAction.startAutoScroll,
      );
    });
  });
}
