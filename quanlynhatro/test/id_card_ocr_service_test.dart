import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:quanlynhatro/services/ai/gemini_client.dart';
import 'package:quanlynhatro/services/ai/id_card_ocr_service.dart';

http.Response okJson(Map<String, dynamic> j) => http.Response.bytes(
    utf8.encode(jsonEncode({
      'candidates': [
        {
          'content': {
            'parts': [
              {'text': jsonEncode(j)}
            ]
          }
        }
      ]
    })),
    200);

void main() {
  group('parseVnDate', () {
    test('hợp lệ', () {
      expect(parseVnDate('25/12/1990'), DateTime(1990, 12, 25));
      expect(parseVnDate(' 1/2/2000 '), DateTime(2000, 2, 1));
      expect(parseVnDate('05-06-1985'), DateTime(1985, 6, 5));
    });
    test('không hợp lệ -> null', () {
      for (final s in [
        null,
        '',
        '31/02/1990',
        '00/01/1990',
        '12/13/1990',
        '1990-12-25',
        'abc',
        '25/12/90'
      ]) {
        expect(parseVnDate(s), isNull, reason: '$s');
      }
    });
  });

  group('parseIdCardResponse (kiểm tra bằng code)', () {
    test('đầy đủ, hợp lệ -> không cảnh báo', () {
      final r = parseIdCardResponse({
        'full_name': '  NGUYỄN VĂN A ',
        'id_number': '012345678901',
        'birth_date': '25/12/1990',
        'permanent_address': 'Phường 1, Quận 2, TP.HCM',
      }, model: 'm');
      expect(r.fullName, 'NGUYỄN VĂN A');
      expect(r.idNumber, '012345678901');
      expect(r.birthDate, DateTime(1990, 12, 25));
      expect(r.permanentAddress, 'Phường 1, Quận 2, TP.HCM');
      expect(r.warnings, isEmpty);
      expect(r.model, 'm');
    });

    test('số có khoảng trắng/dấu được làm sạch rồi mới kiểm tra', () {
      final r = parseIdCardResponse({
        'full_name': 'A',
        'id_number': '012 345 678 901',
        'birth_date': null,
        'permanent_address': null,
      });
      expect(r.idNumber, '012345678901');
      expect(r.warnings, isEmpty);
    });

    test('số không đủ 12 chữ số -> cảnh báo nhưng vẫn trả để người dùng sửa',
        () {
      final r = parseIdCardResponse({
        'full_name': 'A',
        'id_number': '0123456789',
        'birth_date': '01/01/1990',
        'permanent_address': null,
      });
      expect(r.idNumber, '0123456789');
      expect(r.warnings.single, contains('12 chữ số'));
    });

    test('CMND 9 số -> cảnh báo nhẹ (thẻ cũ)', () {
      final r = parseIdCardResponse({
        'full_name': 'A',
        'id_number': '123456789',
        'birth_date': null,
        'permanent_address': null,
      });
      expect(r.warnings.single, contains('CMND'));
    });

    test('ngày sinh sai -> cảnh báo, không điền', () {
      final r = parseIdCardResponse({
        'full_name': 'A',
        'id_number': '012345678901',
        'birth_date': '31/02/1990',
        'permanent_address': null,
      });
      expect(r.birthDate, isNull);
      expect(r.warnings.single, contains('Ngày sinh'));
    });

    test('ngày sinh ở tương lai -> cảnh báo, không điền', () {
      final r = parseIdCardResponse({
        'full_name': 'A',
        'id_number': '012345678901',
        'birth_date': '01/01/2999',
        'permanent_address': null,
      });
      expect(r.birthDate, isNull);
      expect(r.hasWarnings, isTrue);
    });

    test('họ tên rỗng / thiếu số -> cảnh báo', () {
      final r = parseIdCardResponse({
        'full_name': '   ',
        'id_number': null,
        'birth_date': null,
        'permanent_address': '  ',
      });
      expect(r.fullName, isNull);
      expect(r.idNumber, isNull);
      expect(r.permanentAddress, isNull);
      expect(r.warnings.length, 2);
    });

    test('JSON sai kiểu không làm app văng', () {
      final r = parseIdCardResponse({
        'full_name': 5,
        'id_number': ['x'],
        'birth_date': {},
      });
      expect(r.fullName, isNull);
      expect(r.hasWarnings, isTrue);
    });
  });

  test('prompt: chỉ đọc mặt trước, nêu CCCD chip / cũ / CMND 9 số', () {
    expect(idCardPrompt, contains('MẶT TRƯỚC'));
    expect(idCardPrompt, contains('gắn chip'));
    expect(idCardPrompt, contains('CCCD mẫu cũ'));
    expect(idCardPrompt, contains('9 chữ số'));
    expect(idCardResponseSchema['required'], contains('id_number'));
  });

  test('readIdCard: gọi Gemini với schema JSON, trả kết quả đã kiểm tra',
      () async {
    final mc = MockClient((req) async {
      final body = jsonDecode(req.body) as Map;
      expect(body['generationConfig']['responseMimeType'], 'application/json');
      expect(body['generationConfig']['responseSchema']['properties'],
          contains('birth_date'));
      return okJson({
        'full_name': 'TRẦN THỊ B',
        'id_number': '098765432109',
        'birth_date': '02/03/1995',
        'permanent_address': null,
      });
    });
    final svc = IdCardOcrService(
        client: GeminiClient(client: mc, delay: (_) async {}),
        apiKey: 'KEY-GIA',
        models: const ['m1']);
    final r = await svc.readIdCard(Uint8List.fromList([1, 2, 3]));
    expect(r.fullName, 'TRẦN THỊ B');
    expect(r.birthDate, DateTime(1995, 3, 2));
    expect(r.model, 'm1');
    expect(r.warnings, isEmpty);
  });

  test('readIdCard: key sai -> GeminiException invalidKey', () async {
    final mc = MockClient((_) async => http.Response('{}', 403));
    final svc = IdCardOcrService(
        client: GeminiClient(client: mc, delay: (_) async {}),
        apiKey: 'KEY-GIA',
        models: const ['m1']);
    expect(
        () => svc.readIdCard(Uint8List.fromList([1])),
        throwsA(isA<GeminiException>()
            .having((e) => e.kind, 'kind', GeminiErrorKind.invalidKey)));
  });
}
