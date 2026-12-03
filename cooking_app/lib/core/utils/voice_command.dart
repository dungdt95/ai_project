import 'vn_text.dart';

/// Lệnh giọng nói trong Cooking Mode (PLAN §4.1).
sealed class VoiceCommand {
  const VoiceCommand();
}

class NextStepCommand extends VoiceCommand {
  const NextStepCommand();
}

class PreviousStepCommand extends VoiceCommand {
  const PreviousStepCommand();
}

class RepeatStepCommand extends VoiceCommand {
  const RepeatStepCommand();
}

/// [seconds] null = không nói thời lượng -> dùng thời lượng của bước hiện tại.
class StartTimerCommand extends VoiceCommand {
  const StartTimerCommand([this.seconds]);
  final int? seconds;
}

/// Câu hỏi tự do, chuyển cho trợ lý AI.
class AskAiCommand extends VoiceCommand {
  const AskAiCommand(this.text);
  final String text;
}

const int _maxTimerSeconds = 6 * 3600;

// Lệnh điều hướng chỉ nhận khi câu ngắn, tránh "thịt đã xong chưa nhỉ?" bị hiểu là "xong".
const int _maxNavigationWords = 5;

const List<String> _timerTriggers = ['hen gio', 'bam gio', 'dat gio'];
const List<String> _previousPhrases = [
  'quay lai',
  'lui lai',
  'buoc truoc',
  'lai truoc',
];
const List<String> _repeatPhrases = ['doc lai', 'nhac lai', 'lap lai'];
const List<String> _nextPhrases = [
  'tiep theo',
  'buoc sau',
  'buoc tiep',
  'sang buoc',
  'tiep',
  'xong',
];

const Map<String, int> _digitWords = {
  'mot': 1,
  'hai': 2,
  'ba': 3,
  'bon': 4,
  'tu': 4,
  'nam': 5,
  'lam': 5,
  'sau': 6,
  'bay': 7,
  'tam': 8,
  'chin': 9,
};

/// Phân tích câu nói (đã nhận dạng thành chữ) thành lệnh. So khớp trên chuỗi bỏ dấu.
VoiceCommand parseVoiceCommand(String text) {
  final normalized = _normalize(text);
  final words = normalized.isEmpty ? <String>[] : normalized.split(' ');

  final timer = _parseTimer(normalized, words);
  if (timer != null) return timer;

  if (words.isNotEmpty && words.length <= _maxNavigationWords) {
    // Thứ tự: lệnh dài/cụ thể trước, "tiep"/"xong" (dễ trùng) để sau cùng.
    if (_containsPhrase(normalized, _previousPhrases)) {
      return const PreviousStepCommand();
    }
    if (_containsPhrase(normalized, _repeatPhrases)) {
      return const RepeatStepCommand();
    }
    if (_containsPhrase(normalized, _nextPhrases)) {
      return const NextStepCommand();
    }
  }
  return AskAiCommand(text.trim());
}

String _normalize(String text) {
  var s = normalizeSearch(text);
  // Tách "5phut" thành "5 phut"; bỏ dấu câu.
  s = s.replaceAllMapped(
    RegExp(r'(\d)([a-z])|([a-z])(\d)'),
    (m) => '${m[1] ?? m[3]} ${m[2] ?? m[4]}',
  );
  s = s.replaceAll(RegExp(r'[^a-z0-9 ]'), ' ');
  return s.replaceAll(RegExp(r'\s+'), ' ').trim();
}

bool _containsPhrase(String normalized, List<String> phrases) {
  final padded = ' $normalized ';
  return phrases.any((p) => padded.contains(' $p '));
}

StartTimerCommand? _parseTimer(String normalized, List<String> words) {
  final padded = ' $normalized ';
  int? triggerEnd;
  for (final t in _timerTriggers) {
    final index = padded.indexOf(' $t ');
    if (index >= 0) {
      // Số từ tính đến hết cụm kích hoạt.
      final before = padded.substring(0, index + t.length + 2).trim();
      triggerEnd = before.isEmpty ? 0 : before.split(' ').length;
      break;
    }
  }
  if (triggerEnd == null) return null;

  final rest = words.sublist(triggerEnd);
  for (var i = 0; i < rest.length; i++) {
    final parsed = _parseNumber(rest, i);
    if (parsed == null) continue;
    final (value, consumed) = parsed;
    final unitIndex = i + consumed;
    final unit = unitIndex < rest.length ? rest[unitIndex] : '';
    final multiplier = switch (unit) {
      'giay' => 1,
      'tieng' => 3600,
      _ => 60, // "phut" hoặc không nói đơn vị
    };
    final seconds = value * multiplier;
    if (seconds <= 0 || seconds > _maxTimerSeconds) {
      return const StartTimerCommand();
    }
    return StartTimerCommand(seconds);
  }
  return const StartTimerCommand();
}

/// Đọc số bắt đầu tại [start]: chữ số ("15") hoặc chữ ("mười lăm", "hai mươi", "ba mươi").
/// Trả về (giá trị, số từ đã dùng) hoặc null.
(int, int)? _parseNumber(List<String> words, int start) {
  final w = words[start];
  final digits = int.tryParse(w);
  if (digits != null) return (digits, 1);

  String at(int i) => i < words.length ? words[i] : '';

  // "muoi" đứng đầu: mười, mười lăm, mười hai...
  if (w == 'muoi') {
    final unit = _digitWords[at(start + 1)];
    return unit == null ? (10, 1) : (10 + unit, 2);
  }
  final tens = _digitWords[w];
  if (tens == null) return null;
  // "hai muoi", "ba muoi lam", "hai muoi mot"...
  if (at(start + 1) == 'muoi' && tens >= 2) {
    final unit = _digitWords[at(start + 2)];
    return unit == null ? (tens * 10, 2) : (tens * 10 + unit, 3);
  }
  // "lam" đứng một mình không phải số.
  if (w == 'lam') return null;
  return (tens, 1);
}
