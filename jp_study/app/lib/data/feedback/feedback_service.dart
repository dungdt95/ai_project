import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

/// Âm thanh hiệu ứng (file trong `assets/sfx/`, sinh bởi `tools/sfx/gen_sfx.mjs`).
enum Sfx {
  ting('assets/sfx/ting.wav'),
  bup('assets/sfx/bup.wav'),
  fanfare('assets/sfx/fanfare.wav');

  const Sfx(this.asset);

  final String asset;
}

enum HapticKind { light, medium, heavy }

/// Phản hồi tức thì khi học (M6.2): âm thanh + rung, tôn trọng cài đặt tắt âm/rung.
/// Tách interface để test dùng bản giả (DEV_RULES §2.5). Mọi hàm không ném lỗi, không chặn UI.
abstract interface class FeedbackService {
  void correct();

  void wrong();

  void sessionDone();

  /// Chạm mốc combo [n] (5, 10, 15, …).
  void comboMilestone(int n);

  Future<void> dispose();
}

abstract interface class SfxPlayer {
  Future<void> play(Sfx sfx);

  Future<void> dispose();
}

abstract interface class Haptics {
  Future<void> vibrate(HapticKind kind);
}

/// Bản thật: phát asset bằng 1 `AudioPlayer` riêng (không tranh với `AudioPlayerService` của audio gói).
class JustAudioSfxPlayer implements SfxPlayer {
  AudioPlayer? _player;

  @override
  Future<void> play(Sfx sfx) async {
    try {
      final player = _player ??= AudioPlayer();
      await player.setAsset(sfx.asset);
      player.play().ignore();
    } on Object {
      // Không phát được âm hiệu ứng thì bỏ qua, không làm hỏng luồng học.
    }
  }

  @override
  Future<void> dispose() async {
    final p = _player;
    _player = null;
    await p?.dispose();
  }
}

class FlutterHaptics implements Haptics {
  const FlutterHaptics();

  @override
  Future<void> vibrate(HapticKind kind) async {
    try {
      await switch (kind) {
        HapticKind.light => HapticFeedback.lightImpact(),
        HapticKind.medium => HapticFeedback.mediumImpact(),
        HapticKind.heavy => HapticFeedback.heavyImpact(),
      };
    } on Object {
      // Thiết bị không hỗ trợ rung.
    }
  }
}

class DeviceFeedbackService implements FeedbackService {
  DeviceFeedbackService({
    required this.soundEnabled,
    required this.hapticEnabled,
    required this.sfx,
    this.haptics = const FlutterHaptics(),
  });

  /// Đọc cài đặt tại thời điểm phát (đổi trong Cài đặt có hiệu lực ngay).
  final bool Function() soundEnabled, hapticEnabled;
  final SfxPlayer sfx;
  final Haptics haptics;

  void _emit(Sfx sound, HapticKind kind) {
    if (soundEnabled()) sfx.play(sound).ignore();
    if (hapticEnabled()) haptics.vibrate(kind).ignore();
  }

  @override
  void correct() => _emit(Sfx.ting, HapticKind.light);

  @override
  void wrong() => _emit(Sfx.bup, HapticKind.medium);

  @override
  void sessionDone() => _emit(Sfx.fanfare, HapticKind.heavy);

  @override
  void comboMilestone(int n) => _emit(Sfx.ting, HapticKind.medium);

  @override
  Future<void> dispose() => sfx.dispose();
}
