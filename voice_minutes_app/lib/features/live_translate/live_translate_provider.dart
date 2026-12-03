import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/providers/app_providers.dart';
import '../../core/services/gemini_live_websocket_service.dart';
import '../../core/utils/formatters.dart';
import '../../models/app_settings.dart';
import '../../models/live_turn.dart';
import '../../models/meeting.dart';
import '../../models/meeting_status.dart';
import '../../models/transcript_segment.dart';
import '../library/library_provider.dart';

enum LiveTranslateMode {
  conversation('Hội thoại 2 chiều'),
  subtitle('Phụ đề trực tiếp');

  const LiveTranslateMode(this.labelVi);
  final String labelVi;
}

enum LiveSubtitleEngine {
  websocket('Live WebSocket'),
  vadRest('VAD REST');

  const LiveSubtitleEngine(this.labelVi);
  final String labelVi;
}

class LiveTranslateState {
  const LiveTranslateState({
    this.mode = LiveTranslateMode.conversation,
    this.subtitleEngine = LiveSubtitleEngine.websocket,
    this.languagePair = LanguagePair.viJa,
    this.politeness = JapanesePoliteness.keigo,
    this.showReading = true,
    this.autoTts = false,
    this.isFlipped = false,
    this.activeListeningSide,
    this.isSubtitleListening = false,
    this.isTranslating = false,
    this.isSavingMeeting = false,
    this.liveAmplitude = 0.0,
    this.turns = const [],
    this.streamingTurn,
    this.infoNotice,
    this.errorMessage,
  });

  final LiveTranslateMode mode;
  final LiveSubtitleEngine subtitleEngine;
  final LanguagePair languagePair;
  final JapanesePoliteness politeness;
  final bool showReading;
  final bool autoTts;
  final bool isFlipped;

  /// `'left'` | `'right'` khi đang thu âm trong chế độ Hội thoại 2 chiều.
  final String? activeListeningSide;
  final bool isSubtitleListening;
  final bool isTranslating;
  final bool isSavingMeeting;
  final double liveAmplitude;
  final List<LiveTurn> turns;
  final LiveTurn? streamingTurn;
  final String? infoNotice;
  final String? errorMessage;

  bool get isCapturing =>
      activeListeningSide != null || isSubtitleListening;

