import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quanlychitieu/core/utils/formatters.dart';
import 'package:quanlychitieu/core/utils/payment_method.dart';
import 'package:quanlychitieu/core/widgets/empty_state.dart';
import 'package:quanlychitieu/data/database/app_database.dart';
import 'package:quanlychitieu/data/database/schema.dart' as schema;
import 'package:quanlychitieu/data/models/pending_bank_transaction.dart';
import 'package:quanlychitieu/data/repositories/pending_bank_tx_repository.dart';
import 'package:quanlychitieu/features/bank_capture/presentation/pending_bank_tx_screen.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../helpers/seed.dart';

Future<void> _settleDbWidgets(WidgetTester tester) async {
  var quietTicks = 0;
  for (var i = 0; i < 50; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
    if (find.byType(CircularProgressIndicator).evaluate().isEmpty) {
      quietTicks++;
      if (quietTicks >= 3) break;
    } else {
      quietTicks = 0;
    }
  }
  await tester.pumpAndSettle();
}

Future<void> _pumpScreen(WidgetTester tester) async {
  await tester.pumpWidget(
    const ProviderScope(
      child: MaterialApp(
        home: PendingBankTxScreen(),
      ),
    ),
  );
  await _settleDbWidgets(tester);
}

void main() {
  var ffiReady = false;

  late Database db;
  late PendingBankTxRepository pendingRepo;

  setUp(() async {
    if (!ffiReady) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      ffiReady = true;
    }
    db = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: schema.kDatabaseVersion,
        singleInstance: false,
        onConfigure: schema.onConfigure,
        onCreate: schema.onCreate,
        onUpgrade: schema.onUpgrade,
      ),
    );
    AppDatabase.useDatabaseForTest(db);
    pendingRepo = PendingBankTxRepository();
  });

  tearDown(() => AppDatabase.resetForTest());

  group('PendingBankTxScreen', () {
    testWidgets('hiển thị EmptyState khi không có giao dịch chờ duyệt', (tester) async {
      await _pumpScreen(tester);

      expect(find.byType(EmptyState), findsOneWidget);
      expect(
        find.text('Không có giao dịch ngân hàng nào đang chờ duyệt'),
        findsOneWidget,
      );
      expect(find.text('Bỏ qua tất cả'), findsNothing);
      expect(find.text('Cài đặt đọc thông báo'), findsOneWidget);
    });

    testWidgets('hiển thị thẻ giao dịch TPBank & MB Bank và mở rộng xem thông báo gốc', (tester) async {
      final foodId = await tester.runAsync(() => categoryId(db, 'Ăn uống', 'expense'));
      final bankWalletId = await tester.runAsync(() => walletOfType(db, 'bank'));

      await tester.runAsync(() async {
        await pendingRepo.insertIfNew(
          PendingBankTransaction(
            packageName: 'com.tpb.mb.gprsandroid',
            bankCode: 'TPB',
            bankName: 'TPBank',
            rawTitle: 'Biến động số dư TPBank',
            rawBody: 'TK 01234567890 -150,000 VND lúc 12:05 16/12/2026. ND: HIGHLANDS COFFEE',
            amount: 150000,
            suggestedCategoryId: foodId,
            suggestedWalletId: bankWalletId,
            suggestedNote: 'HIGHLANDS COFFEE',
            txDate: '2026-12-16',
            receivedAt: '2026-12-16T12:05:00.000',
            dedupeHash: 'ui_tpb_hash',
          ),
        );
        await pendingRepo.insertIfNew(
          PendingBankTransaction(
            packageName: 'com.mbmobile',
            bankCode: 'MB',
            bankName: 'MB Bank',
            rawTitle: 'MB Bank',
            rawBody: 'TK 098xxx789 | GD: -85,000VND | ND: GRABFOOD',
            amount: 85000,
            suggestedCategoryId: foodId,
            suggestedWalletId: bankWalletId,
            suggestedNote: 'GRABFOOD',
            txDate: '2026-12-16',
            receivedAt: '2026-12-16T10:00:00.000',
            dedupeHash: 'ui_mb_hash',
          ),
        );
      });

      await _pumpScreen(tester);

      expect(find.text('TPBank'), findsOneWidget);
      expect(find.text('-${formatCurrency(150000)}'), findsOneWidget);
      expect(find.text('Đồng ý thêm'), findsWidgets);
      expect(find.text('Bỏ qua'), findsWidgets);
      expect(find.text('Bỏ qua tất cả'), findsOneWidget);

      // Mở rộng thông báo gốc của thẻ đầu tiên (TPBank).
      await tester.tap(find.text('Xem thông báo gốc').first);
      await tester.pumpAndSettle();

      expect(find.text('Biến động số dư TPBank'), findsOneWidget);
      expect(
        find.text('TK 01234567890 -150,000 VND lúc 12:05 16/12/2026. ND: HIGHLANDS COFFEE'),
        findsOneWidget,
      );

      // Cuộn xuống để kiểm tra thẻ MB Bank.
      await tester.drag(find.byType(ListView), const Offset(0, -350));
      await tester.pumpAndSettle();

      expect(find.text('MB Bank'), findsOneWidget);
      expect(find.text('-${formatCurrency(85000)}'), findsOneWidget);
    });

    testWidgets('bấm Đồng ý thêm tạo giao dịch expense mới và chuyển pending sang approved', (tester) async {
      final foodId = await tester.runAsync(() => categoryId(db, 'Ăn uống', 'expense'));
      final bankWalletId = await tester.runAsync(() => walletOfType(db, 'bank'));

      final pendingId = await tester.runAsync(
        () => pendingRepo.insertIfNew(
          PendingBankTransaction(
            packageName: 'com.tpb.mb.gprsandroid',
            bankCode: 'TPB',
            bankName: 'TPBank',
            rawTitle: 'Biến động số dư',
            rawBody: 'TK 0123 -150,000 VND. ND: HIGHLANDS COFFEE',
            amount: 150000,
            suggestedCategoryId: foodId,
            suggestedWalletId: bankWalletId,
            suggestedNote: 'HIGHLANDS COFFEE',
            txDate: '2026-12-16',
            receivedAt: '2026-12-16T12:05:00.000',
            dedupeHash: 'ui_approve_hash',
          ),
        ),
      );

      await _pumpScreen(tester);

      await tester.tap(find.widgetWithText(FilledButton, 'Đồng ý thêm'));
      await _settleDbWidgets(tester);

      expect(find.byType(EmptyState), findsOneWidget);
      expect(
        find.text('Đã thêm chi tiêu ${formatCurrency(150000)}'),
        findsOneWidget,
      );

      final txRows = await tester.runAsync(() => db.query('transactions'));
      expect(txRows, hasLength(1));
      final tx = txRows!.single;
      expect(tx['type'], 'expense');
      expect(tx['amount'], 150000.0);
      expect(tx['category_id'], foodId);
      expect(tx['wallet_id'], bankWalletId);
      expect(tx['payment_method'], PaymentMethods.qr);
      expect(tx['date'], '2026-12-16');
      expect(tx['note'], 'HIGHLANDS COFFEE');

      final pendingRows = await tester.runAsync(
        () => db.query(
          'pending_bank_transactions',
          where: 'id = ?',
          whereArgs: [pendingId],
        ),
      );
      expect(pendingRows!.single['status'], PendingBankStatus.approved);
      expect(pendingRows.single['created_tx_id'], tx['id']);
      expect(await tester.runAsync(() => pendingRepo.countPending()), 0);
    });

    testWidgets('bấm Bỏ qua chuyển pending sang dismissed và không tạo transaction', (tester) async {
      final foodId = await tester.runAsync(() => categoryId(db, 'Ăn uống', 'expense'));
      final bankWalletId = await tester.runAsync(() => walletOfType(db, 'bank'));

      final pendingId = await tester.runAsync(
        () => pendingRepo.insertIfNew(
          PendingBankTransaction(
            packageName: 'com.mbmobile',
            bankCode: 'MB',
            bankName: 'MB Bank',
            rawBody: 'TK 098xxx789 | GD: -85,000VND | ND: GRABFOOD',
            amount: 85000,
            suggestedCategoryId: foodId,
            suggestedWalletId: bankWalletId,
            suggestedNote: 'GRABFOOD',
            txDate: '2026-12-16',
            receivedAt: '2026-12-16T10:00:00.000',
            dedupeHash: 'ui_dismiss_hash',
          ),
        ),
      );

      await _pumpScreen(tester);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Bỏ qua'));
      await _settleDbWidgets(tester);

      expect(find.byType(EmptyState), findsOneWidget);
      expect(find.text('Đã bỏ qua giao dịch'), findsOneWidget);

      final txRows = await tester.runAsync(() => db.query('transactions'));
      expect(txRows, isEmpty);

      final pendingRows = await tester.runAsync(
        () => db.query(
          'pending_bank_transactions',
          where: 'id = ?',
          whereArgs: [pendingId],
        ),
      );
      expect(pendingRows!.single['status'], PendingBankStatus.dismissed);
      expect(pendingRows.single['created_tx_id'], isNull);
      expect(await tester.runAsync(() => pendingRepo.countPending()), 0);
    });

    testWidgets('bấm Bỏ qua tất cả hiện hộp thoại xác nhận và xóa hết danh sách khi xác nhận', (tester) async {
      final foodId = await tester.runAsync(() => categoryId(db, 'Ăn uống', 'expense'));
      final bankWalletId = await tester.runAsync(() => walletOfType(db, 'bank'));

      await tester.runAsync(() async {
        await pendingRepo.insertIfNew(
          PendingBankTransaction(
            packageName: 'com.tpb.mb.gprsandroid',
            bankCode: 'TPB',
            bankName: 'TPBank',
            rawBody: 'TK 0123 -150,000 VND',
            amount: 150000,
            suggestedCategoryId: foodId,
            suggestedWalletId: bankWalletId,
            suggestedNote: 'HIGHLANDS',
            txDate: '2026-12-16',
            receivedAt: '2026-12-16T12:05:00.000',
            dedupeHash: 'ui_all_1',
          ),
        );
        await pendingRepo.insertIfNew(
          PendingBankTransaction(
            packageName: 'com.mbmobile',
            bankCode: 'MB',
            bankName: 'MB Bank',
            rawBody: 'TK 098 -85,000 VND',
            amount: 85000,
            suggestedCategoryId: foodId,
            suggestedWalletId: bankWalletId,
            suggestedNote: 'GRABFOOD',
            txDate: '2026-12-16',
            receivedAt: '2026-12-16T10:00:00.000',
            dedupeHash: 'ui_all_2',
          ),
        );
      });

      await _pumpScreen(tester);

      // Mở hộp thoại xác nhận nhưng bấm Hủy -> danh sách vẫn còn nguyên.
      await tester.tap(find.text('Bỏ qua tất cả'));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(
        find.text(
          'Toàn bộ giao dịch ngân hàng đang chờ duyệt sẽ bị bỏ qua. Bạn có chắc chắn?',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('TPBank'), findsOneWidget);
      expect(await tester.runAsync(() => pendingRepo.countPending()), 2);

      // Mở lại hộp thoại xác nhận và bấm nút xác nhận.
      await tester.tap(find.text('Bỏ qua tất cả'));
      await tester.pumpAndSettle();

      final confirmButton = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(TextButton, 'Bỏ qua tất cả'),
      );
      await tester.tap(confirmButton);
      await _settleDbWidgets(tester);

      expect(find.byType(EmptyState), findsOneWidget);
      expect(find.text('Đã bỏ qua tất cả giao dịch chờ duyệt'), findsOneWidget);
      expect(await tester.runAsync(() => pendingRepo.countPending()), 0);
      expect(await tester.runAsync(() => db.query('transactions')), isEmpty);
    });

    testWidgets('không overflow trên màn hình nhỏ 360x640', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final foodId = await tester.runAsync(() => categoryId(db, 'Ăn uống', 'expense'));
      final bankWalletId = await tester.runAsync(() => walletOfType(db, 'bank'));

      await tester.runAsync(() async {
        await pendingRepo.insertIfNew(
          PendingBankTransaction(
            packageName: 'vn.com.techcombank.bb.app',
            bankCode: 'TCB',
            bankName: 'Techcombank',
            rawTitle: 'Thông báo biến động số dư tài khoản thanh toán',
            rawBody:
                'Tài khoản: 1903xxx | Số tiền GD: -125,000,000 VND | Số dư: 500,000,000 VND | Nội dung: Thanh toán đơn hàng dài trên sàn thương mại điện tử',
            amount: 125000000,
            suggestedCategoryId: foodId,
            suggestedWalletId: bankWalletId,
            suggestedNote:
                'Thanh toán đơn hàng rất dài trên sàn thương mại điện tử',
            txDate: '2026-12-16',
            receivedAt: '2026-12-16T15:00:00.000',
            dedupeHash: 'ui_360x640_hash',
          ),
        );
      });

      await _pumpScreen(tester);

      expect(find.text('Techcombank'), findsOneWidget);
      expect(find.text('-${formatCurrency(125000000)}'), findsOneWidget);
      expect(find.text('Đồng ý thêm'), findsOneWidget);
      expect(find.text('Bỏ qua'), findsOneWidget);

      await tester.tap(find.text('Xem thông báo gốc'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  });
}
