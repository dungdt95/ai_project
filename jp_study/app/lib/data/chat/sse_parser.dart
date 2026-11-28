import 'dart:async';
import 'dart:convert';

/// Tách luồng byte của Server-Sent Events thành các sự kiện; mỗi phần tử là phần `data` của một sự kiện
/// (nhiều dòng `data:` nối bằng `\n`). Chịu được: dòng/ký tự UTF-8 đa byte bị cắt giữa 2 chunk, `\r\n`, `\r`
/// đứng riêng (kể cả `\r` và `\n` nằm ở 2 chunk khác nhau), nhiều sự kiện trong 1 chunk, dòng trống, dòng chú thích
/// bắt đầu bằng `:`, các trường khác (`event:`, `id:`, `retry:`) bị bỏ qua.
/// Cuối luồng còn sự kiện chưa có dòng trống kết thúc thì vẫn được phát (server đóng kết nối sớm).
Stream<String> parseSseData(Stream<List<int>> bytes) async* {
  final data = <String>[];
  var pending = ''; // dòng dở dang
  var sawCr = false; // ký tự cuối chunk trước là '\r' (có thể đi kèm '\n' ở chunk sau)

  // Trả sự kiện (nếu có) khi gặp dòng trống; null nếu chưa có gì để phát.
  String? onLine(String line) {
    if (line.isEmpty) {
      if (data.isEmpty) return null;
      final out = data.join('\n');
      data.clear();
      return out;
    }
    if (line.startsWith(':')) return null;
    final colon = line.indexOf(':');
    final field = colon < 0 ? line : line.substring(0, colon);
    if (field != 'data') return null;
    var value = colon < 0 ? '' : line.substring(colon + 1);
    if (value.startsWith(' ')) value = value.substring(1);
    data.add(value);
    return null;
  }

  await for (final chunk in bytes.transform(const Utf8Decoder(allowMalformed: true))) {
    if (chunk.isEmpty) continue;
    var text = chunk;
    if (sawCr && text.startsWith('\n')) text = text.substring(1);
    final buf = StringBuffer(pending)..write(text);
    final s = buf.toString();
    var start = 0;
    for (var i = 0; i < s.length; i++) {
      final c = s.codeUnitAt(i);
      if (c != 0x0A && c != 0x0D) continue;
      final ev = onLine(s.substring(start, i));
      if (ev != null) yield ev;
      if (c == 0x0D) {
        if (i + 1 < s.length) {
          if (s.codeUnitAt(i + 1) == 0x0A) i++;
        } else {
          sawCr = true; // '\n' có thể nằm ở đầu chunk kế tiếp
        }
      }
      start = i + 1;
    }
    pending = s.substring(start);
  }
  if (pending.isNotEmpty) {
    final ev = onLine(pending);
    if (ev != null) yield ev;
  }
  if (data.isNotEmpty) yield data.join('\n');
}
