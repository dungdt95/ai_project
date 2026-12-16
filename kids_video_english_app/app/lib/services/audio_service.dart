import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:just_audio/just_audio.dart';

import '../domain/models/video_topic.dart';

/// Âm thanh cho game: giọng hướng dẫn, khen, từ vựng (file hoặc TTS) và SFX.
/// Mọi hàm đều không ném lỗi: lỗi âm thanh chỉ được ghi log, game vẫn chạy.
abstract class AudioService {
  /// Phát một tệp (asset/file) và chờ phát xong (tối đa vài giây).
  Future<void> playSource(MediaSource source);

  /// Có [audio] thì phát; lỗi/không có thì đọc [word] bằng TTS en-US (chậm).
  /// Hoàn tất khi bắt đầu phát (TTS không chờ đọc xong).
  Future<void> speakWord(TopicWord word, MediaSource? audio);

  /// `assets/audio/instructions/<name>.mp3`; hoàn tất khi phát xong.
  Future<void> playInstruction(String name);

  /// `assets/audio/sfx/<name>.mp3` (chồng được lên giọng nói).
  Future<void> playSfx(String name);

  Future<void> praise();
  Future<void> tryAgain();
  Future<void> celebrate();
  Future<void> stop();
  Future<void> dispose();
}

/// Cài đặt thật bằng `just_audio` + `flutter_tts` (fallback).
class JustAudioService implements AudioService {
  JustAudioService({Random? random}) : _random = random ?? Random();

  static const _instructionDir = 'assets/audio/instructions';
  static const _sfxDir = 'assets/audio/sfx';
  static const _maxWait = Duration(seconds: 12);
  static const praiseCount = 4;
  static const tryAgainCount = 2;

  final Random _random;
  AudioPlayer? _voice;
  AudioPlayer? _sfx;
  FlutterTts? _tts;
  bool _ttsReady = false;
  bool _disposed = false;

  /// Tăng mỗi lệnh giọng nói mới để lệnh cũ biết mình đã bị thay thế.
  int _gen = 0;

  AudioPlayer get _voicePlayer => _voice ??= AudioPlayer();
  AudioPlayer get _sfxPlayer => _sfx ??= AudioPlayer();

  Future<bool> _play(
    AudioPlayer player,
    MediaSource source, {
    required bool wait,
  }) async {
    try {
      await player.stop();
      switch (source) {
        case AssetMedia(:final assetPath):
          await player.setAsset(assetPath);
        case FileMedia(:final filePath):
          await player.setFilePath(filePath);
      }
      final playing = player.play();
      if (wait) {
        await playing.timeout(_maxWait);
      } else {
        unawaited(playing.catchError((Object _) {}));
      }
      return true;
    } on TimeoutException {
      return true;
    } catch (e) {
      debugPrint('Không phát được âm thanh ($source): $e');
      return false;
    }
  }

  Future<void> _speakTts(String text) async {
    if (text.isEmpty) return;
    try {
      final tts = _tts ??= FlutterTts();
      if (!_ttsReady) {
        await tts.setLanguage('en-US');
        await tts.setSpeechRate(0.4);
        await tts.setPitch(1.1);
        _ttsReady = true;
      }
      await tts.speak(text);
    } catch (e) {
      debugPrint('TTS lỗi: $e');
    }
  }

  Future<void> _silence() async {
    try {
      await _voice?.stop();
      await _tts?.stop();
    } catch (e) {
      debugPrint('Không dừng được âm thanh: $e');
    }
  }

  @override
  Future<void> playSource(MediaSource source) async {
    if (_disposed) return;
    ++_gen;
    await _play(_voicePlayer, source, wait: true);
  }

  @override
  Future<void> speakWord(TopicWord word, MediaSource? audio) async {
    if (_disposed) return;
    final gen = ++_gen;
    await _silence();
    var played = false;
    if (audio != null) {
      played = await _play(_voicePlayer, audio, wait: false);
    }
    if (!played && gen == _gen) await _speakTts(word.text);
  }

  @override
  Future<void> playInstruction(String name) async {
    if (_disposed) return;
    final gen = ++_gen;
    await _silence();
    if (gen != _gen) return;
    await _play(
      _voicePlayer,
      AssetMedia('$_instructionDir/$name.mp3'),
      wait: true,
    );
  }

  @override
  Future<void> playSfx(String name) async {
    if (_disposed) return;
    await _play(_sfxPlayer, AssetMedia('$_sfxDir/$name.mp3'), wait: false);
  }

  Future<void> _cue(String name) async {
    if (_disposed) return;
    ++_gen;
    await _silence();
    await _play(
      _voicePlayer,
      AssetMedia('$_instructionDir/$name.mp3'),
      wait: false,
    );
  }

  @override
  Future<void> praise() => _cue('praise_${_random.nextInt(praiseCount) + 1}');

  @override
  Future<void> tryAgain() =>
      _cue('try_again_${_random.nextInt(tryAgainCount) + 1}');

  @override
  Future<void> celebrate() => _cue('celebrate_sticker');

  @override
  Future<void> stop() async {
    ++_gen;
    await _silence();
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    ++_gen;
    try {
      await _tts?.stop();
      await _voice?.dispose();
      await _sfx?.dispose();
    } catch (e) {
      debugPrint('Lỗi giải phóng âm thanh: $e');
    }
  }
}
