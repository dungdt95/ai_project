import 'package:flutter_test/flutter_test.dart';
import 'package:music_player/core/audio/playback_speed.dart';

void main() {
  test('clampSpeed giới hạn 0.5–2.0 và xử lý giá trị lạ', () {
    expect(clampSpeed(0.1), 0.5);
    expect(clampSpeed(5), 2.0);
    expect(clampSpeed(1.25), 1.25);
    expect(clampSpeed(double.nan), 1.0);
    expect(clampSpeed(-1), 1.0);
  });

  test('speedLabel', () {
    expect(speedLabel(1.0), '1.0x');
    expect(speedLabel(0.75), '0.75x');
    expect(speedLabel(1.5), '1.5x');
    expect(speedLabel(2), '2.0x');
  });

  test('mọi mức có sẵn nằm trong khoảng hỗ trợ', () {
    for (final s in playbackSpeeds) {
      expect(clampSpeed(s), s);
    }
  });
}
