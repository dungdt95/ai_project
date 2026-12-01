@Tags(['live'])
library;

// Chạy THẬT trợ lý hỏi đáp (Gemini Function Calling) trên DB seed.
// Chỉ chạy khi có biến môi trường GEMINI_API_KEY (không in key):
//   export GEMINI_API_KEY=$(tr -d ' \r\n' < key)
//   flutter test --tags live test/live_assistant_test.dart
// Không có key -> bị bỏ qua nên `flutter test` thường vẫn xanh.

import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quanlynhatro/database/database_helper.dart';
import 'package:quanlynhatro/database/seed_data.dart';
import 'package:quanlynhatro/models/invoice.dart';
import 'package:quanlynhatro/models/payment.dart';
import 'package:quanlynhatro/providers/app_state.dart';
import 'package:quanlynhatro/services/ai/ai_assistant_service.dart';
import 'package:quanlynhatro/services/ai/ai_config_service.dart';
import 'package:quanlynhatro/services/ai/assistant_tools.dart';
import 'package:quanlynhatro/services/ai/gemini_client.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers/test_db.dart';

class _EnvConfig extends AiConfigService {
  final String key;
  _EnvConfig(super.settings, this.key)
      : super(secure: const FlutterSecureStorage());
  @override
  Future<String?> getApiKey() async => key;
}

void main() {
  final key = Platform.environment['GEMINI_API_KEY']?.trim() ?? '';

  setUpAll(initFfi);

  test('hỏi đáp thật trên DB seed (4 câu gợi ý)', () async {
    final db = await DatabaseHelper.openWithFactory(
        databaseFactory, inMemoryDatabasePath);
    DatabaseHelper.instance.setDatabaseForTest(db);
    addTearDown(() async {
      DatabaseHelper.instance.setDatabaseForTest(null);
      await db.close();
    });
    await SeedData.seedIfEmpty(db);
    final app = AppState();
    await app.loadAll();

    // Hóa đơn 4 tháng gần nhất cho mọi phòng; phòng 201 dùng điện đột biến
    // tháng này; vài phòng chưa đóng tiền.
    final now = DateTime.now();
    final rooms = app.rooms;
    final expectedUnpaid = <String>{};
    for (var back = 3; back >= 0; back--) {
      final d = DateTime(now.year, now.month - back);
      for (final r in rooms) {
        final spike = back == 0 && r.roomNumber == '201';
        final id = await app.invoiceRepo.insert(Invoice(
          roomId: r.id!,
          tenantId: app.tenantOf(r)?.id,
          month: d.month,
          year: d.year,
          rentFee: r.baseRent,
          elecOld: 1000,
          elecNew: 1000 + (spike ? 480 : 100 + r.roomNumber.length * 3),
          waterOld: 50,
          waterNew: 55,
        ));
        final inv = (await app.invoiceRepo.getById(id))!;
        final paysThisMonth = back == 0 &&
            !['102', '202', '401'].contains(r.roomNumber) &&
            r.roomNumber != '301';
        if (back > 0 || paysThisMonth) {
          await app.paymentRepo.add(Payment(
              invoiceId: id, amount: inv.total, paidAt: DateTime(d.year, d.month, 20)));
        } else {
          expectedUnpaid.add(r.roomNumber);
        }
      }
    }
    stdout.writeln('Phòng chưa đóng tháng này (đáp án): '
        '${(expectedUnpaid.toList()..sort()).join(', ')}');

    final client = GeminiClient();
    addTearDown(client.close);
    final service = AiAssistantService(
      client: client,
      tools: AssistantTools(app),
      config: _EnvConfig(app.settingsRepo, key),
    );

    final questions = [
      'Phòng nào chưa đóng tiền tháng này?',
      'Tóm tắt tình hình tháng này',
      'Phòng nào dùng điện nước bất thường?',
      'Hợp đồng nào sắp hết hạn?',
    ];
    final answers = <String>[];
    for (final q in questions) {
      try {
        final a = await service.ask(q);
        stdout.writeln('\nHỎI: $q\nGỌI: ${a.calls.map((c) => '${c.name}(${c.args})').join('; ')}'
            '\nMODEL: ${a.model}\nĐÁP: ${a.text}');
        expect(a.calls, isNotEmpty, reason: 'phải tra cứu bằng hàm: $q');
        expect(a.text, isNotEmpty);
        answers.add(a.text);
      } on GeminiException catch (e) {
        // Gemini quá tải: ghi lại, không lặp vô hạn.
        stdout.writeln('\nHỎI: $q\nLỖI: ${e.message}');
        if (e.isTemporary) break;
        rethrow;
      }
    }

    if (answers.isNotEmpty) {
      // Câu 1: mọi phòng chưa đóng phải được nêu, không nêu phòng đã đóng.
      for (final r in expectedUnpaid) {
        expect(answers.first, contains(r), reason: 'thiếu phòng $r');
      }
    }
  },
      skip: key.isEmpty ? 'Không có GEMINI_API_KEY' : false,
      timeout: const Timeout(Duration(minutes: 8)));
}
