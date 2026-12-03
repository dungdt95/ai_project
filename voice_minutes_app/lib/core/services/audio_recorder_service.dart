import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../config/app_config.dart';

@pragma('vm:entry-point')
void _recordingForegroundCallback() {
  FlutterForegroundTask.setTaskHandler(_RecordingForegroundTaskHandler());
}

class _RecordingForegroundTaskHandler extends TaskHandler {
  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {}

  @override
  void onRepeatEvent(DateTime timestamp) {}

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {}
}

/// Kết quả khi hoàn tất ghi âm một cuộc họp.
class RecordedAudioResult {
  const RecordedAudioResult({
    required this.filePath,
    required this.durationMs,
  });

  final String filePath;
  final int durationMs;
}

/// Dịch vụ ghi âm nền AAC/M4A 16kHz mono + stream biên độ sóng âm + VAD utterance capture.
class AudioRecorderService {
  AudioRecorderService({AudioRecorder? recorder})
      : _recorder = recorder ?? AudioRecorder();

  final AudioRecorder _recorder;
  final StreamController<double> _amplitudeController =
      StreamController<double>.broadcast();
  final StreamController<int> _durationController =
      StreamController<int>.broadcast();

  StreamSubscription<Amplitude>? _ampSub;
  StreamSubscription<Uint8List>? _pcmSub;
  Timer? _durationTimer;
  DateTime? _segmentStartTime;
  int _accumulatedMs = 0;
  bool _isPaused = false;
  bool _isRecording = false;
  String? _currentFilePath;
  bool _foregroundInitialized = false;
  bool _disposed = false;

  Stream<double> get amplitudeStream => _amplitudeController.stream;
  Stream<int> get durationMsStream => _durationController.stream;
  bool get isRecording => _isRecording;
  bool get isPaused => _isPaused;
  String? get currentFilePath => _currentFilePath;

  int get currentDurationMs {
    if (!_isRecording) return _accumulatedMs;
    if (_isPaused || _segmentStartTime == null) return _accumulatedMs;
    return _accumulatedMs +
        DateTime.now().difference(_segmentStartTime!).inMilliseconds;
  }

  Future<bool> hasPermission({bool request = true}) async {
    try {
      return await _recorder.hasPermission(request: request);
    } catch (e) {
      debugPrint('Lỗi kiểm tra quyền micro: $e');
      return false;
    }
  }

