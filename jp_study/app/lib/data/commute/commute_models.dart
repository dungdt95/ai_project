/// Nguồn nội dung của playlist Nghe rảnh tay (M11.1).
enum CommuteSource {
  lesson('Một bài học'),
  forgetful('Thẻ hay quên'),
  due('Thẻ đến hạn');

  const CommuteSource(this.label);

  final String label;
}

/// Giới hạn cài đặt (kế hoạch M11.2): tốc độ 0.75–1.25x, nghỉ 1–3 s, hẹn giờ 15/30/45 phút.
const commuteSpeedMin = 0.75, commuteSpeedMax = 1.25;
const commuteGapMin = Duration(seconds: 1), commuteGapMax = Duration(seconds: 3);
const defaultCommuteGap = Duration(milliseconds: 1500);
const commuteSleepChoices = [15, 30, 45];

/// Số mục tối đa của một playlist (tránh danh sách quá dài khi có hàng nghìn thẻ).
const commuteMaxItems = 40;

double clampCommuteSpeed(double v) => v.clamp(commuteSpeedMin, commuteSpeedMax);

Duration clampCommuteGap(Duration v) => v < commuteGapMin ? commuteGapMin : (v > commuteGapMax ? commuteGapMax : v);

/// Một mục học (từ vựng hoặc ngữ pháp) làm nguyên liệu cho playlist. Đường dẫn audio còn là tham chiếu
/// tương đối trong gói; việc kiểm file tồn tại do [AudioResolver] lo.
class CommuteItem {
  const CommuteItem({
    required this.uid,
    required this.type,
    required this.label,
    required this.meaningVi,
    required this.mediaDir,
    this.wordAudioRef,
    this.exampleAudioRef,
  });

  final String uid, type, label, meaningVi, mediaDir;

  /// Audio của từ (từ vựng); ngữ pháp không có.
  final String? wordAudioRef;

  /// Audio của câu ví dụ đầu tiên có audio.
  final String? exampleAudioRef;

  bool get hasAudioRef => (wordAudioRef?.isNotEmpty ?? false) || (exampleAudioRef?.isNotEmpty ?? false);
}

/// Trả đường dẫn tuyệt đối nếu file audio tồn tại thật, ngược lại `null`.
typedef AudioResolver = String? Function(String mediaDir, String? ref);

/// Một bước phát: phát file, nghỉ, hoặc đọc nghĩa bằng TTS.
sealed class CommuteStep {
  const CommuteStep();
}

class AudioStep extends CommuteStep {
  const AudioStep(this.path);

  final String path;

  @override
  bool operator ==(Object other) => other is AudioStep && other.path == path;

  @override
  int get hashCode => path.hashCode;

  @override
  String toString() => 'AudioStep($path)';
}

/// Khoảng nghỉ; độ dài do người dùng chỉnh (1–3 s) nên không nằm trong bước.
class GapStep extends CommuteStep {
  const GapStep();

  @override
  bool operator ==(Object other) => other is GapStep;

  @override
  int get hashCode => 1;

  @override
  String toString() => 'GapStep';
}

class SpeakStep extends CommuteStep {
  const SpeakStep(this.text);

  final String text;

  @override
  bool operator ==(Object other) => other is SpeakStep && other.text == text;

  @override
  int get hashCode => text.hashCode;

  @override
  String toString() => 'SpeakStep($text)';
}

/// Các bước của một mục + thông tin hiển thị trên thông báo media.
class CommuteEntry {
  const CommuteEntry({required this.uid, required this.title, required this.meaning, required this.steps});

  final String uid, title, meaning;
  final List<CommuteStep> steps;
}

class CommutePlaylist {
  const CommutePlaylist(this.entries);

  static const empty = CommutePlaylist([]);

  final List<CommuteEntry> entries;

  bool get isEmpty => entries.isEmpty;
  int get length => entries.length;
}

enum CommutePhase { idle, playing, paused }

/// Trạng thái phát cho UI và thông báo media.
class CommuteState {
  const CommuteState({
    this.phase = CommutePhase.idle,
    this.index = 0,
    this.total = 0,
    this.entry,
    this.ttsUnavailable = false,
    this.finished = false,
  });

  static const idle = CommuteState();

  final CommutePhase phase;
  final int index, total;
  final CommuteEntry? entry;

  /// Máy không có giọng `vi-VN`: bỏ bước đọc nghĩa.
  final bool ttsUnavailable;

  /// Đã phát hết playlist (khác với người dùng bấm dừng).
  final bool finished;

  bool get isActive => phase != CommutePhase.idle;
  bool get isPlaying => phase == CommutePhase.playing;

  CommuteState copyWith({
    CommutePhase? phase,
    int? index,
    int? total,
    CommuteEntry? entry,
    bool? ttsUnavailable,
    bool? finished,
  }) => CommuteState(
    phase: phase ?? this.phase,
    index: index ?? this.index,
    total: total ?? this.total,
    entry: entry ?? this.entry,
    ttsUnavailable: ttsUnavailable ?? this.ttsUnavailable,
    finished: finished ?? this.finished,
  );
}
