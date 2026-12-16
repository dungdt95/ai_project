/// Quy tắc đánh dấu "đã xem video" (Q14).
class VideoProgressPolicy {
  const VideoProgressPolicy._();

  static const double watchedThreshold = 0.8;

  static bool isWatched({
    required Duration position,
    required Duration duration,
    bool completed = false,
  }) {
    if (completed) return true;
    if (duration <= Duration.zero) return false;
    return position.inMicroseconds / duration.inMicroseconds >=
        watchedThreshold;
  }
}
