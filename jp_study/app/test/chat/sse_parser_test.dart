import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:jpstudy/data/chat/sse_parser.dart';

Future<List<String>> parse(List<List<int>> parts) => parseSseData(Stream.fromIterable(parts)).toList();

List<int> b(String s) => utf8.encode(s);

void main() {
  test('một sự kiện, kết thúc bằng dòng trống', () async {
    expect(await parse([b('data: {"a":1}\n\n')]), ['{"a":1}']);
  });

  test('nhiều sự kiện trong 1 chunk', () async {
    expect(await parse([b('data: one\n\ndata: two\n\ndata: three\n\n')]), ['one', 'two', 'three']);
  });

  test('dòng bị cắt giữa 2 chunk', () async {
    expect(await parse([b('da'), b('ta: hel'), b('lo\n'), b('\n')]), ['hello']);
  });

  test('UTF-8 đa byte bị cắt giữa chunk (chữ Nhật 3 byte và emoji 4 byte)', () async {
    final bytes = b('data: 日本語✅😀\n\n');
    for (var cut = 1; cut < bytes.length; cut++) {
      final out = await parse([bytes.sublist(0, cut), bytes.sublist(cut)]);
      expect(out, ['日本語✅😀'], reason: 'cắt tại byte $cut');
    }
    // Cắt từng byte một.
    expect(
      await parse([
        for (final x in bytes) [x],
      ]),
      ['日本語✅😀'],
    );
  });

  test('CRLF, CR đơn và hỗn hợp', () async {
    expect(await parse([b('data: a\r\n\r\ndata: b\r\r')]), ['a', 'b']);
    expect(await parse([b('data: a\n\r\ndata: b\n\n')]), ['a', 'b']);
  });

  test('CRLF bị cắt giữa CR và LF ở hai chunk không tạo dòng trống thừa', () async {
    // Nếu LF đầu chunk 2 bị coi là một dòng trống, "x" sẽ bị phát sớm và "y" thành sự kiện riêng.
    expect(await parse([b('data: x\r'), b('\ndata: y\r\n\r\n')]), ['x\ny']);
    expect(await parse([b('data: x\r\n\r'), b('\n')]), ['x']);
  });

  test('nhiều dòng data trong một sự kiện nối bằng LF', () async {
    expect(await parse([b('data: line1\ndata: line2\n\n')]), ['line1\nline2']);
  });

  test('dòng chú thích ":", trường khác và dòng trống thừa bị bỏ qua', () async {
    final out = await parse([b(': keep-alive\n\n\n\nevent: message\nid: 7\nretry: 100\ndata: ok\n\n: another\n')]);
    expect(out, ['ok']);
  });

  test('"data:" không có khoảng trắng, và chỉ bỏ MỘT khoảng trắng đầu', () async {
    expect(await parse([b('data:x\n\ndata:  y\n\n')]), ['x', ' y']);
  });

  test('"data" không có dấu hai chấm là sự kiện rỗng, không làm hỏng luồng', () async {
    expect(await parse([b('data\n\ndata: z\n\n')]), ['', 'z']);
  });

  test('luồng kết thúc không có dòng trống cuối vẫn phát sự kiện dở', () async {
    expect(await parse([b('data: tail')]), ['tail']);
    expect(await parse([b('data: tail\n')]), ['tail']);
  });

  test('luồng rỗng và chỉ có chú thích thì không có sự kiện', () async {
    expect(await parse([]), isEmpty);
    expect(await parse([b(': ping\n\n')]), isEmpty);
  });

  test('chunk rỗng xen giữa không gây lỗi', () async {
    expect(await parse([b('data: a'), <int>[], b('\n\n')]), ['a']);
  });

  test('lỗi của stream nguồn được chuyển tiếp', () async {
    final c = StreamController<List<int>>();
    final check = expectLater(parseSseData(c.stream).toList(), throwsStateError);
    c.add(b('data: a\n\n'));
    c.addError(StateError('mất mạng'));
    await c.close();
    await check;
  });
}
