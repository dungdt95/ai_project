import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:quanlynhatro/services/ai/bank_reconcile_service.dart';
import 'package:quanlynhatro/services/ai/gemini_client.dart';

ReconcileCandidate cand(int id, String room, int remaining,
        {int month = 12, int year = 2026, String? content}) =>
    ReconcileCandidate(
      invoiceId: id,
      roomNumber: room,
      remaining: remaining,
      month: month,
      year: year,
      transferContent: content ?? 'Phong $room T$month $year',
    );

BankTxn txn(int amount, String content, {String? time}) =>
    BankTxn(amount: amount, content: content, time: time);

MatchSuggestion one(BankTxn t, List<ReconcileCandidate> c) =>
    matchTransactions([t], c).single;

void main() {
  group('contentHasRoom (token riêng)', () {
    test('các dạng được chấp nhận', () {
      for (final s in [
        '101',
        'p101',
        'P101',
        'phong 101',
        'Phòng 101 T12',
        'PHONG101',
        'tien phong 101 thang 12',
        'P.101',
        'nguyen van a chuyen tien 101',
      ]) {
        expect(contentHasRoom(s, '101'), isTrue, reason: s);
      }
    });
    test('không khớp số phòng dài hơn / chứa trong số khác', () {
      for (final s in ['1010', 'phong 1010', '2101', 'p1010', '10', 'phong 1 01']) {
        expect(contentHasRoom(s, '101'), isFalse, reason: s);
      }
    });
    test('số phòng trống không khớp bất kỳ nội dung nào', () {
      expect(contentHasRoom('abc', ''), isFalse);
    });
  });

  group('matchTransactions', () {
    test('mã phòng + đúng số tiền -> strong', () {
      final s = one(txn(2000000, 'PHONG 101 T12'), [cand(1, '101', 2000000)]);
      expect(s.level, MatchLevel.strong);
      expect(s.candidate!.invoiceId, 1);
      expect(s.defaultChecked, isTrue);
      expect(s.payAmount, 2000000);
    });

    test('nội dung có dấu/ký tự lạ vẫn khớp mã phòng', () {
      final s = one(txn(1500000, 'NGUYEN VAN A CK Phòng-101!!'),
          [cand(1, '101', 1500000)]);
      expect(s.level, MatchLevel.strong);
    });

    test('không khớp "1010" khi phòng là 101', () {
      final s = one(txn(2000000, 'phong 1010'), [cand(1, '101', 2000000)]);
      // không có mã phòng; vẫn trùng số tiền duy nhất -> amountOnly (không phải strong)
      expect(s.level, MatchLevel.amountOnly);
      expect(s.defaultChecked, isFalse);
    });

    test('phòng 101 và 1010 cùng tồn tại: nội dung 1010 chỉ về 1010', () {
      final s = one(txn(2000000, 'phong 1010'),
          [cand(1, '101', 2000000), cand(2, '1010', 2000000)]);
      expect(s.level, MatchLevel.strong);
      expect(s.candidate!.invoiceId, 2);
    });

    test('mã phòng + số tiền nhỏ hơn -> partial (tick sẵn, ghi đúng số CK)',
        () {
      final s = one(txn(500000, 'p101'), [cand(1, '101', 2000000)]);
      expect(s.level, MatchLevel.partial);
      expect(s.defaultChecked, isTrue);
      expect(s.payAmount, 500000);
    });

    test('mã phòng + số tiền lớn hơn -> review (không tick, không ghi quá)',
        () {
      final s = one(txn(2500000, 'phong 101'), [cand(1, '101', 2000000)]);
      expect(s.level, MatchLevel.review);
      expect(s.defaultChecked, isFalse);
      expect(s.excess, 500000);
      expect(s.payAmount, 2000000);
    });

    test('không mã phòng + đúng số tiền của DUY NHẤT một HĐ -> amountOnly', () {
      final s = one(txn(1700000, 'chuyen tien nha'),
          [cand(1, '101', 2000000), cand(2, '102', 1700000)]);
      expect(s.level, MatchLevel.amountOnly);
      expect(s.candidate!.roomNumber, '102');
      expect(s.defaultChecked, isFalse);
    });

    test('không mã phòng + nhiều HĐ cùng số tiền -> KHÔNG gợi ý', () {
      final s = one(txn(2000000, 'chuyen tien nha'),
          [cand(1, '101', 2000000), cand(2, '102', 2000000)]);
      expect(s.level, MatchLevel.none);
      expect(s.candidate, isNull);
    });

    test('không mã phòng + không trùng số tiền nào -> none', () {
      final s = one(txn(123456, 'abc'), [cand(1, '101', 2000000)]);
      expect(s.level, MatchLevel.none);
    });

    test('nội dung trống vẫn xử lý được', () {
      final s = one(txn(2000000, ''), [cand(1, '101', 2000000)]);
      expect(s.level, MatchLevel.amountOnly);
    });

    test('nội dung nhắc 2 phòng -> mơ hồ, không gợi ý theo mã phòng', () {
      final s = one(txn(2000000, 'phong 101 va 102'),
          [cand(1, '101', 2000000), cand(2, '102', 2000000)]);
      expect(s.level, MatchLevel.none);
    });

    test('có mã phòng nhưng sai số tiền thì KHÔNG chuyển sang phòng khác theo số tiền',
        () {
      final s = one(txn(1700000, 'phong 101'),
          [cand(1, '101', 2000000), cand(2, '102', 1700000)]);
      expect(s.candidate!.roomNumber, '101');
      expect(s.level, MatchLevel.partial);
    });

    test('mỗi HĐ tối đa 1 giao dịch: 2 giao dịch trùng nhau chỉ 1 được khớp',
        () {
      final r = matchTransactions([
        txn(2000000, 'phong 101', time: '09:00'),
        txn(2000000, 'phong 101', time: '09:05'),
      ], [
        cand(1, '101', 2000000)
      ]);
      expect(r[0].level, MatchLevel.strong);
      expect(r[1].level, MatchLevel.none);
      expect(r.where((s) => s.candidate != null).length, 1);
    });

    test('mỗi giao dịch tối đa 1 HĐ: một phòng nợ 2 tháng, 1 giao dịch', () {
      final c = [
        cand(1, '101', 2000000, month: 11),
        cand(2, '101', 2000000, month: 12),
      ];
      final r = matchTransactions([txn(2000000, 'phong 101')], c);
      expect(r.length, 1);
      expect(r.single.level, MatchLevel.strong);
      expect(r.single.candidate!.invoiceId, 1); // kỳ cũ nhất
    });

    test('phòng nợ 2 tháng, nội dung nêu tháng 12 -> chọn đúng HĐ tháng 12', () {
      final c = [
        cand(1, '101', 2000000, month: 11),
        cand(2, '101', 2000000, month: 12),
      ];
      final s = one(txn(2000000, 'Phong 101 T12 2026'), c);
      expect(s.candidate!.invoiceId, 2);
    });

    test('hai giao dịch cho phòng nợ 2 tháng -> mỗi giao dịch một HĐ khác nhau',
        () {
      final c = [
        cand(1, '101', 2000000, month: 11),
        cand(2, '101', 2000000, month: 12),
      ];
      final r = matchTransactions([
        txn(2000000, 'phong 101 T12 2026', time: 'a'),
        txn(2000000, 'phong 101', time: 'b'),
      ], c);
      expect(r[0].candidate!.invoiceId, 2);
      expect(r[1].candidate!.invoiceId, 1);
      expect({r[0].candidate!.invoiceId, r[1].candidate!.invoiceId}.length, 2);
    });

    test('strong được ưu tiên trước partial khi tranh cùng một HĐ', () {
      // giao dịch 1 (nhỏ hơn) đứng trước nhưng giao dịch 2 đúng số tiền
      final r = matchTransactions([
        txn(500000, 'phong 101', time: 'a'),
        txn(2000000, 'phong 101', time: 'b'),
      ], [
        cand(1, '101', 2000000)
      ]);
      expect(r[1].level, MatchLevel.strong);
      expect(r[0].level, MatchLevel.none);
    });

    test('kết quả giữ đúng thứ tự giao dịch đầu vào', () {
      final txns = [
        txn(1, 'x', time: '1'),
        txn(2000000, 'phong 101', time: '2'),
        txn(3, 'y', time: '3'),
      ];
      final r = matchTransactions(txns, [cand(1, '101', 2000000)]);
      expect(r.map((s) => s.txn), txns);
      expect(r.map((s) => s.level),
          [MatchLevel.none, MatchLevel.strong, MatchLevel.none]);
    });

    test('danh sách rỗng', () {
      expect(matchTransactions([], [cand(1, '101', 1)]), isEmpty);
      expect(matchTransactions([txn(1, 'a')], []).single.level, MatchLevel.none);
    });
  });

  group('parseBankResponse / dedupe', () {
    test('chỉ lấy tiền VÀO, số tiền > 0, bỏ phần tử sai kiểu', () {
      final r = parseBankResponse({
        'transactions': [
          {'amount': 2000000, 'content': ' Phong 101 ', 'time': '05/12 09:41', 'direction': 'in'},
          {'amount': 300000, 'content': 'ra', 'direction': 'out'},
          {'amount': 0, 'content': 'zero', 'direction': 'in'},
          {'amount': -5, 'content': 'am', 'direction': 'in'},
          {'amount': 'abc', 'content': 'x', 'direction': 'in'},
          'rác',
          {'amount': 100000, 'direction': 'in'},
        ]
      });
      expect(r.length, 2);
      expect(r[0].amount, 2000000);
      expect(r[0].content, 'Phong 101');
      expect(r[0].time, '05/12 09:41');
      expect(r[0].isCredit, isTrue);
      expect(r[1].content, '');
      expect(r[1].time, isNull);
    });

    test('thiếu mảng transactions -> rỗng', () {
      expect(parseBankResponse({}), isEmpty);
      expect(parseBankResponse({'transactions': 'x'}), isEmpty);
    });

    test('dedupe: cùng số tiền + nội dung + thời gian (ảnh chồng nhau)', () {
      final r = dedupeTransactions([
        txn(2000000, 'Phong 101', time: '05/12 09:41'),
        txn(2000000, 'PHÒNG 101', time: '05/12 09:41'),
        txn(2000000, 'Phong 101', time: '05/12 10:00'),
      ]);
      expect(r.length, 2);
    });

    test('dedupe: không có thời gian thì giữ nguyên (không chắc là trùng)', () {
      final r = dedupeTransactions([txn(1, 'a'), txn(1, 'a')]);
      expect(r.length, 2);
    });
  });

  test('prompt/schema: chỉ trích xuất, có direction in/out', () {
    expect(bankStatementPrompt, contains('direction'));
    expect(bankStatementPrompt, contains('"in"'));
    final props = bankResponseSchema['properties'] as Map;
    expect(props, contains('transactions'));
  });

  test('extractTransactions: gọi Gemini, trả về tiền vào', () async {
    final mc = MockClient((req) async {
      final body = jsonDecode(req.body) as Map;
      expect(body['generationConfig']['responseMimeType'], 'application/json');
      return http.Response.bytes(
          utf8.encode(jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {
                      'text': jsonEncode({
                        'transactions': [
                          {
                            'amount': 2000000,
                            'content': 'PHONG 101',
                            'time': null,
                            'direction': 'in'
                          },
                          {
                            'amount': 50000,
                            'content': 'cafe',
                            'direction': 'out'
                          },
                        ]
                      })
                    }
                  ]
                }
              }
            ]
          })),
          200);
    });
    final svc = BankReconcileService(
        client: GeminiClient(client: mc, delay: (_) async {}),
        apiKey: 'KEY-GIA',
        models: const ['m1']);
    final r = await svc.extractTransactions(Uint8List.fromList([1, 2]));
    expect(r.single.amount, 2000000);
  });
}
