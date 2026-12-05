import 'package:flutter_test/flutter_test.dart';
import 'package:music_player/core/audio/play_count_tracker.dart';

void main() {
  late List<String> counted;
  late PlayCountTracker t;

  setUp(() {
    counted = [];
    t = PlayCountTracker(onCounted: counted.add);
  });

  /// Phát liên tục từ [from] đến [to] giây, mỗi tick 0.2s như positionStream.
  void play(double from, double to) {
    for (var ms = (from * 1000).round(); ms <= (to * 1000).round(); ms += 200) {
      t.onPosition(Duration(milliseconds: ms));
    }
  }

  test('lướt qua dưới 30s không đếm', () {
    t.onSongChanged('a', duration: const Duration(minutes: 4));
    play(0, 20);
    expect(counted, isEmpty);
  });

  test('bài dài đếm khi nghe đủ 30s, chỉ 1 lần', () {
    t.onSongChanged('a', duration: const Duration(minutes: 4));
    play(0, 29);
    expect(counted, isEmpty);
    play(29, 120);
    expect(counted, ['a']);
  });

  test('bài 40s đếm ở mốc 50% (20s)', () {
    t.onSongChanged('a', duration: const Duration(seconds: 40));
    play(0, 19);
    expect(counted, isEmpty);
    play(19, 21);
    expect(counted, ['a']);
  });

  test('độ dài biết muộn qua onDuration vẫn áp dụng mốc 50%', () {
    t.onSongChanged('a');
    t.onDuration(const Duration(seconds: 20));
    play(0, 11);
    expect(counted, ['a']);
  });

  test('tua tới giữa bài không tính là đã nghe', () {
    t.onSongChanged('a', duration: const Duration(minutes: 4));
    play(0, 3);
    t.onPosition(const Duration(minutes: 2)); // tua
    play(120, 125);
    expect(counted, isEmpty);
  });

  test('đổi bài đặt lại bộ đếm; cùng id gọi lại không đặt lại', () {
    t.onSongChanged('a', duration: const Duration(minutes: 4));
    play(0, 20);
    t.onSongChanged('a', duration: const Duration(minutes: 4));
    play(20, 40);
    expect(counted, ['a']);

    t.onSongChanged('b', duration: const Duration(minutes: 4));
    play(0, 20);
    expect(counted, ['a']);
    play(20, 40);
    expect(counted, ['a', 'b']);
  });

  test('repeat-one: vị trí quay về đầu sau khi đã đếm thì đếm lượt mới', () {
    t.onSongChanged('a', duration: const Duration(seconds: 40));
    play(0, 40); // đếm lần 1 ở 20s
    expect(counted, ['a']);
    play(0, 40); // nhảy về 0 -> phát lại, đếm lần 2
    expect(counted, ['a', 'a']);
    play(0, 40);
    expect(counted, ['a', 'a', 'a']);
  });

  test('chưa đếm mà tua về đầu thì không đếm sớm', () {
    t.onSongChanged('a', duration: const Duration(minutes: 4));
    play(0, 10);
    t.onPosition(Duration.zero);
    play(0, 10);
    // 10s + 10s < 30s
    expect(counted, isEmpty);
  });

  test('sau khi đã đếm, tua lùi giữa bài không mở lượt mới', () {
    t.onSongChanged('a', duration: const Duration(minutes: 4));
    play(0, 40);
    expect(counted, ['a']);
    t.onPosition(const Duration(seconds: 10));
    play(10, 100);
    expect(counted, ['a']);
  });

  test('không còn bài hiện tại thì bỏ qua vị trí', () {
    t.onSongChanged(null);
    play(0, 100);
    expect(counted, isEmpty);
  });
}
