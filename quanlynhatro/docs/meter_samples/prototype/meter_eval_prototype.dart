import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;

const prompt = '''Bạn đọc chỉ số công tơ điện cơ tại Việt Nam từ ảnh.
Quy tắc:
- Chỉ số = các trống số MÀU ĐEN trên nền đen (thường 5 chữ số, hàng 10000..1). BỎ QUA trống số MÀU ĐỎ/viền đỏ ngay sau (hàng 1/10).
- KHÔNG lấy: số trên tem kiểm định (vd 25009, 65713), Số SX/serial, năm sản xuất, thông số 220V/50Hz.
- Nếu một trống đang lăn giữa hai số, lấy số NHỎ hơn (số đang rời đi), và ghi chú.
- Đọc thêm nhãn giấy viết tay dán trên công tơ (vd "T2-1") vào room_label nếu có.
Trả về JSON đúng schema.''';

final schema = {
  'type': 'OBJECT',
  'properties': {
    'reading': {'type': 'INTEGER', 'nullable': true},
    'digits': {'type': 'STRING'},
    'confidence': {
      'type': 'STRING',
      'enum': ['high', 'medium', 'low']
    },
    'room_label': {'type': 'STRING', 'nullable': true},
    'note': {'type': 'STRING', 'nullable': true},
  },
  'required': ['reading', 'digits', 'confidence'],
};

Future<http.Response> callApi(String key, String model, String b64) async {
  late http.Response res;
  for (var t = 0; t < 5; t++) {
    try { res = await http.post(
      Uri.parse(
          'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent'),
      headers: {'x-goog-api-key': key, 'content-type': 'application/json'},
      body: jsonEncode({
        'contents': [
          {
            'parts': [
              {
                'inline_data': {'mime_type': 'image/jpeg', 'data': b64}
              },
              {'text': prompt}
            ]
          }
        ],
        'generationConfig': {
          'responseMimeType': 'application/json',
          'responseSchema': schema,
          'temperature': 0
        },
      }),
    ).timeout(const Duration(seconds: 60)); } catch (e) { stderr.writeln("  lan $t: $e"); res = http.Response("{}", 503); }
    if (res.statusCode != 503 && res.statusCode != 429) return res;
    await Future.delayed(Duration(seconds: 4 * (t + 1)));
  }
  return res;
}

Future<void> main(List<String> a) async {
  final key = Platform.environment['GEMINI_API_KEY']!;
  final model = a[1];
  final gt = jsonDecode(File(a[0]).readAsStringSync());
  int ok = 0;
  for (final s in gt['samples']) {
    final raw = img.decodeJpg(
        File('${gt['image_dir']}/${s['file']}').readAsBytesSync())!;
    final small = raw.width > raw.height
        ? img.copyResize(raw, width: 1024)
        : img.copyResize(raw, height: 1024);
    final b64 = base64Encode(img.encodeJpg(small, quality: 80));
    final sw = Stopwatch()..start();
    final res = await callApi(key, model, b64);
    if (res.statusCode != 200) {
      final msg = (jsonDecode(res.body)['error']?['message'] ?? '').toString();
      print('${s['label']}: HTTP ${res.statusCode} ${msg.split('\n').first}');
      continue;
    }
    final txt =
        jsonDecode(res.body)['candidates'][0]['content']['parts'][0]['text'];
    final r = jsonDecode(txt);
    final good = r['reading'] == s['reading'];
    if (good) ok++;
    print(
        '${s['label'].toString().padRight(5)} gt=${s['reading'].toString().padLeft(5)} ai=${r['reading'].toString().padLeft(5)} ${good ? 'OK ' : 'SAI'} conf=${r['confidence']} label=${r['room_label']} ${sw.elapsedMilliseconds}ms ${r['note'] ?? ''}');
  }
  print('=> $model: $ok/${gt['samples'].length}');
}
