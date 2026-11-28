/// Parser ruby khoan dung cho văn bản không tin cậy (vd câu trả lời của AI): không bao giờ ném lỗi.
library;

import 'ruby.dart';

/// Như [parseRuby] nhưng KHÔNG ném lỗi: khối `{漢字|かな}` hợp lệ thành đoạn ruby, mọi dấu ngoặc sai cú pháp
/// (thiếu `}`, lồng nhau, thiếu `|`, phần đọc không phải kana, `}` lẻ) được giữ nguyên như chữ thường.
/// Các đoạn chữ thường liền nhau được gộp lại. Chuỗi rỗng → danh sách rỗng.
List<RubySegment> parseRubyLenient(String s) {
  final out = <RubySegment>[];
  final plain = StringBuffer();
  void flush() {
    if (plain.isNotEmpty) {
      out.add(RubySegment(plain.toString()));
      plain.clear();
    }
  }

  var i = 0;
  while (i < s.length) {
    final c = s[i];
    if (c != '{') {
      plain.write(c);
      i++;
      continue;
    }
    final close = _closeOf(s, i);
    final seg = close < 0 ? null : _rubyOf(s.substring(i + 1, close));
    if (seg == null) {
      plain.write(c); // '{' lỗi: coi như chữ thường, tiếp tục từ ký tự kế tiếp
      i++;
      continue;
    }
    flush();
    out.add(seg);
    i = close + 1;
  }
  flush();
  return out;
}

/// Vị trí `}` đóng khối bắt đầu tại [open]; -1 nếu gặp `{` khác hoặc hết chuỗi trước khi đóng.
int _closeOf(String s, int open) {
  for (var j = open + 1; j < s.length; j++) {
    if (s[j] == '}') return j;
    if (s[j] == '{') return -1;
  }
  return -1;
}

RubySegment? _rubyOf(String inner) {
  final bar = inner.indexOf('|');
  if (bar <= 0 || bar != inner.lastIndexOf('|')) return null;
  final reading = inner.substring(bar + 1);
  return isKanaOnly(reading) ? RubySegment(inner.substring(0, bar), reading) : null;
}

/// Bỏ ruby, giữ chữ gốc (khoan dung): `{毎朝|まいあさ}パン` → `毎朝パン`; ngoặc lỗi giữ nguyên.
String stripRubyLenient(String s) => parseRubyLenient(s).map((e) => e.text).join();
