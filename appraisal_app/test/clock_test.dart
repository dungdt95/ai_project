import 'package:appraisal_app/core/utils/clock.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fakes.dart';

void main() {
  test('SystemClock trả thời gian hiện tại', () {
    final before = DateTime.now().millisecondsSinceEpoch;
    final ms = const SystemClock().nowMs();
    expect(ms, greaterThanOrEqualTo(before));
  });

  test('FakeClock tiến theo ý muốn', () {
    final c = FakeClock(DateTime(2026, 1, 1));
    final start = c.nowMs();
    c.advance(const Duration(seconds: 5));
    expect(c.nowMs() - start, 5000);
    expect(c.now().second, 5);
  });
}
