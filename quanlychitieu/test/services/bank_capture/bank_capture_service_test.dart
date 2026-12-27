import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:quanlychitieu/data/database/app_database.dart';
import 'package:quanlychitieu/data/database/schema.dart' as schema;
import 'package:quanlychitieu/data/models/pending_bank_transaction.dart';
import 'package:quanlychitieu/data/models/wallet.dart';
import 'package:quanlychitieu/data/repositories/category_repository.dart';
import 'package:quanlychitieu/data/repositories/pending_bank_tx_repository.dart';
import 'package:quanlychitieu/data/repositories/settings_repository.dart';
import 'package:quanlychitieu/data/repositories/wallet_repository.dart';
import 'package:quanlychitieu/services/bank_capture/bank_capture_bridge.dart';
import 'package:quanlychitieu/services/bank_capture/bank_capture_service.dart';
import 'package:quanlychitieu/services/bank_capture/bank_registry.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../helpers/seed.dart';

class FakeBankCaptureBridge implements BankCaptureBridge {
  @override
  bool isSupportedPlatform = true;

  bool permissionGranted = true;
  bool? syncedEnabled;
  List<String>? syncedPackages;
  int syncCallCount = 0;
  List<RawBankNotification> queue = [];
  String? pendingRoute;

  final StreamController<RawBankNotification> eventsController =
      StreamController<RawBankNotification>.broadcast();
  final StreamController<String> routeEventsController =
      StreamController<String>.broadcast();

  @override
  Future<bool> isPermissionGranted() async => permissionGranted;

  @override
  Future<void> openPermissionSettings() async {}

  @override
  Future<void> openAppDetailsSettings() async {}

  @override
  Future<void> syncConfig({
    required bool enabled,
    required List<String> packages,
  }) async {
    syncedEnabled = enabled;
    syncedPackages = List<String>.from(packages);
    syncCallCount++;
  }

  @override
  Future<List<RawBankNotification>> drainQueue() async {
    final items = List<RawBankNotification>.from(queue);
    queue.clear();
    return items;
  }

  @override
  Future<String?> consumePendingRoute() async {
    final route = pendingRoute;
    pendingRoute = null;
    return route;
  }

  @override
  Stream<RawBankNotification> get events => eventsController.stream;

  @override
  Stream<String> get routeEvents => routeEventsController.stream;

  Future<void> dispose() async {
    await eventsController.close();
    await routeEventsController.close();
  }
}

