import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../data/audio/audio_player_service.dart' show AudioPlayException;
import '../../data/audio/exam_audio_player.dart';
import '../../data/exam/ab_loop.dart';

/// Trạng thái phát audio nghe hiểu trong phòng thi (vị trí, tốc độ, lặp A–B) trên [ExamAudioPlayer].
/// Quy tắc "Thi thật chỉ 1 lần" nằm ở engine; lớp này chỉ điều khiển trình phát.
class ExamAudioController extends ChangeNotifier {
  ExamAudioController(this._player) {
    _subs = [
      _player.positionStream.listen(_onPosition),
      _player.durationStream.listen((d) {
        duration = d ?? Duration.zero;
        notifyListeners();
      }),
      _player.playingStream.listen((v) {
        playing = v;
        notifyListeners();
      }),
      _player.completedStream.listen((v) {
        completed = v;
        if (v) playing = false;
        notifyListeners();
      }),
    ];
  }

  final ExamAudioPlayer _player;
  late final List<StreamSubscription<Object?>> _subs;
  final AbLoop ab = AbLoop();
  String? _loadedPath;
  bool _disposed = false;

  Duration position = Duration.zero, duration = Duration.zero;
  bool playing = false, completed = false;
  double speed = 1.0;

  static const speeds = [0.75, 1.0, 1.25];

  void _onPosition(Duration p) {
    position = p;
    final target = ab.seekTarget(p);
    if (target != null) _player.seek(target).ignore();
    notifyListeners();
  }

  /// Phát [path] từ đầu (hoặc tiếp tục nếu đang tạm dừng cùng file). Trả `null` nếu OK, ngược lại là lỗi tiếng Việt.
  Future<String?> play(String path, {bool restart = false}) async {
    try {
      if (_loadedPath != path) {
        await _player.load(path);
        _loadedPath = path;
        ab.clear();
        position = Duration.zero;
        await _player.setSpeed(speed);
      } else if (restart || completed) {
        await _player.seek(Duration.zero);
      }
      completed = false;
      await _player.play();
      return null;
    } on AudioPlayException catch (e) {
      return e.message;
    } on Object {
      return 'Không phát được âm thanh.';
    }
  }

  Future<void> pause() => _player.pause();

  Future<void> seek(Duration p) async {
    final max = duration;
    final t = p < Duration.zero ? Duration.zero : (max > Duration.zero && p > max ? max : p);
    await _player.seek(t);
  }

  Future<void> setSpeed(double v) async {
    speed = v;
    notifyListeners();
    await _player.setSpeed(v);
  }

  void markAb() {
    ab.tapMark(position);
    notifyListeners();
  }

  /// Dừng và quên file đang nạp (khi đổi câu/phần).
  Future<void> reset() async {
    _loadedPath = null;
    ab.clear();
    position = Duration.zero;
    duration = Duration.zero;
    playing = false;
    completed = false;
    try {
      await _player.stop();
    } on Object {
      // dừng không được cũng không sao
    }
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final s in _subs) {
      s.cancel();
    }
    _player.dispose().ignore();
    super.dispose();
  }
}
