import 'package:flutter_test/flutter_test.dart';
import 'package:kids_video_english/domain/logic/video_progress_policy.dart';

void main() {
  bool w(int pos, int dur, {bool completed = false}) =>
      VideoProgressPolicy.isWatched(
        position: Duration(seconds: pos),
        duration: Duration(seconds: dur),
        completed: completed,
      );

  test('đạt đúng 80% → đã xem', () => expect(w(80, 100), isTrue));
  test('79% → chưa', () => expect(w(79, 100), isFalse));
  test('duration = 0 → chưa', () => expect(w(5, 0), isFalse));
  test('duration = 0 nhưng completed → đã xem', () {
    expect(w(0, 0, completed: true), isTrue);
  });
  test('position vượt duration → đã xem', () => expect(w(120, 100), isTrue));
  test(
    'completed ghi đè ngưỡng',
    () => expect(w(1, 100, completed: true), isTrue),
  );
}
