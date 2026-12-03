import 'dart:async';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../core/config/app_config.dart';
import '../../core/providers/app_providers.dart';
import '../../core/services/audio_recorder_service.dart';
import '../../core/utils/formatters.dart';
import '../../models/meeting.dart';
import '../../models/meeting_bookmark.dart';
import '../../models/meeting_status.dart';
import '../library/library_provider.dart';

enum RecorderPhase {
  idle,
  recording,
  paused,
  busy,
}

class RecorderState {
  const RecorderState({
    this.phase = RecorderPhase.idle,
    this.durationMs = 0,
    this.waveform = const [],
    this.bookmarks = const [],
    this.selectedTags = const ['Công việc'],
    this.errorMessage,
  });

  final RecorderPhase phase;
  final int durationMs;
  final List<double> waveform;
  final List<MeetingBookmark> bookmarks;
  final List<String> selectedTags;
  final String? errorMessage;

  bool get isRecordingOrPaused =>
      phase == RecorderPhase.recording || phase == RecorderPhase.paused;

  RecorderState copyWith({
    RecorderPhase? phase,
    int? durationMs,
    List<double>? waveform,
    List<MeetingBookmark>? bookmarks,
    List<String>? selectedTags,
    String? errorMessage,
    bool clearError = false,
  }) {
    return RecorderState(
      phase: phase ?? this.phase,
      durationMs: durationMs ?? this.durationMs,
      waveform: waveform ?? this.waveform,
      bookmarks: bookmarks ?? this.bookmarks,
      selectedTags: selectedTags ?? this.selectedTags,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class RecorderController extends Notifier<RecorderState> {
  static const int _maxBars = 44;
  static const _uuid = Uuid();

  StreamSubscription<double>? _ampSub;
  StreamSubscription<int>? _durSub;
  String _draftMeetingId = '';

  AudioRecorderService get _recorder => ref.read(audioRecorderServiceProvider);

  @override
  RecorderState build() {
    ref.onDispose(() {
      _ampSub?.cancel();
      _durSub?.cancel();
    });
    return const RecorderState();
  }

  void toggleTag(String tag) {
    final current = List<String>.from(state.selectedTags);
    if (current.contains(tag)) {
      current.remove(tag);
    } else {
      current.add(tag);
    }
    state = state.copyWith(selectedTags: current);
  }

  Future<void> startRecording() async {
    if (state.isRecordingOrPaused || state.phase == RecorderPhase.busy) return;
    state = state.copyWith(clearError: true);

    try {
      _draftMeetingId = _uuid.v4();
      await _recorder.startMeetingRecording();

      await _ampSub?.cancel();
      _ampSub = _recorder.amplitudeStream.listen((norm) {
        final nextWave = [...state.waveform, norm];
        if (nextWave.length > _maxBars) {
          nextWave.removeRange(0, nextWave.length - _maxBars);
        }
        state = state.copyWith(waveform: nextWave);
      });

      await _durSub?.cancel();
      _durSub = _recorder.durationMsStream.listen((ms) {
        state = state.copyWith(durationMs: ms);
      });

      state = state.copyWith(
        phase: RecorderPhase.recording,
        durationMs: 0,
        waveform: const [],
        bookmarks: const [],
      );
    } catch (e) {
      state = state.copyWith(
        phase: RecorderPhase.idle,
        errorMessage: 'Không thể bắt đầu ghi âm: $e',
      );
    }
  }

  Future<void> pauseRecording() async {
    if (state.phase != RecorderPhase.recording) return;
    try {
      await _recorder.pause();
      state = state.copyWith(phase: RecorderPhase.paused);
    } catch (e) {
      state = state.copyWith(errorMessage: 'Lỗi tạm dừng ghi âm: $e');
    }
  }

  Future<void> resumeRecording() async {
    if (state.phase != RecorderPhase.paused) return;
    try {
      await _recorder.resume();
      state = state.copyWith(phase: RecorderPhase.recording);
    } catch (e) {
      state = state.copyWith(errorMessage: 'Lỗi tiếp tục ghi âm: $e');
    }
  }

  void addBookmark(String note) {
    if (!state.isRecordingOrPaused) return;
    final cleanNote = note.trim();
    final bookmark = MeetingBookmark(
      id: _uuid.v4(),
      meetingId: _draftMeetingId,
      timestampMs: state.durationMs,
      note: cleanNote.isEmpty ? 'Mốc quan trọng' : cleanNote,
    );
    state = state.copyWith(bookmarks: [...state.bookmarks, bookmark]);
  }

  Future<void> cancelRecording() async {
    await _ampSub?.cancel();
    await _durSub?.cancel();
    _ampSub = null;
    _durSub = null;
    await _recorder.cancelMeetingRecording();
    state = RecorderState(selectedTags: state.selectedTags);
  }

  /// Dừng ghi âm, lưu bản ghi offline vào SQLite trước, trả về `Meeting` đã lưu.
  Future<Meeting?> stopAndSaveMeeting({String? customTitle}) async {
    if (!state.isRecordingOrPaused) return null;
    final savedBookmarks = List<MeetingBookmark>.from(state.bookmarks);
    final savedTags = List<String>.from(state.selectedTags);
    final meetingId =
        _draftMeetingId.isEmpty ? _uuid.v4() : _draftMeetingId;

    state = state.copyWith(phase: RecorderPhase.busy, clearError: true);
    await _ampSub?.cancel();
    await _durSub?.cancel();
    _ampSub = null;
    _durSub = null;

    try {
      final result = await _recorder.stopMeetingRecording();
      if (result == null) {
        state = RecorderState(
          selectedTags: savedTags,
          errorMessage: 'Không lưu được file ghi âm.',
        );
        return null;
      }

      final now = DateTime.now();
      final title = (customTitle != null && customTitle.trim().isNotEmpty)
          ? customTitle.trim()
          : 'Cuộc họp ${AppFormatters.formatDateTime(now)}';

      final meeting = Meeting(
        id: meetingId,
        title: title,
        createdAt: now,
        durationMs: math.max(result.durationMs, 1000),
        audioPath: result.filePath,
        tags: savedTags,
        status: MeetingStatus.recorded,
      );

      final fixedBookmarks = savedBookmarks
          .map((b) => b.copyWith(meetingId: meetingId))
          .toList();

      await ref.read(meetingRepositoryProvider).createMeeting(
            meeting,
            bookmarks: fixedBookmarks,
          );
      await ref.read(libraryMeetingsProvider.notifier).refresh();

      state = RecorderState(selectedTags: savedTags);
      return meeting;
    } catch (e) {
      debugPrint('Lỗi lưu bản ghi âm: $e');
      state = RecorderState(
        selectedTags: savedTags,
        errorMessage: 'Lỗi lưu file ghi âm: $e',
      );
      return null;
    }
  }

  /// Import file ghi âm có sẵn (`.m4a`, `.mp3`, `.wav`) và lưu vào SQLite offline.
  Future<Meeting?> importAudioFile() async {
    if (state.isRecordingOrPaused || state.phase == RecorderPhase.busy) {
      return null;
    }
    state = state.copyWith(clearError: true);

    try {
      final picked = await FilePicker.pickFile(
        dialogTitle: 'Chọn file ghi âm cuộc họp',
        type: FileType.custom,
        allowedExtensions: AppConfig.supportedAudioExtensions,
      );
      if (picked == null || picked.path == null) {
        return null;
      }

      state = state.copyWith(phase: RecorderPhase.busy);
      final copiedPath = await _recorder.copyImportedAudio(picked.path!);

      // Đo thử thời lượng thực tế bằng AudioPlayerService (nếu được hỗ trợ).
      var durationMs = 0;
      try {
        final player = ref.read(audioPlayerServiceProvider);
        final dur = await player.loadFile(copiedPath);
        durationMs = dur?.inMilliseconds ?? 0;
        await player.stop();
      } catch (_) {}

      final now = DateTime.now();
      final rawName = p.basenameWithoutExtension(picked.name);
      final title = rawName.trim().isNotEmpty
          ? rawName.trim()
          : 'Import ${AppFormatters.formatDateTime(now)}';

      final meeting = Meeting(
        id: _uuid.v4(),
        title: title,
        createdAt: now,
        durationMs: durationMs,
        audioPath: copiedPath,
        tags: state.selectedTags,
        status: MeetingStatus.recorded,
      );

      await ref.read(meetingRepositoryProvider).createMeeting(meeting);
      await ref.read(libraryMeetingsProvider.notifier).refresh();

      state = RecorderState(selectedTags: state.selectedTags);
      return meeting;
    } catch (e) {
      state = state.copyWith(
        phase: RecorderPhase.idle,
        errorMessage: 'Không thể import file ghi âm: $e',
      );
      return null;
    }
  }

  Future<void> triggerAnalysis(Meeting meeting) async {
    await ref.read(libraryMeetingsProvider.notifier).analyzeMeeting(meeting);
  }
}

final recorderProvider =
    NotifierProvider<RecorderController, RecorderState>(RecorderController.new);
