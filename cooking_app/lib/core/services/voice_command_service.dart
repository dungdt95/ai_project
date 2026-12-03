import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';

enum VoiceError { unavailable, noPermission, noSpeech, failed }

class VoiceListenResult {
  const VoiceListenResult.text(String this.text) : error = null;
  const VoiceListenResult.error(VoiceError this.error) : text = null;

  final String? text;
  final VoiceError? error;
}

/// Push-to-talk: bấm nút -> nghe một câu -> dừng (PLAN §4.1).
abstract class VoiceCommandService {
  static const Duration maxListen = Duration(seconds: 5);

  Future<VoiceListenResult> listenOnce();
  Future<void> stop();
}

class SpeechVoiceCommandService implements VoiceCommandService {
  SpeechVoiceCommandService([SpeechToText? speech])
    : _speech = speech ?? SpeechToText();

  static const String localeId = 'vi_VN';

  final SpeechToText _speech;
  Completer<VoiceListenResult>? _current;
  String _lastWords = '';
  bool _initTried = false;
  bool _initOk = false;

  Future<bool> _ensureInit() async {
    if (_initOk) return true;
    if (_initTried) return false;
    _initTried = true;
    _initOk = await _speech.initialize(
      onError: _onError,
      onStatus: _onStatus,
      finalTimeout: const Duration(milliseconds: 800),
    );
    // Cho phép thử lại lần sau nếu người dùng vừa cấp quyền trong Cài đặt.
    if (!_initOk) _initTried = false;
    return _initOk;
  }

  void _complete(VoiceListenResult result) {
    final c = _current;
    if (c != null && !c.isCompleted) c.complete(result);
  }

  void _onError(SpeechRecognitionError error) {
    final msg = error.errorMsg;
    if (msg.contains('permission')) {
      _complete(const VoiceListenResult.error(VoiceError.noPermission));
    } else if (msg.contains('no_match') || msg.contains('timeout')) {
      _complete(const VoiceListenResult.error(VoiceError.noSpeech));
    } else {
      _complete(const VoiceListenResult.error(VoiceError.failed));
    }
  }

  void _onStatus(String status) {
    if (status != 'done' && status != 'notListening') return;
    // Chờ kết quả cuối (nếu có) rồi mới kết luận.
    Future<void>.delayed(const Duration(milliseconds: 600), () {
      _complete(
        _lastWords.trim().isEmpty
            ? const VoiceListenResult.error(VoiceError.noSpeech)
            : VoiceListenResult.text(_lastWords),
      );
    });
  }

  @override
  Future<VoiceListenResult> listenOnce() async {
    try {
      if (!await _ensureInit()) {
        final granted = await _speech.hasPermission;
        return VoiceListenResult.error(
          granted ? VoiceError.unavailable : VoiceError.noPermission,
        );
      }
      await stop();
      final completer = Completer<VoiceListenResult>();
      _current = completer;
      _lastWords = '';
      await _speech.listen(
        onResult: (r) {
          _lastWords = r.recognizedWords;
          if (r.finalResult && _lastWords.trim().isNotEmpty) {
            _complete(VoiceListenResult.text(_lastWords));
          }
        },
        listenOptions: SpeechListenOptions(
          localeId: localeId,
          listenFor: VoiceCommandService.maxListen,
          pauseFor: const Duration(seconds: 3),
          partialResults: true,
          cancelOnError: true,
          listenMode: ListenMode.confirmation,
        ),
      );
      // Chốt an toàn: không bao giờ chờ vô hạn.
      final result = await completer.future.timeout(
        VoiceCommandService.maxListen + const Duration(seconds: 3),
        onTimeout: () => _lastWords.trim().isEmpty
            ? const VoiceListenResult.error(VoiceError.noSpeech)
            : VoiceListenResult.text(_lastWords),
      );
      await _speech.stop();
      return result;
    } on Object catch (e) {
      debugPrint('Nhận giọng nói lỗi: $e');
      return const VoiceListenResult.error(VoiceError.failed);
    } finally {
      _current = null;
    }
  }

  @override
  Future<void> stop() async {
    try {
      if (_initOk && _speech.isListening) await _speech.stop();
    } on Object catch (e) {
      debugPrint('Dừng nhận giọng nói lỗi: $e');
    }
    _complete(const VoiceListenResult.error(VoiceError.noSpeech));
  }
}
