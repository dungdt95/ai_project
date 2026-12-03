/// Nguồn thời gian có thể thay thế khi test.
abstract class Clock {
  int nowMs();
  DateTime now();
}

class SystemClock implements Clock {
  const SystemClock();

  @override
  int nowMs() => DateTime.now().millisecondsSinceEpoch;

  @override
  DateTime now() => DateTime.now();
}
