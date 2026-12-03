import 'package:cooking_app/core/utils/time_format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('formatClock', () {
    expect(formatClock(0), '00:00');
    expect(formatClock(65), '01:05');
    expect(formatClock(3725), '1:02:05');
    expect(formatClock(-5), '00:00');
  });

  test('formatDurationVi', () {
    expect(formatDurationVi(30), '30 giây');
    expect(formatDurationVi(300), '5 phút');
    expect(formatDurationVi(90), '1 phút 30 giây');
    expect(formatDurationVi(3900), '1 giờ 5 phút');
  });
}