void main() {
  var ffiReady = false;

  late Database db;
  late FakeBankCaptureBridge bridge;
  late PendingBankTxRepository pendingRepo;
  late SettingsRepository settingsRepo;
  late CategoryRepository categoryRepo;
  late WalletRepository walletRepo;
  late BankCaptureService service;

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

    bridge = FakeBankCaptureBridge();
    pendingRepo = PendingBankTxRepository();
    settingsRepo = SettingsRepository();
    categoryRepo = CategoryRepository();
    walletRepo = WalletRepository();
    service = BankCaptureService(
      bridge: bridge,
      pendingRepo: pendingRepo,
      settingsRepo: settingsRepo,
      categoryRepo: categoryRepo,
      walletRepo: walletRepo,
    );
  });

  tearDown(() async {
    await bridge.dispose();
    await AppDatabase.resetForTest();
  });

  group('BankCaptureService', () {
    test('syncConfigToNative đồng bộ đúng enabled và packages từ SettingsRepository sang bridge', () async {
      await service.syncConfigToNative();
      expect(bridge.syncCallCount, 1);
      expect(bridge.syncedEnabled, isFalse);
      expect(bridge.syncedPackages, BankRegistry.defaultEnabledPackages);

      await settingsRepo.setBankCaptureEnabled(true);
      await settingsRepo.setBankCapturePackages([
        'com.tpb.mb.gprsandroid',
        'com.mbmobile',
      ]);

      await service.syncConfigToNative();
      expect(bridge.syncCallCount, 2);
      expect(bridge.syncedEnabled, isTrue);
      expect(bridge.syncedPackages, [
        'com.tpb.mb.gprsandroid',
        'com.mbmobile',
      ]);
    });

    test('processRawNotification khi tính năng đang tắt trả 0 và không lưu DB', () async {
      await settingsRepo.setBankCaptureEnabled(false);

      final added = await service.processRawNotification(
        RawBankNotification(
          eventId: 'ev_off_1',
          packageName: 'com.tpb.mb.gprsandroid',
          title: 'Biến động số dư',
          body: 'TK 01234567890 -150,000 VND lúc 12:05 16/12/2026. SD: 5,000,000 VND. ND: HIGHLANDS COFFEE',
          receivedAt: DateTime(2026, 12, 16, 12, 5),
        ),
      );

      expect(added, 0);
      expect(await pendingRepo.countPending(), 0);
    });

    test('processRawNotification khi package không nằm trong whitelist trả 0', () async {
      await settingsRepo.setBankCaptureEnabled(true);
      await settingsRepo.setBankCapturePackages(['com.mbmobile']);

      final added = await service.processRawNotification(
        RawBankNotification(
          eventId: 'ev_not_wl_1',
          packageName: 'com.tpb.mb.gprsandroid',
          title: 'TPBank',
          body: 'TK 01234567890 -150,000 VND lúc 12:05 16/12/2026. SD: 5,000,000 VND. ND: HIGHLANDS COFFEE',
          receivedAt: DateTime(2026, 12, 16, 12, 5),
        ),
      );

      expect(added, 0);
      expect(await pendingRepo.countPending(), 0);
    });

    test('processRawNotification lưu DB đúng với thông báo trừ tiền của TPBank, MB Bank, Techcombank', () async {
      await settingsRepo.setBankCaptureEnabled(true);
      final foodId = await categoryId(db, 'Ăn uống', 'expense');
      final shoppingId = await categoryId(db, 'Mua sắm', 'expense');

      final r1 = await service.processRawNotification(
        RawBankNotification(
          eventId: 'ev_tpb',
          packageName: 'com.tpb.mb.gprsandroid',
          title: 'Biến động số dư',
          body: 'TK 01234567890 -150,000 VND lúc 12:05 16/12/2026. SD: 5,000,000 VND. ND: HIGHLANDS COFFEE',
          receivedAt: DateTime(2026, 12, 16, 12, 5),
        ),
      );
      final r2 = await service.processRawNotification(
        RawBankNotification(
          eventId: 'ev_mb',
          packageName: 'com.mbmobile',
          title: 'MB Bank',
          body: 'TK 098xxx789 | GD: -85,000VND 16/12/26 08:30 | SD: 12,345,000VND | ND: GRABFOOD',
          receivedAt: DateTime(2026, 12, 16, 8, 30),
        ),
      );
      final r3 = await service.processRawNotification(
        RawBankNotification(
          eventId: 'ev_tcb',
          packageName: 'vn.com.techcombank.bb.app',
          title: 'Techcombank',
          body: 'Tài khoản: 1903xxx | Số tiền GD: -200,000 VND | Số dư: 10,000,000 VND | Nội dung: SHOPEE PAY',
          receivedAt: DateTime(2026, 12, 16, 15, 0),
        ),
      );

      expect(r1, 1);
      expect(r2, 1);
      expect(r3, 1);

      final items = await pendingRepo.getPending();
      expect(items, hasLength(3));

      final tpb = items.firstWhere((e) => e.bankCode == 'TPB');
      expect(tpb.amount, 150000);
      expect(tpb.bankName, 'TPBank');
      expect(tpb.suggestedCategoryId, foodId);
      expect(tpb.suggestedNote, 'HIGHLANDS COFFEE');
      expect(tpb.txDate, '2026-12-16');

      final mb = items.firstWhere((e) => e.bankCode == 'MB');
      expect(mb.amount, 85000);
      expect(mb.bankName, 'MB Bank');
      expect(mb.suggestedCategoryId, foodId);
      expect(mb.suggestedNote, 'GRABFOOD');

      final tcb = items.firstWhere((e) => e.bankCode == 'TCB');
      expect(tcb.amount, 200000);
      expect(tcb.bankName, 'Techcombank');
      expect(tcb.suggestedCategoryId, shoppingId);
      expect(tcb.suggestedNote, 'SHOPEE PAY');
    });

    test('map ví mặc định theo packageName ưu tiên ví đã gán và fallback đúng khi archived hoặc không tồn tại', () async {
      await settingsRepo.setBankCaptureEnabled(true);

      final defaultBankWalletId = await walletOfType(db, WalletTypes.bank);
      final customBankWalletId = await walletRepo.insert(
        const Wallet(
          name: 'TPBank Chính',
          type: WalletTypes.bank,
          createdAt: '2026-12-16T00:00:00.000',
        ),
      );
      final ewalletId = await walletRepo.insert(
        const Wallet(
          name: 'Ví MoMo',
          type: WalletTypes.ewallet,
          createdAt: '2026-12-16T00:00:00.000',
        ),
      );

      // 1. Ưu tiên ví đã gán qua setBankWallet.
      await settingsRepo.setBankWallet(
        'com.tpb.mb.gprsandroid',
        customBankWalletId,
      );
      await service.processRawNotification(
        RawBankNotification(
          eventId: 'w_mapped',
          packageName: 'com.tpb.mb.gprsandroid',
          title: 'TPBank',
          body: 'TK 0123 -110,000 VND luc 12:00 16/12/2026. ND: HIGHLANDS',
          receivedAt: DateTime(2026, 12, 16, 12, 0),
        ),
      );

      // 2. Ví đã gán bị archived -> fallback về ví bank còn hoạt động.
      await walletRepo.setArchived(customBankWalletId, true);
      await service.processRawNotification(
        RawBankNotification(
          eventId: 'w_archived',
          packageName: 'com.tpb.mb.gprsandroid',
          title: 'TPBank',
          body: 'TK 0123 -120,000 VND luc 12:10 16/12/2026. ND: CIRCLE K',
          receivedAt: DateTime(2026, 12, 16, 12, 10),
        ),
      );

      // 3. Ví đã gán không tồn tại -> fallback về ví theo defaultWalletType (ewallet).
      await settingsRepo.setBankWallet('com.mservice.momotransfer', 999999);
      await service.processRawNotification(
        RawBankNotification(
          eventId: 'w_missing_momo',
          packageName: 'com.mservice.momotransfer',
          title: 'Thanh toán thành công',
          body: 'Bạn vừa thanh toán 45.000đ cho Phúc Long Coffee',
          receivedAt: DateTime(2026, 12, 16, 12, 20),
        ),
      );

      final items = await pendingRepo.getPending();
      expect(items, hasLength(3));

      final mappedItem = items.firstWhere((e) => e.amount == 110000);
      expect(mappedItem.suggestedWalletId, customBankWalletId);

      final archivedFallbackItem = items.firstWhere((e) => e.amount == 120000);
      expect(archivedFallbackItem.suggestedWalletId, defaultBankWalletId);

      final ewalletFallbackItem = items.firstWhere((e) => e.bankCode == 'MOMO');
      expect(ewalletFallbackItem.suggestedWalletId, ewalletId);
    });

    test('chống trùng dedupeHash: gửi cùng thông báo 2 lần trả 1 rồi 0', () async {
      await settingsRepo.setBankCaptureEnabled(true);
      final raw = RawBankNotification(
        eventId: 'dup_1',
        packageName: 'com.mbmobile',
        title: 'MB Bank',
        body: 'TK 098xxx789 | GD: -85,000VND 16/12/26 08:30 | SD: 12,345,000VND | ND: GRABFOOD',
        receivedAt: DateTime(2026, 12, 16, 8, 30),
      );

      final first = await service.processRawNotification(raw);
      final second = await service.processRawNotification(raw);

      expect(first, 1);
      expect(second, 0);
      expect(await pendingRepo.countPending(), 1);
    });

    test('thông báo OTP và cộng tiền trả 0, không lưu DB', () async {
      await settingsRepo.setBankCaptureEnabled(true);

      final otpRes = await service.processRawNotification(
        RawBankNotification(
          eventId: 'otp_1',
          packageName: 'com.tpb.mb.gprsandroid',
          title: 'TPBank',
          body: 'Mã OTP của bạn là 123456 cho giao dịch -500,000 VND',
          receivedAt: DateTime(2026, 12, 16, 9, 0),
        ),
      );
      final creditRes = await service.processRawNotification(
        RawBankNotification(
          eventId: 'credit_1',
          packageName: 'com.mbmobile',
          title: 'MB Bank',
          body: 'TK 098xxx789 | GD: +1,000,000VND | SD: 13,000,000VND | ND: LUONG',
          receivedAt: DateTime(2026, 12, 16, 9, 5),
        ),
      );

      expect(otpRes, 0);
      expect(creditRes, 0);
      expect(await pendingRepo.countPending(), 0);
    });

    test('drainQueue xử lý nhiều mục cùng lúc và dọn bản ghi đã xử lý quá 30 ngày', () async {
      await settingsRepo.setBankCaptureEnabled(true);
      final now = DateTime.now();

      final oldDismissedId = (await pendingRepo.insertIfNew(
        PendingBankTransaction(
          packageName: 'com.mbmobile',
          bankCode: 'MB',
          bankName: 'MB Bank',
          rawBody: 'TK 098 -50,000 VND',
          amount: 50000,
          txDate: '2026-10-01',
          receivedAt: now.subtract(const Duration(days: 45)).toIso8601String(),
          dedupeHash: 'old_dismissed_hash',
        ),
      ))!;
      await pendingRepo.dismiss(oldDismissedId);

      final recentDismissedId = (await pendingRepo.insertIfNew(
        PendingBankTransaction(
          packageName: 'com.mbmobile',
          bankCode: 'MB',
          bankName: 'MB Bank',
          rawBody: 'TK 098 -60,000 VND',
          amount: 60000,
          txDate: '2026-12-10',
          receivedAt: now.subtract(const Duration(days: 5)).toIso8601String(),
          dedupeHash: 'recent_dismissed_hash',
        ),
      ))!;
      await pendingRepo.dismiss(recentDismissedId);

      bridge.queue = [
        RawBankNotification(
          eventId: 'q1',
          packageName: 'com.tpb.mb.gprsandroid',
          title: 'TPBank',
          body: 'TK 0123 -100,000 VND lúc 10:00 16/12/2026. ND: HIGHLANDS',
          receivedAt: now,
        ),
        RawBankNotification(
          eventId: 'q2',
          packageName: 'com.mbmobile',
          title: 'MB Bank',
          body: 'TK 098xxx | GD: -200,000VND | ND: GRABFOOD',
          receivedAt: now.add(const Duration(minutes: 3)),
        ),
        RawBankNotification(
          eventId: 'q3',
          packageName: 'com.tpb.mb.gprsandroid',
          title: 'TPBank',
          body: 'Mã OTP 654321 cho giao dịch -300,000 VND',
          receivedAt: now.add(const Duration(minutes: 5)),
        ),
      ];

      final added = await service.drainQueue();
      expect(added, 2);
      expect(bridge.queue, isEmpty);
      expect(await pendingRepo.countPending(), 2);

      final allRows = await db.query(
        'pending_bank_transactions',
        orderBy: 'id',
      );
      final hashes = allRows.map((r) => r['dedupe_hash']).toList();
      expect(hashes, isNot(contains('old_dismissed_hash')));
      expect(hashes, contains('recent_dismissed_hash'));
    });

    test('lắng nghe stream events từ FakeBankCaptureBridge và xử lý đúng', () async {
      await settingsRepo.setBankCaptureEnabled(true);
      final received = <RawBankNotification>[];
      final sub = bridge.events.listen(received.add);
      addTearDown(sub.cancel);

      final event = RawBankNotification(
        eventId: 'stream_1',
        packageName: 'vn.com.techcombank.bb.app',
        title: 'Techcombank',
        body: 'Quý khách vừa thanh toán 150,000 VND tại CIRCLE K',
        receivedAt: DateTime(2026, 12, 16, 18, 0),
      );
      bridge.eventsController.add(event);
      await Future<void>.delayed(Duration.zero);

      expect(received, hasLength(1));
      final added = await service.processRawNotification(received.single);
      expect(added, 1);
      expect(await pendingRepo.countPending(), 1);
    });

    test('testParseSample trả kết quả đúng cho mẫu hợp lệ và null cho mẫu OTP/cộng tiền', () async {
      final valid = await service.testParseSample(
        packageName: 'com.tpb.mb.gprsandroid',
        title: 'TPBank',
        body: 'TK 0123 -150,000 VND lúc 12:05 16/12/2026. SD: 5,000,000 VND. ND: HIGHLANDS COFFEE',
      );
      expect(valid, isNotNull);
      expect(valid!.amount, 150000);
      expect(valid.bankCode, 'TPB');
      expect(valid.suggestedNote, 'HIGHLANDS COFFEE');
      expect(valid.suggestedCategoryName, 'Ăn uống');

      final otp = await service.testParseSample(
        packageName: 'com.tpb.mb.gprsandroid',
        title: 'TPBank',
        body: 'Mã xác thực OTP 123456 cho giao dịch 500,000 VND',
      );
      expect(otp, isNull);

      final credit = await service.testParseSample(
        packageName: 'com.mbmobile',
        title: 'MB Bank',
        body: 'TK 098xxx789 | GD: +1,000,000VND | SD: 13,000,000VND | ND: LUONG',
      );
      expect(credit, isNull);
    });
  });
}