  LiveTranslateState copyWith({
    LiveTranslateMode? mode,
    LiveSubtitleEngine? subtitleEngine,
    LanguagePair? languagePair,
    JapanesePoliteness? politeness,
    bool? showReading,
    bool? autoTts,
    bool? isFlipped,
    String? activeListeningSide,
    bool clearActiveSide = false,
    bool? isSubtitleListening,
    bool? isTranslating,
    bool? isSavingMeeting,
    double? liveAmplitude,
    List<LiveTurn>? turns,
    LiveTurn? streamingTurn,
    bool clearStreamingTurn = false,
    String? infoNotice,
    bool clearInfoNotice = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return LiveTranslateState(
      mode: mode ?? this.mode,
      subtitleEngine: subtitleEngine ?? this.subtitleEngine,
      languagePair: languagePair ?? this.languagePair,
      politeness: politeness ?? this.politeness,
      showReading: showReading ?? this.showReading,
      autoTts: autoTts ?? this.autoTts,
      isFlipped: isFlipped ?? this.isFlipped,
      activeListeningSide: clearActiveSide
          ? null
          : (activeListeningSide ?? this.activeListeningSide),
      isSubtitleListening: isSubtitleListening ?? this.isSubtitleListening,
      isTranslating: isTranslating ?? this.isTranslating,
      isSavingMeeting: isSavingMeeting ?? this.isSavingMeeting,
      liveAmplitude: liveAmplitude ?? this.liveAmplitude,
      turns: turns ?? this.turns,
      streamingTurn: clearStreamingTurn
          ? null
          : (streamingTurn ?? this.streamingTurn),
      infoNotice: clearInfoNotice ? null : (infoNotice ?? this.infoNotice),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class LiveTranslateController extends Notifier<LiveTranslateState> {
  static const _uuid = Uuid();
  static const double _speechThresholdDbfs = -38.0;
  static const Duration _vadSilenceWindow = Duration(milliseconds: 850);
  static const Duration _maxSubtitleChunkDuration = Duration(seconds: 10);
  static const Duration _maxIdleChunkDuration = Duration(seconds: 8);

  bool _vadRotating = false;
  DateTime? _chunkStartTime;
  DateTime? _lastSpeechTime;
  bool _speechDetectedInChunk = false;
  DateTime? _subtitleSessionStart;
  final List<({String path, int timestampMs})> _pendingSubtitleChunks = [];
  bool _subtitleWorkerRunning = false;
  int _sessionEpoch = 0;
  StreamSubscription<LiveWebSocketEvent>? _wsEventSub;
  bool _wsSessionActive = false;

  @override
  LiveTranslateState build() {
    final settings = ref.read(settingsProvider).value ?? const AppSettings();
    final recorder = ref.read(audioRecorderServiceProvider);
    final wsService = ref.read(geminiLiveWebsocketServiceProvider);
    ref.onDispose(() {
      _safeDisableWakelock();
      _wsEventSub?.cancel();
      recorder.stopPcmStream();
      recorder.cancelUtteranceCapture();
      wsService.disconnect();
    });

    return LiveTranslateState(
      languagePair: settings.defaultLanguagePair,
      politeness: settings.japanesePoliteness,
      showReading: settings.showJapaneseReading,
      autoTts: settings.autoPlayTts,
    );
  }

  Future<void> setMode(LiveTranslateMode mode) async {
    if (state.mode == mode) return;
    await stopAllCapture();
    state = state.copyWith(
      mode: mode,
      clearError: true,
      clearInfoNotice: true,
    );
  }

  Future<void> setSubtitleEngine(LiveSubtitleEngine engine) async {
    if (state.subtitleEngine == engine) return;
    if (state.isSubtitleListening) {
      await stopSubtitleListening();
    }
    state = state.copyWith(
      subtitleEngine: engine,
      clearError: true,
      clearInfoNotice: true,
    );
  }

  void setLanguagePair(LanguagePair pair) {
    state = state.copyWith(languagePair: pair, clearError: true);
  }

  void setPoliteness(JapanesePoliteness style) {
    state = state.copyWith(politeness: style);
  }

  void setShowReading(bool value) {
    state = state.copyWith(showReading: value);
  }

  void setAutoTts(bool value) {
    state = state.copyWith(autoTts: value);
  }

  void toggleFlip() {
    state = state.copyWith(isFlipped: !state.isFlipped);
  }

  void clearTurns() {
    _sessionEpoch++;
    _subtitleSessionStart = null;
    for (final job in _pendingSubtitleChunks) {
      _deleteTempFile(job.path);
    }
    _pendingSubtitleChunks.clear();
    state = state.copyWith(
      turns: const [],
      clearStreamingTurn: true,
      clearInfoNotice: true,
      clearError: true,
    );
  }

  Future<void> stopAllCapture() async {
    _vadRotating = false;
    _speechDetectedInChunk = false;
    if (state.activeListeningSide != null) {
      await ref.read(audioRecorderServiceProvider).cancelUtteranceCapture();
      state = state.copyWith(clearActiveSide: true, liveAmplitude: 0.0);
    }
    if (state.isSubtitleListening) {
      await stopSubtitleListening();
    }
  }

  /// Bắt đầu / dừng thu âm cho 1 phía trong Hội thoại 2 chiều (`'left'` hoặc `'right'`).
  Future<void> toggleConversationMic(String side) async {
    if (state.activeListeningSide == side) {
      await _finishConversationMic(side);
      return;
    }

    if (state.isCapturing) {
      await stopAllCapture();
    }

    state = state.copyWith(clearError: true);
    try {
      _speechDetectedInChunk = false;
      _lastSpeechTime = null;
      _chunkStartTime = DateTime.now();

      await ref.read(audioRecorderServiceProvider).startUtteranceCapture(
        onAmplitude: (dbfs, norm) {
          if (state.activeListeningSide != side) return;
          state = state.copyWith(liveAmplitude: norm);
          final now = DateTime.now();
          if (dbfs > _speechThresholdDbfs) {
            _speechDetectedInChunk = true;
            _lastSpeechTime = now;
          } else if (_speechDetectedInChunk &&
              _lastSpeechTime != null &&
              now.difference(_lastSpeechTime!) >= _vadSilenceWindow &&
              now.difference(_chunkStartTime ?? now) >=
                  const Duration(milliseconds: 900) &&
              !_vadRotating) {
            // Tự động cắt câu khi người nói ngưng giọng ~850ms.
            _vadRotating = true;
            unawaited(_finishConversationMic(side));
          }
        },
      );
      state = state.copyWith(activeListeningSide: side);
    } catch (e) {
      _vadRotating = false;
      state = state.copyWith(
        clearActiveSide: true,
        errorMessage: 'Không thể thu âm micro: $e',
      );
    }
  }

  Future<void> _finishConversationMic(String side) async {
    final recorder = ref.read(audioRecorderServiceProvider);
    state = state.copyWith(
      clearActiveSide: true,
      liveAmplitude: 0.0,
      isTranslating: true,
      clearError: true,
    );
    _vadRotating = false;

    String? recordedPath;
    try {
      recordedPath = await recorder.stopUtteranceCapture();
      if (recordedPath == null) {
        state = state.copyWith(isTranslating: false);
        return;
      }

      final file = File(recordedPath);
      final (forcedSource, forcedTarget) = _resolveSideLanguages(side);
      final settings = await _effectiveSettings();

      final output = await ref
          .read(geminiLiveTranslateServiceProvider)
          .translateAudioClip(
            apiKey: settings.geminiApiKey,
            audioFile: file,
            languagePair: state.languagePair,
            forcedSourceLang: forcedSource,
            forcedTargetLang: forcedTarget,
            japanesePoliteness: state.politeness,
            includeReading: state.showReading,
            recentTurns: state.turns,
            glossary: settings.customGlossary,
          );

      if (output != null) {
        final turn = LiveTurn(
          id: _uuid.v4(),
          speakerSide: side,
          detectedLang: output.detectedLang,
          targetLang: output.targetLang,
          originalText: output.originalText,
          reading: output.reading,
          translatedText: output.translatedText,
          createdAt: DateTime.now(),
        );
        state = state.copyWith(
          turns: [...state.turns, turn],
          isTranslating: false,
        );
        if (state.autoTts && turn.translatedText.isNotEmpty) {
          unawaited(
            ref
                .read(ttsServiceProvider)
                .speak(turn.translatedText, turn.targetLang),
          );
        }
      } else {
        state = state.copyWith(isTranslating: false);
      }
    } catch (e) {
      state = state.copyWith(
        isTranslating: false,
        errorMessage: e.toString(),
      );
    } finally {
      if (recordedPath != null) {
        _deleteTempFile(recordedPath);
      }
    }
  }

  /// Dịch nhanh bằng văn bản nhập tay trong chế độ Hội thoại 2 chiều.
  Future<void> translateManualText(String text, {String side = 'left'}) async {
    final clean = text.trim();
    if (clean.isEmpty || state.isTranslating) return;

    state = state.copyWith(isTranslating: true, clearError: true);
    try {
      final (forcedSource, forcedTarget) = _resolveSideLanguages(side);
      final settings = await _effectiveSettings();

      final output = await ref
          .read(geminiLiveTranslateServiceProvider)
          .translateText(
            apiKey: settings.geminiApiKey,
            text: clean,
            languagePair: state.languagePair,
            forcedSourceLang: forcedSource,
            forcedTargetLang: forcedTarget,
            japanesePoliteness: state.politeness,
            includeReading: state.showReading,
            recentTurns: state.turns,
            glossary: settings.customGlossary,
          );

      if (output != null) {
        final turn = LiveTurn(
          id: _uuid.v4(),
          speakerSide: side,
          detectedLang: output.detectedLang,
          targetLang: output.targetLang,
          originalText: output.originalText,
          reading: output.reading,
          translatedText: output.translatedText,
          createdAt: DateTime.now(),
        );
        state = state.copyWith(
          turns: [...state.turns, turn],
          isTranslating: false,
        );
        if (state.autoTts && turn.translatedText.isNotEmpty) {
          unawaited(
            ref
                .read(ttsServiceProvider)
                .speak(turn.translatedText, turn.targetLang),
          );
        }
      } else {
        state = state.copyWith(isTranslating: false);
      }
    } catch (e) {
      state = state.copyWith(
        isTranslating: false,
        errorMessage: e.toString(),
      );
    }
  }

  /// Bắt đầu chế độ Nghe dịch liên tục (Live Subtitle) bằng WebSocket hoặc VAD REST.
  Future<void> startSubtitleListening() async {
    if (state.isSubtitleListening) return;
    if (state.activeListeningSide != null) {
      await stopAllCapture();
    }

    state = state.copyWith(
      isSubtitleListening: true,
      clearError: true,
      clearInfoNotice: true,
      clearStreamingTurn: true,
      liveAmplitude: 0.0,
    );
    _subtitleSessionStart ??= DateTime.now();
    await _safeEnableWakelock();

    if (state.subtitleEngine == LiveSubtitleEngine.websocket) {
      final startedWs = await _startWebSocketSubtitle();
      if (startedWs) return;
      if (!state.isSubtitleListening) return;
    }

    await _startNextSubtitleChunk();
  }

  Future<bool> _startWebSocketSubtitle() async {
    final settings = await _effectiveSettings();
    if (!settings.hasApiKey) {
      await _safeDisableWakelock();
      state = state.copyWith(
        isSubtitleListening: false,
        errorMessage: 'Vui lòng nhập Gemini API Key trong phần Cài đặt.',
      );
      return false;
    }

    final wsService = ref.read(geminiLiveWebsocketServiceProvider);
    final recorder = ref.read(audioRecorderServiceProvider);

    try {
      await wsService.connect(
        apiKey: settings.geminiApiKey,
        languagePair: state.languagePair,
        politeness: state.politeness,
        includeReading: state.showReading,
        glossary: settings.customGlossary,
      );

      await _wsEventSub?.cancel();
      final epoch = _sessionEpoch;
      _wsEventSub = wsService.events.listen((event) {
        if (!state.isSubtitleListening || epoch != _sessionEpoch) return;
        switch (event) {
          case LiveWebSocketTurnUpdate():
            final tsMs = _subtitleSessionStart == null
                ? 0
                : DateTime.now()
                    .difference(_subtitleSessionStart!)
                    .inMilliseconds;
            final turn = LiveTurn(
              id: state.streamingTurn?.id ?? _uuid.v4(),
              speakerSide: 'subtitle',
              detectedLang: event.detectedLang,
              targetLang: event.targetLang,
              originalText: event.originalText,
              reading: event.reading,
              translatedText: event.translatedText,
              createdAt: DateTime.now(),
              timestampMs: state.streamingTurn?.timestampMs ?? tsMs,
            );
            if (event.turnComplete) {
              state = state.copyWith(
                turns: [...state.turns, turn],
                clearStreamingTurn: true,
              );
            } else {
              state = state.copyWith(streamingTurn: turn);
            }
          case LiveWebSocketErrorEvent(:final message):
            unawaited(_fallbackToVadRest(message));
          case LiveWebSocketClosed():
            if (_wsSessionActive && state.isSubtitleListening) {
              unawaited(
                _fallbackToVadRest('Kết nối WebSocket đã đóng giữa chừng.'),
              );
            }
          case LiveWebSocketSetupComplete():
            break;
        }
      });

      await recorder.startPcmStream(
        onData: wsService.sendPcmAudioChunk,
        onAmplitude: (_, norm) {
          if (state.isSubtitleListening && _wsSessionActive) {
            state = state.copyWith(liveAmplitude: norm);
          }
        },
      );

      _wsSessionActive = true;
      return true;
    } on StateError catch (e) {
      await _wsEventSub?.cancel();
      _wsEventSub = null;
      _wsSessionActive = false;
      await wsService.disconnect();
      await _safeDisableWakelock();
      state = state.copyWith(
        isSubtitleListening: false,
        errorMessage: e.message,
      );
      return false;
    } catch (e) {
      await _wsEventSub?.cancel();
      _wsEventSub = null;
      _wsSessionActive = false;
      await wsService.disconnect();

      // Tự động fallback an toàn sang VAD REST nếu WebSocket kết nối thất bại.
      state = state.copyWith(
        subtitleEngine: LiveSubtitleEngine.vadRest,
        infoNotice:
            'Live WebSocket tạm thời không khả dụng — đã tự động chuyển sang Tiêu chuẩn (VAD REST).',
      );
      debugPrint('Fallback Live WebSocket -> VAD REST: $e');
      return false;
    }
  }

  Future<void> _fallbackToVadRest(String reason) async {
    if (!_wsSessionActive || !state.isSubtitleListening) return;
    _wsSessionActive = false;
    await _wsEventSub?.cancel();
    _wsEventSub = null;
    await ref.read(audioRecorderServiceProvider).stopPcmStream();
    await ref.read(geminiLiveWebsocketServiceProvider).disconnect();

    final pending = state.streamingTurn;
    final nextTurns = pending != null ? [...state.turns, pending] : state.turns;

    state = state.copyWith(
      subtitleEngine: LiveSubtitleEngine.vadRest,
      turns: nextTurns,
      clearStreamingTurn: true,
      infoNotice:
          'Mất kết nối Live WebSocket ($reason) — đã tự chuyển sang Tiêu chuẩn (VAD REST).',
    );
    await _startNextSubtitleChunk();
  }

  Future<void> stopSubtitleListening() async {
    if (!state.isSubtitleListening) return;
    final pendingStreaming = state.streamingTurn;
    final updatedTurns = pendingStreaming != null
        ? [...state.turns, pendingStreaming]
        : state.turns;

    state = state.copyWith(
      isSubtitleListening: false,
      liveAmplitude: 0.0,
      turns: updatedTurns,
      clearStreamingTurn: true,
    );
    _vadRotating = false;
    await _safeDisableWakelock();

    if (_wsSessionActive) {
      _wsSessionActive = false;
      await _wsEventSub?.cancel();
      _wsEventSub = null;
      await ref.read(audioRecorderServiceProvider).stopPcmStream();
      await ref.read(geminiLiveWebsocketServiceProvider).disconnect();
      return;
    }

    final lastPath =
        await ref.read(audioRecorderServiceProvider).stopUtteranceCapture();
    if (lastPath != null) {
      if (_speechDetectedInChunk) {
        final tsMs = _subtitleSessionStart == null
            ? 0
            : DateTime.now().difference(_subtitleSessionStart!).inMilliseconds;
        _enqueueSubtitleChunk(lastPath, tsMs);
      } else {
        _deleteTempFile(lastPath);
      }
    }
  }

  Future<void> _startNextSubtitleChunk() async {
    if (!state.isSubtitleListening) return;
    final recorder = ref.read(audioRecorderServiceProvider);

    _chunkStartTime = DateTime.now();
    _lastSpeechTime = null;
    _speechDetectedInChunk = false;
    _vadRotating = false;

    try {
      await recorder.startUtteranceCapture(
        onAmplitude: (dbfs, norm) {
          if (!state.isSubtitleListening || _vadRotating) return;
          state = state.copyWith(liveAmplitude: norm);

          final now = DateTime.now();
          if (dbfs > _speechThresholdDbfs) {
            _speechDetectedInChunk = true;
            _lastSpeechTime = now;
          }

          final elapsed = now.difference(_chunkStartTime ?? now);
          final silenceElapsed = _lastSpeechTime == null
              ? Duration.zero
              : now.difference(_lastSpeechTime!);

          final shouldCommitSpeech = _speechDetectedInChunk &&
              ((silenceElapsed >= _vadSilenceWindow &&
                      elapsed >= const Duration(milliseconds: 900)) ||
                  elapsed >= _maxSubtitleChunkDuration);

          final shouldDiscardSilence =
              !_speechDetectedInChunk && elapsed >= _maxIdleChunkDuration;

          if (shouldCommitSpeech || shouldDiscardSilence) {
            _vadRotating = true;
            unawaited(_rotateSubtitleChunk(commitSpeech: shouldCommitSpeech));
          }
        },
      );
    } catch (e) {
      await _safeDisableWakelock();
      state = state.copyWith(
        isSubtitleListening: false,
        errorMessage: 'Không thể ghi âm phụ đề trực tiếp: $e',
      );
    }
  }

  Future<void> _rotateSubtitleChunk({required bool commitSpeech}) async {
    final recorder = ref.read(audioRecorderServiceProvider);
    final stoppedPath = await recorder.stopUtteranceCapture();

    if (stoppedPath != null) {
      if (commitSpeech) {
        final tsMs = _subtitleSessionStart == null
            ? 0
            : DateTime.now().difference(_subtitleSessionStart!).inMilliseconds;
        _enqueueSubtitleChunk(stoppedPath, tsMs);
      } else {
        _deleteTempFile(stoppedPath);
      }
    }

    if (state.isSubtitleListening) {
      await _startNextSubtitleChunk();
    }
  }

  void _enqueueSubtitleChunk(String path, int timestampMs) {
    _pendingSubtitleChunks.add((path: path, timestampMs: timestampMs));
    if (!_subtitleWorkerRunning) {
      unawaited(_processSubtitleQueue());
    }
  }

  Future<void> _processSubtitleQueue() async {
    _subtitleWorkerRunning = true;
    while (_pendingSubtitleChunks.isNotEmpty) {
      final job = _pendingSubtitleChunks.removeAt(0);
      final epoch = _sessionEpoch;
      state = state.copyWith(isTranslating: true);
      try {
        final settings = await _effectiveSettings();
        final output = await ref
            .read(geminiLiveTranslateServiceProvider)
            .translateAudioClip(
              apiKey: settings.geminiApiKey,
              audioFile: File(job.path),
              languagePair: state.languagePair,
              japanesePoliteness: state.politeness,
              includeReading: state.showReading,
              recentTurns: state.turns,
              glossary: settings.customGlossary,
              subtitleMode: true,
            );

        if (epoch != _sessionEpoch) {
          continue;
        }

        if (output != null &&
            (output.originalText.isNotEmpty ||
                output.translatedText.isNotEmpty)) {
          final turn = LiveTurn(
            id: _uuid.v4(),
            speakerSide: 'subtitle',
            detectedLang: output.detectedLang,
            targetLang: 'vi',
            originalText: output.originalText,
            reading: output.reading,
            translatedText: output.translatedText.isNotEmpty
                ? output.translatedText
                : output.originalText,
            createdAt: DateTime.now(),
            timestampMs: job.timestampMs,
          );
          state = state.copyWith(turns: [...state.turns, turn]);
        }
      } catch (e) {
        if (epoch == _sessionEpoch) {
          state = state.copyWith(errorMessage: e.toString());
        }
      } finally {
        _deleteTempFile(job.path);
      }
    }
    _subtitleWorkerRunning = false;
    state = state.copyWith(isTranslating: false);
  }

  /// Lưu toàn bộ phiên Nghe dịch thành 1 cuộc họp hoàn chỉnh & tóm tắt tiếng Việt.
  Future<String?> saveAndSummarizeSession() async {
    if (state.turns.isEmpty || state.isSavingMeeting) return null;

    await stopAllCapture();
    state = state.copyWith(isSavingMeeting: true, clearError: true);

    final meetingId = _uuid.v4();
    final now = DateTime.now();
    final turns = List<LiveTurn>.from(state.turns);
    final durationMs = turns.last.timestampMs ?? turns.length * 3000;
    final langs = turns
        .map((t) => AppFormatters.normalizeLangCode(t.detectedLang))
        .toSet()
        .toList();

    final segments = <TranscriptSegment>[];
    for (var i = 0; i < turns.length; i++) {
      final t = turns[i];
      final startMs = t.timestampMs ?? i * 3000;
      final endMs = (i + 1 < turns.length && turns[i + 1].timestampMs != null)
          ? turns[i + 1].timestampMs!
          : startMs + 3000;

      final speaker = t.speakerSide == 'left'
          ? 'Người nói 1'
          : (t.speakerSide == 'right' ? 'Người nói 2' : 'Người nói');

      segments.add(
        TranscriptSegment(
          id: _uuid.v4(),
          meetingId: meetingId,
          seq: i,
          speakerLabel: speaker,
          startMs: startMs,
          endMs: endMs,
          languageCode: t.detectedLang,
          originalText: t.originalText,
          reading: t.reading,
          viText: t.targetLang == 'vi'
              ? t.translatedText
              : (t.detectedLang == 'vi' ? t.originalText : t.translatedText),
        ),
      );
    }

    final meeting = Meeting(
      id: meetingId,
      title: 'Nghe dịch ${AppFormatters.formatDateTime(now)}',
      createdAt: now,
      durationMs: durationMs,
      detectedLanguages: langs,
      tags: const ['Công việc'],
      status: MeetingStatus.recorded,
    );

    final repo = ref.read(meetingRepositoryProvider);
    await repo.createMeeting(meeting, segments: segments);

    try {
      final settings = await _effectiveSettings();
      if (settings.hasApiKey) {
        final result =
            await ref.read(geminiMeetingServiceProvider).summarizeLiveSession(
                  apiKey: settings.geminiApiKey,
                  meetingId: meetingId,
                  turns: turns,
                  glossary: settings.customGlossary,
                );
        await repo.saveAnalysisResult(
          meetingId,
          result,
          preserveExistingSegments: true,
        );
      }
      await ref.read(libraryMeetingsProvider.notifier).refresh();
      _sessionEpoch++;
      _subtitleSessionStart = null;
      for (final job in _pendingSubtitleChunks) {
        _deleteTempFile(job.path);
      }
      _pendingSubtitleChunks.clear();
      state = state.copyWith(isSavingMeeting: false, turns: const []);
      return meetingId;
    } catch (e) {
      await repo.updateMeetingStatus(
        meetingId,
        MeetingStatus.failed,
        errorMessage: e.toString(),
      );
      await ref.read(libraryMeetingsProvider.notifier).refresh();
      state = state.copyWith(
        isSavingMeeting: false,
        errorMessage: 'Đã lưu transcript offline, nhưng lỗi khi tóm tắt: $e',
      );
      return meetingId;
    }
  }

  Future<void> speakTurn(LiveTurn turn) async {
    await ref
        .read(ttsServiceProvider)
        .speak(turn.translatedText, turn.targetLang);
  }

  (String?, String?) _resolveSideLanguages(String side) {
    switch (state.languagePair) {
      case LanguagePair.viJa:
        return side == 'left' ? ('vi', 'ja') : ('ja', 'vi');
      case LanguagePair.viEn:
        return side == 'left' ? ('vi', 'en') : ('en', 'vi');
      case LanguagePair.jaEn:
        return side == 'left' ? ('ja', 'en') : ('en', 'ja');
      case LanguagePair.auto:
        return (null, null);
    }
  }

  Future<AppSettings> _effectiveSettings() async {
    return ref.read(settingsProvider).value ??
        await ref.read(settingsServiceProvider).load();
  }

  void _deleteTempFile(String path) {
    try {
      final f = File(path);
      if (f.existsSync()) f.deleteSync();
    } catch (e) {
      debugPrint('Không xóa được file tạm live translate: $e');
    }
  }

  Future<void> _safeEnableWakelock() async {
    try {
      await WakelockPlus.enable();
    } catch (_) {}
  }

  Future<void> _safeDisableWakelock() async {
    try {
      await WakelockPlus.disable();
    } catch (_) {}
  }
}

final liveTranslateProvider =
    NotifierProvider<LiveTranslateController, LiveTranslateState>(
  LiveTranslateController.new,
);
