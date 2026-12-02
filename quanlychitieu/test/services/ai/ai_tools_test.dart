import 'package:flutter_test/flutter_test.dart';
import 'package:quanlychitieu/data/repositories/budget_repository.dart';
import 'package:quanlychitieu/services/ai/ai_assistant.dart';
import 'package:quanlychitieu/services/ai/ai_client.dart';
import 'package:quanlychitieu/services/ai/ai_tools.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../../helpers/fake_ai_client.dart';
import '../../helpers/seed.dart';
import '../../helpers/test_db.dart';

void main() {
  late Database db;
  final tools = AiTools(now: () => DateTime(2026, 12, 3));

  setUp(() async {
    db = await setUpAppDb();
    final food = await categoryId(db, 'Ăn uống', 'expense');
    await addTx(db, type: 'expense', amount: 100000, date: '2026-12-01', categoryId: food, note: 'BÍ-MẬT-GHI-CHÚ');
    await addTx(db, type: 'income', amount: 500000, date: '2026-12-02');
    await addTx(db, type: 'expense', amount: 999, date: '2026-11-01', categoryId: food);
  });
  tearDown(tearDownAppDb);

  group('AiTools', () {
    test('getSummary', () async {
      final r = await tools.call('getSummary', {'start': '2026-12-01', 'end': '2026-12-31'});
      expect(r['income'], 500000);
      expect(r['expense'], 100000);
      expect(r['balance'], 400000);
    });

    test('getCategoryTotals trả tên danh mục và tổng', () async {
      final r = await tools.call(
          'getCategoryTotals', {'type': 'expense', 'start': '2026-12-01', 'end': '2026-12-31'});
      final cats = r['categories'] as List;
      expect(cats.single['name'], 'Ăn uống');
      expect(cats.single['total'], 100000);
    });

    test('getBudgetsStatus', () async {
      final food = await categoryId(db, 'Ăn uống', 'expense');
      await BudgetRepository().upsert(food, 200000);
      final r = await tools.call('getBudgetsStatus', {});
      final b = (r['budgets'] as List).single;
      expect(b['spent'], 100000);
      expect(b['percent'], 50);
    });

    test('getUpcomingDeposits chỉ lấy sổ trong số ngày tới', () async {
      await addDeposit(db, amount: 1000, due: '2026-12-10');
      await addDeposit(db, amount: 2000, due: '2027-06-01');
      final r = await tools.call('getUpcomingDeposits', {'days': 30});
      final list = r['deposits'] as List;
      expect(list.length, 1);
      expect(list.single['amount'], 1000);
    });

    test('getLoansSummary không lộ tên/SĐT/ghi chú', () async {
      final b = await addBorrower(db, 'TÊN-NGƯỜI-VAY');
      final loan = await addLoan(db, borrowerId: b, amount: 1000, due: '2026-12-20');
      await addPayment(db, loan, 400);
      await addLoan(db, borrowerId: b, amount: 50, due: '2026-01-01');
      final r = await tools.call('getLoansSummary', {'direction': 'lend'});
      expect(r['outstanding'], 650);
      expect(r['openLoans'], 2);
      expect(r['overdueLoans'], 1);
      expect(r['nextDueDate'], '2026-01-01');
      expect(r.toString().contains('TÊN-NGƯỜI-VAY'), isFalse);
    });

    test('không kết quả nào chứa ghi chú giao dịch', () async {
      final all = [
        await tools.call('getSummary', {'start': '2026-01-01', 'end': '2026-12-31'}),
        await tools.call('getCategoryTotals', {'type': 'expense', 'start': '2026-01-01', 'end': '2026-12-31'}),
      ];
      expect(all.toString().contains('BÍ-MẬT'), isFalse);
    });

    test('validate tham số', () async {
      Future<void> bad(String name, Map<String, dynamic> args) => expectLater(
          tools.call(name, args), throwsA(isA<AiToolArgException>()), reason: '$name $args');
      await bad('getSummary', {});
      await bad('getSummary', {'start': '2026-12-31', 'end': '2026-12-01'});
      await bad('getSummary', {'start': '2026-02-31', 'end': '2026-12-01'});
      await bad('getSummary', {'start': '2000-01-01', 'end': '2026-12-01'});
      await bad('getCategoryTotals', {'type': 'transfer', 'start': '2026-12-01', 'end': '2026-12-31'});
      await bad('getUpcomingDeposits', {'days': 0});
      await bad('getUpcomingDeposits', {'days': 1000});
      await bad('getUpcomingDeposits', {'days': '30'});
      await bad('getLoansSummary', {'direction': 'x'});
      await bad('deleteEverything', {});
    });

    test('khai báo đúng 5 hàm chỉ đọc', () {
      expect(AiTools.declarations.map((d) => d.name).toList(),
          ['getSummary', 'getCategoryTotals', 'getBudgetsStatus', 'getUpcomingDeposits', 'getLoansSummary']);
    });
  });

  group('AiAssistant', () {
    test('hàm lỗi tham số được trả cho AI để tự sửa; rồi trả lời cuối', () async {
      final seen = <AiMessage>[];
      final fake = FakeAiClient(chatScript: [
        (_) => const AiChatReply(calls: [AiToolCall('getSummary', {'start': 'bad'})]),
        (h) {
          seen.addAll(h);
          return const AiChatReply(text: 'Tháng này bạn chi 100.000đ');
        },
      ]);
      final a = AiAssistant(fake, tools);
      expect(await a.ask('chi bao nhiêu?'), 'Tháng này bạn chi 100.000đ');
      final toolMsg = seen.firstWhere((m) => m.role == 'tool');
      expect(toolMsg.results.single.response.containsKey('error'), isTrue);
    });

    test('dừng sau tối đa 5 vòng gọi hàm', () async {
      var executed = 0;
      final counting = AiTools(now: () => DateTime(2026, 12, 3));
      final fake = FakeAiClient(
        chatLoop: (_) {
          executed++;
          return const AiChatReply(
              calls: [AiToolCall('getSummary', {'start': '2026-12-01', 'end': '2026-12-31'})]);
        },
      );
      final a = AiAssistant(fake, counting);
      final answer = await a.ask('hỏi mãi');
      expect(answer, AiAssistant.limitReply);
      // 5 vòng có thực thi hàm + 1 lần AI đòi thêm bị chặn.
      expect(fake.chatCalls, AiAssistant.maxToolRounds + 1);
      expect(executed, AiAssistant.maxToolRounds + 1);
    });

    test('lỗi giữa chừng không để lại lịch sử dở dang', () async {
      final fake = FakeAiClient(chatScript: [
        (_) => const AiChatReply(calls: [AiToolCall('getBudgetsStatus', {})]),
        (_) => throw const AiException(AiErrorCode.network, 'mất mạng'),
        (_) => const AiChatReply(text: 'ok'),
      ]);
      final a = AiAssistant(fake, tools);
      await expectLater(a.ask('q1'), throwsA(isA<AiException>()));
      expect(a.historyLength, 0);
      expect(await a.ask('q2'), 'ok');
      expect(a.historyLength, 2);
    });
  });
}
