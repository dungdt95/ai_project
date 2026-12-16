import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../domain/models/quiz_models.dart';
import '../../../domain/models/video_topic.dart';
import '../../../services/audio_service.dart';
import '../logic/attempt_tracker.dart';

/// Luồng chung cho 3 game "chọn 1 trong 3": chấm đúng/sai, khóa chạm, khen/gợi ý,
/// rồi gọi `onRoundDone`. State của game chỉ lo phần hiển thị.
mixin PickRoundMixin<T extends StatefulWidget> on State<T> {
  static const successDelay = Duration(milliseconds: 1100);
  static const wrongLock = Duration(milliseconds: 450);

  QuizRound get quizRound;
  AudioService get audioService;
  ValueChanged<RoundOutcome> get onRoundDone;

  /// Tên instruction đọc đầu vòng (null = chỉ đọc từ).
  String? get introInstruction;

  /// Lấy tệp audio của từ (null → TTS).
  MediaSource? audioOf(TopicWord word);

  final AttemptTracker tracker = AttemptTracker();
  bool inputLocked = false;
  String? lastWrongId;
  int wrongTick = 0;
  Timer? _timer;
  int _announceToken = 0;

  TopicWord get target {
    final t = quizRound.target;
    if (t == null) {
      throw StateError('Vòng chọn phải có từ đích.');
    }
    return t;
  }

  /// Hiệu ứng riêng khi chọn đúng (nổ bóng, Momo ăn...).
  void onCorrectPicked(TopicWord word) {}

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(announce());
    });
  }

  /// Đọc lại đề: instruction (nếu có) rồi từ đích.
  Future<void> announce() async {
    final token = ++_announceToken;
    final intro = introInstruction;
    if (intro != null) {
      await audioService.playInstruction(intro);
      if (!mounted || token != _announceToken) return;
    }
    await audioService.speakWord(target, audioOf(target));
  }

  void pick(TopicWord word) {
    if (inputLocked) return;
    _timer?.cancel();
    if (word.id == target.id) {
      tracker.recordCorrect();
      inputLocked = true;
      _announceToken++;
      setState(() {});
      onCorrectPicked(word);
      unawaited(audioService.praise());
      final outcome = tracker.outcome;
      _timer = Timer(successDelay, () {
        if (mounted) onRoundDone(outcome);
      });
    } else {
      tracker.recordWrong();
      inputLocked = true;
      lastWrongId = word.id;
      wrongTick++;
      _announceToken++;
      setState(() {});
      unawaited(audioService.tryAgain());
      _timer = Timer(wrongLock, () {
        if (mounted) setState(() => inputLocked = false);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
