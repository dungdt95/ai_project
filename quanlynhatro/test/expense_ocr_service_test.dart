import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:quanlynhatro/models/expense.dart';
import 'package:quanlynhatro/repositories/settings_repository.dart';
import 'package:quanlynhatro/services/ai/ai_config_service.dart';
import 'package:quanlynhatro/services/ai/ai_feature_flags.dart';
import 'package:quanlynhatro/services/ai/expense_ocr_service.dart';
import 'package:quanlynhatro/services/ai/gemini_client.dart';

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

class _MemSettings extends SettingsRepository {
  final Map<String, String> store = {};
  @override
  Future<String?> get(String key) async => store[key];
  @override
  Future<void> set(String key, String value) async => store[key] = value;
}

void main() {
  final today = DateTime(2026, 12, 1);

  group('parseExpenseResponse (kiểm tra bằng code)', () {
    test('hóa đơn điện đầy đủ, hợp lệ -> không cảnh báo', () {
      final r = parseExpenseResponse({
        'amount': 3250000,
        'date': '28/11/2026',
        'category': 'electric_total',
        'title': ' Tiền điện   tháng 11 ',
        'meter_used': 920,
      }, today: today);
      expect(r.amount, 3250000);
      expect(r.date, DateTime(2026, 11, 28));
      expect(r.category, ExpenseCategory.electricTotal);
      expect(r.title, 'Tiền điện tháng 11');
      expect(r.meterUsed, 920);
      expect(r.warnings, isEmpty);
    });

    test('số tiền thiếu/âm/quá lớn -> bỏ và cảnh báo', () {
      for (final amt in [null, 0, -5, 5000000000]) {
        final r = parseExpenseResponse({
          'amount': amt,
          'date': null,
          'category': 'other',
          'title': 'x',
          'meter_used': null
        }, today: today);
        expect(r.amount, isNull, reason: '$amt');
        expect(r.hasWarnings, isTrue, reason: '$amt');
      }
    });

    test('số tiền dạng chuỗi có dấu chấm được chuẩn hóa', () {
      final r = parseExpenseResponse({
        'amount': '1.250.000',
        'date': null,
        'category': 'repair',
        'title': null,
        'meter_used': null
      }, today: today);
      expect(r.amount, 1250000);
    });

    test('ngày sai định dạng hoặc ở tương lai -> bỏ ngày + cảnh báo', () {
      final bad = parseExpenseResponse({
        'amount': 100000,
        'date': '31/02/2026',
        'category': 'other',
        'title': 'a',
        'meter_used': null
      }, today: today);
      expect(bad.date, isNull);
      expect(bad.hasWarnings, isTrue);

      final future = parseExpenseResponse({
        'amount': 100000,
        'date': '15/03/2027',
        'category': 'other',
        'title': 'a',
        'meter_used': null
      }, today: today);
      expect(future.date, isNull);
      expect(future.hasWarnings, isTrue);
    });

    test('hạng mục lạ -> other; không có -> null', () {
      final odd = parseExpenseResponse({
        'amount': 1000,
        'date': null,
        'category': 'gas',
        'title': 'Gas',
        'meter_used': null
      }, today: today);
      expect(odd.category, ExpenseCategory.other);
      final none = parseExpenseResponse({
        'amount': 1000,
        'date': null,
        'category': null,
        'title': null,
        'meter_used': null
      }, today: today);
      expect(none.category, isNull);
    });

    test('meter_used chỉ giữ cho điện/nước tổng và phải hợp lý', () {
      final repair = parseExpenseResponse({
        'amount': 1000,
        'date': null,
        'category': 'repair',
        'title': 'a',
        'meter_used': 50
      }, today: today);
      expect(repair.meterUsed, isNull);
      expect(repair.hasWarnings, isFalse);

      final zero = parseExpenseResponse({
        'amount': 1000,
        'date': null,
        'category': 'water_total',
        'title': 'a',
        'meter_used': 0
      }, today: today);
      expect(zero.meterUsed, isNull);
      expect(zero.hasWarnings, isTrue);

      final ok = parseExpenseResponse({
        'amount': 1000,
        'date': null,
        'category': 'water_total',
        'title': 'a',
        'meter_used': 35
      }, today: today);
      expect(ok.meterUsed, 35);
    });
  });

  group('ExpenseOcrService (MockClient)', () {
    test('gọi Gemini với schema JSON, trả kết quả đã kiểm tra', () async {
      final mc = MockClient((req) async {
        final body = jsonDecode(req.body) as Map;
        expect(body['generationConfig']['responseMimeType'],
            'application/json');
        expect(body['generationConfig']['responseSchema']['properties'],
            contains('meter_used'));
        return okJson({
          'amount': 450000,
          'date': '01/11/2026',
          'category': 'water_total',
          'title': 'Tiền nước tháng 10',
          'meter_used': 31,
        });
      });
      final svc = ExpenseOcrService(
          client: GeminiClient(client: mc, delay: (_) async {}),
          apiKey: 'KEY-GIA',
          models: const ['m1']);
      final r = await svc.readReceipt(Uint8List.fromList([1, 2, 3]));
      expect(r.amount, 450000);
      expect(r.category, ExpenseCategory.waterTotal);
      expect(r.meterUsed, 31);
      expect(r.model, 'm1');
      expect(r.warnings, isEmpty);
    });

    test('key sai -> GeminiException invalidKey', () async {
      final mc = MockClient((_) async => http.Response('{}', 403));
      final svc = ExpenseOcrService(
          client: GeminiClient(client: mc, delay: (_) async {}),
          apiKey: 'KEY-GIA',
          models: const ['m1']);
      expect(
          () => svc.readReceipt(Uint8List.fromList([1])),
          throwsA(isA<GeminiException>()
              .having((e) => e.kind, 'kind', GeminiErrorKind.invalidKey)));
    });
  });

  group('Công tắc "Quét biên lai chi phí"', () {
    test('mặc định TẮT; AI tổng tắt hoặc thiếu key thì không hiện', () {
      expect(AiFeatureFlags.defaultExpenseScan, isFalse);
      expect(const AiFeatureFlags().expenseScan, isFalse);
      const on = AiFeatureFlags(aiEnabled: true, hasKey: true);
      expect(on.isVisible(AiFeature.expenseScan), isFalse); // công tắc còn tắt
      expect(on.withSwitch(AiFeature.expenseScan, true).isVisible(AiFeature.expenseScan),
          isTrue);
      const noKey =
          AiFeatureFlags(aiEnabled: true, hasKey: false, expenseScan: true);
      expect(noKey.isVisible(AiFeature.expenseScan), isFalse);
      const aiOff =
          AiFeatureFlags(aiEnabled: false, hasKey: true, expenseScan: true);
      expect(aiOff.isVisible(AiFeature.expenseScan), isFalse);
    });

    test('withSwitch chỉ đổi đúng công tắc', () {
      const base = AiFeatureFlags(aiEnabled: true, hasKey: true);
      final f = base.withSwitch(AiFeature.expenseScan, true);
      expect(f.expenseScan, isTrue);
      expect(f.meterOcr, base.meterOcr);
      expect(f.idCardOcr, base.idCardOcr);
      expect(f.bankReconcile, base.bankReconcile);
    });

    test('AiConfigService lưu khóa riêng, mặc định tắt', () async {
      FlutterSecureStorage.setMockInitialValues({});
      final settings = _MemSettings();
      final cfg = AiConfigService(settings);
      expect(await cfg.isFeatureOn(AiFeature.expenseScan), isFalse);
      await cfg.setFeatureOn(AiFeature.expenseScan, true);
      expect(await cfg.isFeatureOn(AiFeature.expenseScan), isTrue);
      expect(settings.store.keys.single, AiConfigService.keyFeatExpense);
      // các công tắc khác không bị ảnh hưởng
      expect(await cfg.isFeatureOn(AiFeature.idCardOcr), isFalse);
      expect(await cfg.isFeatureOn(AiFeature.meterOcr), isTrue);

      await cfg.setEnabled(true);
      await cfg.setApiKey('KEY-GIA');
      expect((await cfg.getFeatureFlags()).isVisible(AiFeature.expenseScan),
          isTrue);
      await cfg.setFeatureOn(AiFeature.expenseScan, false);
      expect((await cfg.getFeatureFlags()).isVisible(AiFeature.expenseScan),
          isFalse);
    });
  });
}
