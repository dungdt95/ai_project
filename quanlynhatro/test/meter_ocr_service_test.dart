import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:quanlynhatro/services/ai/gemini_client.dart';
import 'package:quanlynhatro/services/ai/meter_ocr_service.dart';

void main() {
  group('checkMeterReading (kiểm tra hợp lý bằng code)', () {
    test('hợp lệ -> không cảnh báo', () {
      expect(
          checkMeterReading(
              reading: 5735,
              prevReading: 5700,
              avgUsage: 40,
              confidence: 'high'),
          isEmpty);
    });
    test('reading null -> cảnh báo', () {
      final w = checkMeterReading(reading: null, prevReading: 100);
      expect(w, hasLength(1));
      expect(w.first, contains('không đọc được'));
    });
    test('reading < prev -> cảnh báo', () {
      final w = checkMeterReading(reading: 90, prevReading: 100);
      expect(w.single, contains('nhỏ hơn số cũ'));
    });
    test('reading == prev -> hợp lệ (dùng 0 kWh)', () {
      expect(checkMeterReading(reading: 100, prevReading: 100, avgUsage: 50),
          isEmpty);
    });
    test('tiêu thụ > 2.5x trung bình -> cảnh báo; đúng 2.5x thì không', () {
      expect(
          checkMeterReading(reading: 200, prevReading: 100, avgUsage: 30)
              .single,
          contains('bất thường'));
      expect(checkMeterReading(reading: 175, prevReading: 100, avgUsage: 30),
          isEmpty); // 75 = 2.5 x 30
      expect(checkMeterReading(reading: 176, prevReading: 100, avgUsage: 30),
          hasLength(1));
    });
    test('không có prev/avg hoặc avg = 0 -> bỏ qua kiểm tra tăng đột biến', () {
      expect(checkMeterReading(reading: 99999), isEmpty);
      expect(checkMeterReading(reading: 500, prevReading: 100, avgUsage: 0),
          isEmpty);
      expect(checkMeterReading(reading: 500, avgUsage: 10), isEmpty);
    });
    test('độ tin cậy thấp -> cảnh báo', () {
      expect(checkMeterReading(reading: 10, confidence: 'low').single,
          contains('không chắc'));
    });
    test('nhiều cảnh báo cùng lúc', () {
      final w = checkMeterReading(
          reading: 50, prevReading: 100, avgUsage: 10, confidence: 'low');
      expect(w, hasLength(2)); // nhỏ hơn số cũ + độ tin cậy thấp
    });
  });

  group('parseMeterResponse', () {
    test('chuẩn hóa nhãn phòng, giữ note/model', () {
      final r = parseMeterResponse({
        'reading': 13151,
        'digits': '13151',
        'confidence': 'high',
        'room_label': 'T2 - 2',
        'note': 'trống đơn vị đang lăn',
      }, model: 'm1', prevReading: 13000, avgUsage: 100);
      expect(r.reading, 13151);
      expect(r.roomLabel, 'T2-2');
      expect(r.note, 'trống đơn vị đang lăn');
      expect(r.model, 'm1');
      expect(r.hasWarnings, isFalse);
    });
    test('reading null/thiếu -> cảnh báo, nhãn rỗng -> null', () {
      final r = parseMeterResponse(
          {'reading': null, 'digits': '', 'room_label': '  '});
      expect(r.reading, isNull);
      expect(r.roomLabel, isNull);
      expect(r.confidence, 'low');
      expect(r.warnings, isNotEmpty);
    });
  });

  group('snapshot prompt + schema đã kiểm chứng 10/10', () {
    test('schema giống nguyên mẫu', () {
      expect(
          jsonEncode(meterResponseSchema),
          '{"type":"OBJECT","properties":{"reading":{"type":"INTEGER","nullable":true},'
          '"digits":{"type":"STRING"},"confidence":{"type":"STRING","enum":["high","medium","low"]},'
          '"room_label":{"type":"STRING","nullable":true},"note":{"type":"STRING","nullable":true}},'
          '"required":["reading","digits","confidence"]}');
    });
    test('prompt điện giữ các quy tắc chống nhiễu', () {
      expect(electricMeterPrompt,
          startsWith('Bạn đọc chỉ số công tơ điện cơ tại Việt Nam từ ảnh.'));
      for (final s in [
        'MÀU ĐEN',
        'MÀU ĐỎ',
        '25009',
        '65713',
        'Số SX/serial',
        'NHỎ hơn',
        'room_label',
        'Trả về JSON đúng schema.',
      ]) {
        expect(electricMeterPrompt, contains(s));
      }
      expect(electricMeterPrompt.split('\n'), hasLength(7));
    });
  });

  test('compressMeterImage: cạnh dài <= 1024, ra JPG', () async {
    final big = img.Image(width: 2000, height: 1000);
    final out = await compressMeterImage(Uint8List.fromList(img.encodePng(big)));
    final dec = img.decodeJpg(out)!;
    expect(dec.width, 1024);
    expect(dec.height, 512);
    final small =
        Uint8List.fromList(img.encodePng(img.Image(width: 300, height: 400)));
    final dec2 = img.decodeJpg(await compressMeterImage(small))!;
    expect([dec2.width, dec2.height], [300, 400]);
  });

  test('compressMeterImage: file không phải ảnh -> lỗi tiếng Việt', () async {
    expect(
        () => compressMeterImage(Uint8List.fromList([1, 2, 3, 4])),
        throwsA(isA<GeminiException>()
            .having((e) => e.kind, 'kind', GeminiErrorKind.badInput)));
  });

  test('MeterOcrService.readMeter dùng prompt điện/nước theo loại', () async {
    final prompts = <String>[];
    final mc = MockClient((req) async {
      final body = jsonDecode(req.body) as Map;
      prompts.add(body['contents'][0]['parts'][1]['text'] as String);
      return http.Response(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {
                      'text': jsonEncode({
                        'reading': 12,
                        'digits': '00012',
                        'confidence': 'high',
                        'room_label': 't1'
                      })
                    }
                  ]
                }
              }
            ]
          }),
          200);
    });
    final svc = MeterOcrService(
        client: GeminiClient(client: mc, delay: (_) async {}),
        apiKey: 'k',
        models: ['m']);
    final e = await svc.readMeter(Uint8List(1), MeterType.electric,
        prevReading: 5, avgUsage: 2);
    expect(e.reading, 12);
    expect(e.roomLabel, 'T1');
    expect(e.warnings, hasLength(1)); // 7 > 2.5 x 2
    await svc.readMeter(Uint8List(1), MeterType.water);
    expect(prompts[0], electricMeterPrompt);
    expect(prompts[1], waterMeterPrompt);
  });
}