  Future<Directory> recordingsDirectory() async {
    final docsDir = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docsDir.path, 'recordings'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<String> createMeetingRecordingPath({String extension = 'm4a'}) async {
    final dir = await recordingsDirectory();
    final ts = DateTime.now().millisecondsSinceEpoch;
    return p.join(dir.path, 'meeting_$ts.$extension');
  }

  Future<String> createTempUtterancePath({String extension = 'm4a'}) async {
    final tempDir = await getTemporaryDirectory();
    final dir = Directory(p.join(tempDir.path, 'live_chunks'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final ts = DateTime.now().microsecondsSinceEpoch;
    return p.join(dir.path, 'chunk_$ts.$extension');
  }

  RecordConfig _defaultMeetingConfig() {
    return const RecordConfig(
      encoder: AudioEncoder.aacLc,
      sampleRate: AppConfig.recordSampleRate,
      bitRate: AppConfig.recordBitRate,
      numChannels: AppConfig.recordChannels,
      autoGain: true,
      echoCancel: true,
      noiseSuppress: true,
      audioInterruption: AudioInterruptionMode.pause,
      audioRouteChange: AudioRouteChangeMode.pause,
    );
  }

  /// Bắt đầu ghi âm cuộc họp chính (hỗ trợ chạy nền Android Foreground Service).
  Future<String> startMeetingRecording() async {
    final permitted = await hasPermission();
    if (!permitted) {
      throw StateError('Chưa được cấp quyền sử dụng micro.');
    }

    // Dừng bất kỳ phiên thu âm ngắn hoặc PCM stream nào còn sót từ Nghe dịch trực tiếp.
    if (!_isRecording &&
        (_pcmSub != null || await _recorder.isRecording())) {
      await stopPcmStream();
      await cancelUtteranceCapture();
    }

    final filePath = await createMeetingRecordingPath();
    await _startAndroidForegroundService();

    await _recorder.start(_defaultMeetingConfig(), path: filePath);
    _currentFilePath = filePath;
    _accumulatedMs = 0;
    _segmentStartTime = DateTime.now();
    _isPaused = false;
    _isRecording = true;

    _startListeners();
    return filePath;
  }

  Future<void> pause() async {
    if (!_isRecording || _isPaused) return;
    await _recorder.pause();
    if (_segmentStartTime != null) {
      _accumulatedMs +=
          DateTime.now().difference(_segmentStartTime!).inMilliseconds;
      _segmentStartTime = null;
    }
    _isPaused = true;
    _emitDuration();
    await _updateForegroundNotification('Đã tạm dừng ghi âm');
  }

  Future<void> resume() async {
    if (!_isRecording || !_isPaused) return;
    await _recorder.resume();
    _segmentStartTime = DateTime.now();
    _isPaused = false;
    await _updateForegroundNotification('Đang ghi âm cuộc họp...');
  }

  Future<RecordedAudioResult?> stopMeetingRecording() async {
    if (!_isRecording) return null;
    final totalMs = currentDurationMs;
    _stopListeners();

    String? outputPath;
    try {
      outputPath = await _recorder.stop();
    } finally {
      _isRecording = false;
      _isPaused = false;
      _segmentStartTime = null;
      await _stopAndroidForegroundService();
    }

    final resolvedPath = outputPath ?? _currentFilePath;
    _currentFilePath = null;
    if (resolvedPath == null) return null;

    return RecordedAudioResult(
      filePath: resolvedPath,
      durationMs: totalMs,
    );
  }

  Future<void> cancelMeetingRecording() async {
    _stopListeners();
    try {
      if (_isRecording) {
        await _recorder.cancel();
      }
    } finally {
      _isRecording = false;
      _isPaused = false;
      _accumulatedMs = 0;
      _segmentStartTime = null;
      _currentFilePath = null;
      await _stopAndroidForegroundService();
    }
  }

  /// Bắt đầu ghi một đoạn utterance ngắn phục vụ Live Translate / VAD.
  Future<String> startUtteranceCapture({
    void Function(double dbfs, double normalized)? onAmplitude,
  }) async {
    if (_isRecording) {
      throw StateError(
        'Đang ghi âm cuộc họp. Vui lòng dừng ghi âm trước khi dùng Nghe dịch trực tiếp.',
      );
    }
    final permitted = await hasPermission();
    if (!permitted) {
      throw StateError('Chưa được cấp quyền sử dụng micro.');
    }

    final filePath = await createTempUtterancePath();
    await _ampSub?.cancel();

    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc,
        sampleRate: AppConfig.recordSampleRate,
        bitRate: AppConfig.recordBitRate,
        numChannels: AppConfig.recordChannels,
        autoGain: true,
        echoCancel: true,
        noiseSuppress: true,
      ),
      path: filePath,
    );

    _ampSub = _recorder
        .onAmplitudeChanged(const Duration(milliseconds: 100))
        .listen((amp) {
      final norm = _normalizeDbfs(amp.current);
      if (!_amplitudeController.isClosed) {
        _amplitudeController.add(norm);
      }
      onAmplitude?.call(amp.current, norm);
    });

    return filePath;
  }

  /// Bắt đầu stream PCM 16kHz mono theo thời gian thực cho Gemini Live WebSocket.
  Future<void> startPcmStream({
    required void Function(Uint8List pcmBytes) onData,
    void Function(double dbfs, double normalized)? onAmplitude,
  }) async {
    if (_isRecording) {
      throw StateError(
        'Đang ghi âm cuộc họp. Vui lòng dừng ghi âm trước khi dùng Nghe dịch trực tiếp.',
      );
    }
    final permitted = await hasPermission();
    if (!permitted) {
      throw StateError('Chưa được cấp quyền sử dụng micro.');
    }

    await stopPcmStream();
    await _ampSub?.cancel();
    _ampSub = null;

    final stream = await _recorder.startStream(
      const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: AppConfig.recordSampleRate,
        numChannels: AppConfig.recordChannels,
        autoGain: true,
        echoCancel: true,
        noiseSuppress: true,
      ),
    );

    _pcmSub = stream.listen(
      (chunk) {
        if (chunk.isEmpty) return;
        onData(chunk);
        final dbfs = _computePcmDbfs(chunk);
        final norm = _normalizeDbfs(dbfs);
        if (!_amplitudeController.isClosed) {
          _amplitudeController.add(norm);
        }
        onAmplitude?.call(dbfs, norm);
      },
      onError: (Object err) {
        debugPrint('Lỗi luồng PCM stream: $err');
      },
    );
  }

  Future<void> stopPcmStream() async {
    await _pcmSub?.cancel();
    _pcmSub = null;
    try {
      if (!_isRecording && await _recorder.isRecording()) {
        await _recorder.stop();
      }
    } catch (e) {
      debugPrint('Lỗi dừng PCM stream: $e');
    }
  }

  double _computePcmDbfs(Uint8List bytes) {
    if (bytes.lengthInBytes < 2) return -55.0;
    final sampleCount = bytes.lengthInBytes ~/ 2;
    if (sampleCount == 0) return -55.0;
    var sumSq = 0.0;
    final bd = ByteData.sublistView(bytes);
    for (var i = 0; i < sampleCount; i++) {
      final sample = bd.getInt16(i * 2, Endian.little) / 32768.0;
      sumSq += sample * sample;
    }
    final rms = math.sqrt(sumSq / sampleCount);
    if (rms <= 1e-6) return -55.0;
    return (20.0 * math.log(rms) / math.ln10).clamp(-55.0, 0.0);
  }

