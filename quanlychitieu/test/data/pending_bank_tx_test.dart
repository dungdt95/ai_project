import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quanlychitieu/core/utils/payment_method.dart';
import 'package:quanlychitieu/data/database/schema.dart' as schema;
import 'package:quanlychitieu/data/models/pending_bank_transaction.dart';
import 'package:quanlychitieu/data/repositories/pending_bank_tx_repository.dart';
import 'package:quanlychitieu/data/repositories/settings_repository.dart';
import 'package:quanlychitieu/services/backup_restore.dart';
import 'package:quanlychitieu/services/bank_capture/bank_registry.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/seed.dart';
import '../helpers/test_db.dart';

void main() {
  late Database db;
  late PendingBankTxRepository repo;
  late SettingsRepository settingsRepo;

  setUp(() async {
    db = await setUpAppDb();
    repo = PendingBankTxRepository();
    settingsRepo = SettingsRepository();
  });

  tearDown(() => tearDownAppDb());

  group('Schema v5 migration & backup', () {
    test('cài mới có version 5, bảng pending_bank_transactions và index', () async {
      expect(schema.kDatabaseVersion, 5);
      expect(await db.getVersion(), 5);

      final tables = (await db.rawQuery("SELECT name FROM sqlite_master WHERE type = 'table'"))
          .map((r) => r['name'])
          .toSet();
      expect(tables, contains('pending_bank_transactions'));

      final idx = (await db.rawQuery("SELECT name FROM sqlite_master WHERE type = 'index'"))
          .map((r) => r['name'])
          .toSet();
      expect(idx, contains('idx_pending_bank_status'));
    });

    test('nâng cấp v4 → v5 giữ nguyên dữ liệu cũ và tạo bảng mới', () async {
      final dir = Directory.systemTemp.createTempSync('qlct_mig5');
      addTearDown(() => dir.deleteSync(recursive: true));
      final path = '${dir.path}/m.db';

      final v4 = await databaseFactory.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 4,
          onConfigure: schema.onConfigure,
          onCreate: (d, _) => schema.onCreate(d, 4),
        ),
      );
      final cash = await walletOfType(v4, 'cash');
      final txId = await addTx(
        v4,
        type: 'expense',
        amount: 99000,
        date: '2026-12-10',
        note: 'dữ liệu v4',
        walletId: cash,
      );
      await v4.close();

      final v5 = await databaseFactory.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 5,
          onConfigure: schema.onConfigure,
          onUpgrade: schema.onUpgrade,
        ),
      );
      addTearDown(v5.close);

      expect(await v5.getVersion(), 5);
      final oldTx = (await v5.query('transactions', where: 'id = ?', whereArgs: [txId])).single;
      expect(oldTx['amount'], 99000.0);
      expect(oldTx['note'], 'dữ liệu v4');

      final tables = (await v5.rawQuery("SELECT name FROM sqlite_master WHERE type = 'table'"))
          .map((r) => r['name'])
          .toSet();
      expect(tables, contains('pending_bank_transactions'));
    });

    test('backup v4 không có bảng pending_bank_transactions vẫn restore bình thường vào v5', () async {
      final v4Backup = jsonEncode({
        'schema_version': 4,
        'categories': [
          {'id': 1, 'name': 'Ăn uống', 'type': 'expense', 'is_default': 1},
        ],
        'wallets': [
          {'id': 1, 'name': 'Tiền mặt', 'type': 'cash', 'is_default': 1, 'created_at': 'x'},
        ],
        'transactions': [
          {
            'id': 1,
            'type': 'expense',
            'amount': 50000,
            'category_id': 1,
            'wallet_id': 1,
            'date': '2026-12-16',
            'created_at': 'x',
            'updated_at': 'x',
          },
        ],
      });

      final result = await BackupRestore.restoreFromJson(db, v4Backup);
      expect(result.success, isTrue, reason: result.message);
      expect(await repo.countPending(), 0);
      expect((await db.query('transactions')).single['amount'], 50000.0);
    });

    test('backup v5 xuất và khôi phục pending_bank_transactions đúng thứ tự khóa ngoại', () async {
      expect(BackupRestore.tables.last, 'pending_bank_transactions');
      final food = await categoryId(db, 'Ăn uống', 'expense');
      final bankWallet = await walletOfType(db, 'bank');

      final pendingId = await repo.insertIfNew(PendingBankTransaction(
        packageName: 'com.tpb.mb.gprsandroid',
        bankCode: 'TPB',
        bankName: 'TPBank',
        rawTitle: 'TPBank',
        rawBody: 'TK 0123 -150,000 VND',
        amount: 150000,
        suggestedCategoryId: food,
        suggestedWalletId: bankWallet,
        suggestedNote: 'HIGHLANDS',
        txDate: '2026-12-16',
        receivedAt: '2026-12-16T12:05:00.000',
        dedupeHash: 'hash_v5_1',
      ));
      expect(pendingId, isNotNull);

      final json = jsonEncode(await BackupRestore.buildBackup(db));
      final other = await openTestDb();
      addTearDown(other.close);
      final result = await BackupRestore.restoreFromJson(other, json);
      expect(result.success, isTrue, reason: result.message);

      final restoredRows = await other.query('pending_bank_transactions');
      expect(restoredRows, hasLength(1));
      expect(restoredRows.single['dedupe_hash'], 'hash_v5_1');
      expect(restoredRows.single['amount'], 150000.0);
    });
  });

  group('PendingBankTransaction model', () {
    test('fromMap xử lý an toàn trường null/sai kiểu mà không throw', () {
      final item = PendingBankTransaction.fromMap({
        'id': 5,
        'package_name': null,
        'bank_code': 123,
        'bank_name': 'MB Bank',
        'raw_title': null,
        'raw_body': 'test',
        'amount': 85000,
        'tx_date': '2026-12-16',
        'received_at': '2026-12-16T08:30:00',
        'dedupe_hash': 'abc',
      });
      expect(item.id, 5);
      expect(item.packageName, '');
      expect(item.bankCode, isNull);
      expect(item.amount, 85000.0);
      expect(item.type, 'expense');
      expect(item.status, PendingBankStatus.pending);

      final copied = item.copyWith(status: PendingBankStatus.approved, createdTxId: 10);
      expect(copied.status, PendingBankStatus.approved);
      expect(copied.createdTxId, 10);
      expect(copied.toMap()['created_tx_id'], 10);
    });
  });

  group('PendingBankTxRepository', () {
    PendingBankTransaction sample({
      String hash = 'h1',
      String receivedAt = '2026-12-16T10:00:00.000',
      int? catId,
      int? walletId,
    }) =>
        PendingBankTransaction(
          packageName: 'com.mbmobile',
          bankCode: 'MB',
          bankName: 'MB Bank',
          rawTitle: 'Biến động số dư',
          rawBody: 'TK 098xxx789 | GD: -85,000VND',
          amount: 85000,
          suggestedCategoryId: catId,
          suggestedWalletId: walletId,
          suggestedNote: 'GRABFOOD',
          txDate: '2026-12-16',
          receivedAt: receivedAt,
          dedupeHash: hash,
        );

    test('insertIfNew chống trùng theo dedupe_hash', () async {
      final food = await categoryId(db, 'Ăn uống', 'expense');
      final bank = await walletOfType(db, 'bank');

      final id1 = await repo.insertIfNew(sample(hash: 'dup_hash', catId: food, walletId: bank));
      final id2 = await repo.insertIfNew(sample(hash: 'dup_hash', catId: food, walletId: bank));
      final id3 = await repo.insertIfNew(sample(hash: 'other_hash', catId: food, walletId: bank));

      expect(id1, isNotNull);
      expect(id2, isNull);
      expect(id3, isNotNull);
      expect(await repo.countPending(), 2);
    });

    test('getPending JOIN tên danh mục & ví và sắp xếp mới nhất trước', () async {
      final food = await categoryId(db, 'Ăn uống', 'expense');
      final bank = await walletOfType(db, 'bank');

      await repo.insertIfNew(sample(
        hash: 'old',
        receivedAt: '2026-12-16T08:00:00.000',
        catId: food,
        walletId: bank,
      ));
      await repo.insertIfNew(sample(
        hash: 'new',
        receivedAt: '2026-12-16T12:00:00.000',
        catId: food,
        walletId: bank,
      ));

      final list = await repo.getPending();
      expect(list.map((e) => e.dedupeHash), ['new', 'old']);
      expect(list.first.categoryName, 'Ăn uống');
      expect(list.first.categoryIcon, isNotEmpty);
      expect(list.first.walletName, 'Tài khoản ngân hàng');
    });

    test('approve tạo transaction chi tiêu với đúng payment_method của ví và chống bấm đúp', () async {
      final food = await categoryId(db, 'Ăn uống', 'expense');
      final credit = await walletOfType(db, 'credit');
      final pendingId = await repo.insertIfNew(sample(hash: 'approve_1', catId: food, walletId: credit));
      expect(pendingId, isNotNull);

      final fixedNow = DateTime(2026, 12, 16, 14, 0);
      final txId = await repo.approve(
        pendingId: pendingId!,
        amount: 92000,
        categoryId: food,
        walletId: credit,
        date: '2026-12-16',
        note: 'Ăn trưa',
        now: fixedNow,
      );
      expect(txId, isNotNull);

      // Bấm đúp -> trả null và không tạo thêm transaction.
      final secondTxId = await repo.approve(
        pendingId: pendingId,
        amount: 92000,
        categoryId: food,
        walletId: credit,
        date: '2026-12-16',
        note: 'Ăn trưa',
        now: fixedNow,
      );
      expect(secondTxId, isNull);
      expect(await db.query('transactions'), hasLength(1));

      final tx = (await db.query('transactions', where: 'id = ?', whereArgs: [txId])).single;
      expect(tx['type'], 'expense');
      expect(tx['amount'], 92000.0);
      expect(tx['category_id'], food);
      expect(tx['wallet_id'], credit);
      expect(tx['payment_method'], PaymentMethods.credit);
      expect(tx['ref_type'], isNull);
      expect(tx['ref_id'], isNull);

      final pendingRow =
          (await db.query('pending_bank_transactions', where: 'id = ?', whereArgs: [pendingId]))
              .single;
      expect(pendingRow['status'], PendingBankStatus.approved);
      expect(pendingRow['created_tx_id'], txId);
      expect(await repo.countPending(), 0);
    });

    test('approve thất bại khi amount <= 0 hoặc wallet không tồn tại (rollback)', () async {
      final food = await categoryId(db, 'Ăn uống', 'expense');
      final pendingId = await repo.insertIfNew(sample(hash: 'err_1', catId: food));

      await expectLater(
        () => repo.approve(
          pendingId: pendingId!,
          amount: 0,
          categoryId: food,
          walletId: 1,
          date: '2026-12-16',
        ),
        throwsA(isA<PendingBankTxException>()),
      );

      await expectLater(
        () => repo.approve(
          pendingId: pendingId!,
          amount: 50000,
          categoryId: food,
          walletId: 99999,
          date: '2026-12-16',
        ),
        throwsA(isA<PendingBankTxException>()),
      );

      expect(await repo.countPending(), 1);
      expect(await db.query('transactions'), isEmpty);
    });

    test('dismiss & dismissAllPending cập nhật đúng trạng thái', () async {
      final id1 = (await repo.insertIfNew(sample(hash: 'd1')))!;
      await repo.insertIfNew(sample(hash: 'd2'));
      await repo.insertIfNew(sample(hash: 'd3'));

      expect(await repo.dismiss(id1), isTrue);
      expect(await repo.dismiss(id1), isFalse); // đã dismissed rồi
      expect(await repo.countPending(), 2);

      final dismissedAll = await repo.dismissAllPending();
      expect(dismissedAll, 2);
      expect(await repo.countPending(), 0);
    });

    test('pruneOldHandled chỉ xóa bản ghi đã xử lý quá hạn, giữ nguyên pending và bản ghi mới', () async {
      final now = DateTime(2026, 12, 16, 12, 0);
      final idOldDismissed = (await repo.insertIfNew(sample(
        hash: 'old_dis',
        receivedAt: '2026-11-01T10:00:00.000',
      )))!;
      await repo.dismiss(idOldDismissed);

      final idRecentDismissed = (await repo.insertIfNew(sample(
        hash: 'rec_dis',
        receivedAt: '2026-12-10T10:00:00.000',
      )))!;
      await repo.dismiss(idRecentDismissed);

      await repo.insertIfNew(sample(
        hash: 'old_pending',
        receivedAt: '2026-10-01T10:00:00.000',
      ));

      final deleted = await repo.pruneOldHandled(days: 30, now: now);
      expect(deleted, 1);

      final remaining = await db.query('pending_bank_transactions', orderBy: 'id');
      expect(remaining.map((r) => r['dedupe_hash']), ['rec_dis', 'old_pending']);
    });
  });

  group('SettingsRepository bank capture', () {
    test('mặc định tắt, packages mặc định từ BankRegistry, walletMap rỗng', () async {
      expect(await settingsRepo.isBankCaptureEnabled(), isFalse);
      expect(await settingsRepo.getBankCapturePackages(), BankRegistry.defaultEnabledPackages);
      expect(await settingsRepo.getBankWalletMap(), isEmpty);
    });

    test('lưu và đọc cấu hình bank capture, xử lý JSON hỏng an toàn', () async {
      await settingsRepo.setBankCaptureEnabled(true);
      expect(await settingsRepo.isBankCaptureEnabled(), isTrue);

      await settingsRepo.setBankCapturePackages(['com.mbmobile', 'com.tpb.mb.gprsandroid']);
      expect(
        await settingsRepo.getBankCapturePackages(),
        ['com.mbmobile', 'com.tpb.mb.gprsandroid'],
      );

      await settingsRepo.setBankCapturePackages([]);
      expect(await settingsRepo.getBankCapturePackages(), isEmpty);

      await settingsRepo.setBankWallet('com.mbmobile', 2);
      await settingsRepo.setBankWallet('com.tpb.mb.gprsandroid', 3);
      expect(await settingsRepo.getBankWalletMap(), {
        'com.mbmobile': 2,
        'com.tpb.mb.gprsandroid': 3,
      });

      await settingsRepo.setBankWallet('com.mbmobile', null);
      expect(await settingsRepo.getBankWalletMap(), {'com.tpb.mb.gprsandroid': 3});

      // JSON hỏng không văng lỗi
      await settingsRepo.set('bank_capture_packages', '{invalid');
      await settingsRepo.set('bank_capture_wallet_map', '[1,2,3]');
      expect(await settingsRepo.getBankCapturePackages(), BankRegistry.defaultEnabledPackages);
      expect(await settingsRepo.getBankWalletMap(), isEmpty);
    });
  });
}
