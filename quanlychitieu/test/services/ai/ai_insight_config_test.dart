import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:quanlychitieu/data/repositories/budget_repository.dart';
import 'package:quanlychitieu/data/repositories/settings_repository.dart';
import 'package:quanlychitieu/services/ai/ai_client.dart';
import 'package:quanlychitieu/services/ai/ai_config_service.dart';
import 'package:quanlychitieu/services/ai/ai_insight_service.dart';
import 'package:quanlychitieu/services/ai/gemini_client.dart';
import 'package:quanlychitieu/services/backup_restore.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../../helpers/fake_ai_client.dart';
import '../../helpers/seed.dart';
import '../../helpers/test_db.dart';

class _MemStore implements SecretStore {
  final map = <String, String>{};
  @override
  Future<String?> read(String key) async => map[key];
  @override
  Future<void> write(String key, String value) async => map[key] = value;
  @override
  Future<void> delete(String key) async => map.remove(key);
}

void main() {
  late Database db;
  setUp(() async => db = await setUpAppDb());
  tearDown(tearDownAppDb);

  group('AiInsightService', () {
    final now = DateTime(2026, 12, 3, 9, 30);

    test('payload chỉ có số liệu tổng hợp, không có ghi chú', () async {
      final food = await categoryId(db, 'Ăn uống', 'expense');
      await addTx(db, type: 'expense', amount: 100000, date: '2026-12-01', categoryId: food, note: 'GHI-CHÚ-RIÊNG');
      await addTx(db, type: 'expense', amount: 70000, date: '2026-10-05', categoryId: food);
      await addTx(db, type: 'expense', amount: 5, date: '2026-09-05', categoryId: food); // ngoài 3 tháng
      await BudgetRepository().upsert(food, 300000);

      final payload = await AiInsightService().buildPayload(now);
      final months = payload['months'] as List;
      expect(months.map((m) => m['month']), ['2026-10', '2026-11', '2026-12']);
      expect(months[2]['expense'], 100000);
      expect(months[2]['expenseByCategory']['Ăn uống'], 100000);
      expect((payload['budgetsThisMonth'] as List).single['limit'], 300000);
      expect(jsonEncode(payload).contains('GHI-CHÚ'), isFalse);
    });

    test('generate lưu cache theo tháng; cached đọc lại; làm mới ghi đè', () async {
      final svc = AiInsightService();
      expect(await svc.cached(now), isNull);

      final fake = FakeAiClient(jsonResults: [
        {'insights': ['Chi ăn uống tăng', '  ', 'Nên đặt ngân sách', 'c', 'd', 'e', 'f']},
        {'insights': ['Bản mới']},
      ]);
      final first = await svc.generate(fake, now);
      expect(first.bullets.length, 5); // bỏ dòng rỗng, tối đa 5

      final cached = await svc.cached(now);
      expect(cached!.bullets, first.bullets);
      expect(cached.createdAt, now);
      expect(await SettingsRepository().get('ai_insight_2026-12'), isNotNull);
      // Tháng khác không dùng chung cache.
      expect(await svc.cached(DateTime(2027, 1, 5)), isNull);

      await svc.generate(fake, now.add(const Duration(hours: 1)));
      expect((await svc.cached(now))!.bullets, ['Bản mới']);
      expect(fake.jsonPrompts.length, 2);
    });

    test('AI trả rỗng/lỗi → ném lỗi và không ghi cache', () async {
      final svc = AiInsightService();
      final empty = FakeAiClient(jsonResults: [
        {'insights': []},
      ]);
      await expectLater(svc.generate(empty, now), throwsA(isA<AiException>()));
      expect(await svc.cached(now), isNull);
    });

    test('cache hỏng được bỏ qua', () async {
      await SettingsRepository().set('ai_insight_2026-12', 'không phải json');
      expect(await AiInsightService().cached(now), isNull);
    });
  });

  group('AiConfigService', () {
    test('mặc định tắt, model mặc định, createClient ném disabled', () async {
      final cfg = AiConfigService(secrets: _MemStore());
      expect(await cfg.isEnabled(), isFalse);
      expect(await cfg.getModel(), kDefaultGeminiModel);
      expect(await cfg.isReady(), isFalse);
      await expectLater(
          cfg.createClient(),
          throwsA(isA<AiException>().having((e) => e.code, 'code', AiErrorCode.disabled)));
    });

    test('bật + có khóa mới sẵn sàng; xóa khóa thì tắt', () async {
      final cfg = AiConfigService(secrets: _MemStore());
      await cfg.setEnabled(true);
      expect(await cfg.isReady(), isFalse);
      await cfg.setApiKey('  fake-key  ');
      expect(await cfg.getApiKey(), 'fake-key');
      expect(await cfg.isReady(), isTrue);
      expect(await cfg.createClient(), isA<GeminiClient>());
      await cfg.clearApiKey();
      expect(await cfg.isReady(), isFalse);
    });

    test('model không hợp lệ về mặc định', () async {
      final cfg = AiConfigService(secrets: _MemStore());
      await cfg.setModel('gemini-x.y');
      expect(await cfg.getModel(), 'gemini-x.y');
      await cfg.setModel('../evil?x');
      expect(await cfg.getModel(), kDefaultGeminiModel);
    });

    test('backup không chứa khóa API', () async {
      const fakeKey = 'AIzaFAKE-SECRET-KEY-0001';
      final store = _MemStore();
      final cfg = AiConfigService(secrets: store);
      await cfg.setEnabled(true);
      await cfg.setModel('gemini-flash-lite-latest');
      await cfg.setApiKey(fakeKey);
      expect(store.map.values, contains(fakeKey)); // khóa chỉ ở secure storage

      final backup = await BackupRestore.buildBackup(db);
      final json = jsonEncode(backup);
      expect(json.contains(fakeKey), isFalse);
      expect(json.contains('gemini_api_key'), isFalse);
      // Cấu hình không bí mật thì có trong backup.
      final settings = (backup['settings'] as List).cast<Map>();
      expect(settings.any((r) => r['key'] == 'ai_enabled'), isTrue);
    });
  });
}