  Future<String?> stopUtteranceCapture() async {
    await _ampSub?.cancel();
    _ampSub = null;
    try {
      if (await _recorder.isRecording()) {
        return await _recorder.stop();
      }
    } catch (e) {
      debugPrint('Lỗi dừng thu âm live: $e');
    }
    return null;
  }

  Future<void> cancelUtteranceCapture() async {
    await _ampSub?.cancel();
    _ampSub = null;
    try {
      if (await _recorder.isRecording()) {
        await _recorder.cancel();
      }
    } catch (e) {
      debugPrint('Lỗi hủy thu âm live: $e');
    }
  }

  /// Sao chép file audio được Import vào thư mục lưu trữ bền vững của app.
  Future<String> copyImportedAudio(String sourcePath) async {
    final sourceFile = File(sourcePath);
    if (!await sourceFile.exists()) {
      throw FileSystemException('Không tìm thấy file audio.', sourcePath);
    }
    final dir = await recordingsDirectory();
    final ts = DateTime.now().millisecondsSinceEpoch;
    final cleanName = p
        .basename(sourcePath)
        .replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final targetPath = p.join(dir.path, 'import_${ts}_$cleanName');
    await sourceFile.copy(targetPath);
    return targetPath;
  }

  void _startListeners() {
    _ampSub?.cancel();
    _ampSub = _recorder
        .onAmplitudeChanged(const Duration(milliseconds: 100))
        .listen((amp) {
      if (_isPaused || _amplitudeController.isClosed) return;
      _amplitudeController.add(_normalizeDbfs(amp.current));
    });

    _durationTimer?.cancel();
    _durationTimer = Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => _emitDuration(),
    );
  }

  void _emitDuration() {
    if (!_durationController.isClosed) {
      _durationController.add(currentDurationMs);
    }
  }

  void _stopListeners() {
    _durationTimer?.cancel();
    _durationTimer = null;
    _ampSub?.cancel();
    _ampSub = null;
  }

  double _normalizeDbfs(double dbfs) {
    // dBFS thường nằm trong [-60, 0]. Chuẩn hóa về [0.05, 1.0].
    final clamped = dbfs.clamp(-55.0, -2.0);
    return ((clamped + 55.0) / 53.0).clamp(0.05, 1.0);
  }

  Future<void> _startAndroidForegroundService() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      if (!_foregroundInitialized) {
        FlutterForegroundTask.init(
          androidNotificationOptions: AndroidNotificationOptions(
            channelId: 'voice_minutes_recording_channel',
            channelName: 'Ghi âm cuộc họp nền',
            channelDescription:
                'Giữ micro hoạt động ổn định khi tắt màn hình hoặc chuyển ứng dụng.',
            channelImportance: NotificationChannelImportance.LOW,
            priority: NotificationPriority.LOW,
          ),
          iosNotificationOptions: const IOSNotificationOptions(
            showNotification: false,
            playSound: false,
          ),
          foregroundTaskOptions: ForegroundTaskOptions(
            eventAction: ForegroundTaskEventAction.nothing(),
            autoRunOnBoot: false,
            allowWakeLock: true,
            allowWifiLock: false,
            stopWithTask: false,
          ),
        );
        _foregroundInitialized = true;
      }

      final perm = await FlutterForegroundTask.checkNotificationPermission();
      if (perm != NotificationPermission.granted) {
        await FlutterForegroundTask.requestNotificationPermission();
      }

      if (!await FlutterForegroundTask.isRunningService) {
        await FlutterForegroundTask.startService(
          serviceId: 101,
          serviceTypes: [ForegroundServiceTypes.microphone],
          notificationTitle: 'AI Voice Minutes',
          notificationText: 'Đang ghi âm cuộc họp...',
          callback: _recordingForegroundCallback,
        );
      }
    } catch (e) {
      debugPrint('Không thể khởi chạy Foreground Service (bỏ qua): $e');
    }
  }

  Future<void> _updateForegroundNotification(String text) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      if (await FlutterForegroundTask.isRunningService) {
        await FlutterForegroundTask.updateService(
          notificationTitle: 'AI Voice Minutes',
          notificationText: text,
        );
      }
    } catch (_) {}
  }

  Future<void> _stopAndroidForegroundService() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      if (await FlutterForegroundTask.isRunningService) {
        await FlutterForegroundTask.stopService();
      }
    } catch (_) {}
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _stopListeners();
    await _pcmSub?.cancel();
    _pcmSub = null;
    try {
      await _recorder.dispose();
    } catch (_) {}
    await _amplitudeController.close();
    await _durationController.close();
  }
}
