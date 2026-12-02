import 'package:sqflite/sqflite.dart';
import '../database/app_database.dart';
import '../models/wallet.dart';
import '../../core/utils/formatters.dart';

/// Lỗi nghiệp vụ của ví; [message] là tiếng Việt, hiển thị được cho người dùng.
class WalletException implements Exception {
  final String message;
  const WalletException(this.message);
  @override
  String toString() => message;
}

class WalletRepository {
  final _db = AppDatabase();

  Future<List<Wallet>> getAll({bool includeArchived = true}) async {
    final db = await _db.database;
    final maps = await db.query(
      'wallets',
      where: includeArchived ? null : 'is_archived = 0',
      orderBy: 'sort_order, id',
    );
    return maps.map(Wallet.fromMap).toList();
  }

  Future<Wallet?> getById(int id) async {
    final db = await _db.database;
    final maps = await db.query('wallets', where: 'id = ?', whereArgs: [id]);
    return maps.isEmpty ? null : Wallet.fromMap(maps.first);
  }

  /// Số dư mọi ví trong **một** query, tính các giao dịch có ngày ≤ [upTo] (mặc định hôm nay,
  /// cùng mốc với `netWorth`):
  /// `initial_balance` + Σ income − Σ expense − Σ transfer đi + Σ transfer đến.
  /// Ví credit: số âm = đang nợ.
  Future<List<WalletBalance>> balances({String? upTo}) async {
    final db = await _db.database;
    final until = upTo ?? toIso(DateTime.now());
    final rows = await db.rawQuery('''
      SELECT w.*,
        w.initial_balance
        + COALESCE((SELECT SUM(CASE t.type WHEN 'income' THEN t.amount ELSE -t.amount END)
                    FROM transactions t
                    WHERE t.wallet_id = w.id AND t.date <= ?
                      AND t.type IN ('income', 'expense', 'transfer')), 0)
        + COALESCE((SELECT SUM(t.amount) FROM transactions t
                    WHERE t.target_wallet_id = w.id AND t.type = 'transfer' AND t.date <= ?), 0)
        AS balance
      FROM wallets w
      ORDER BY w.sort_order, w.id
    ''', [until, until]);
    return rows
        .map((r) => WalletBalance(Wallet.fromMap(r), (r['balance'] as num).toDouble()))
        .toList();
  }

  /// Ví mặc định khi thêm giao dịch (đúng một ví).
  Future<Wallet?> getDefault() async {
    final db = await _db.database;
    final maps = await db.query('wallets', where: 'is_default = 1', limit: 1);
    return maps.isEmpty ? null : Wallet.fromMap(maps.first);
  }

  Future<int> insert(Wallet w) async {
    final db = await _db.database;
    return db.transaction((txn) async {
      if (w.isDefault && w.isArchived) {
        throw const WalletException('Không thể lưu trữ ví mặc định');
      }
      final next = await txn.rawQuery('SELECT COALESCE(MAX(sort_order), -1) + 1 AS n FROM wallets');
      final map = w.toMap()..['sort_order'] = next.first['n'];
      if (w.isDefault) await txn.update('wallets', {'is_default': 0});
      final id = await txn.insert('wallets', map);
      // Luôn có đúng một ví mặc định, kể cả khi ví này là ví đầu tiên.
      await _ensureDefault(txn);
      return id;
    });
  }

  /// Sửa thông tin ví. Loại ví không đổi được (để `payment_method` của giao dịch cũ luôn khớp).
  Future<void> update(Wallet w) async {
    final db = await _db.database;
    await db.transaction((txn) async {
      final current = await txn.query('wallets', where: 'id = ?', whereArgs: [w.id]);
      if (current.isEmpty) return;
      final old = Wallet.fromMap(current.first);
      if ((w.isDefault || old.isDefault) && w.isArchived) {
        throw const WalletException('Không thể lưu trữ ví mặc định. Hãy đặt ví khác làm mặc định trước.');
      }
      final map = w.toMap()
        ..['type'] = old.type
        ..['is_default'] = (w.isDefault || old.isDefault) ? 1 : 0
        ..['sort_order'] = old.sortOrder
        ..['created_at'] = old.createdAt;
      if (w.isDefault) await txn.update('wallets', {'is_default': 0});
      await txn.update('wallets', map, where: 'id = ?', whereArgs: [w.id]);
      await _ensureDefault(txn);
    });
  }

  Future<void> setArchived(int id, bool archived) async {
    final db = await _db.database;
    await db.transaction((txn) async {
      if (archived) {
        final rows = await txn.query('wallets', where: 'id = ? AND is_default = 1', whereArgs: [id]);
        if (rows.isNotEmpty) {
          throw const WalletException(
              'Không thể lưu trữ ví mặc định. Hãy đặt ví khác làm mặc định trước.');
        }
      }
      await txn.update('wallets', {'is_archived': archived ? 1 : 0},
          where: 'id = ?', whereArgs: [id]);
    });
  }

  /// Đặt ví mặc định: bỏ cờ ở mọi ví khác và bật ở ví này trong cùng một transaction.
  Future<void> setDefault(int id) async {
    final db = await _db.database;
    await db.transaction((txn) async {
      final rows = await txn.query('wallets', where: 'id = ?', whereArgs: [id]);
      if (rows.isEmpty) return;
      if ((rows.first['is_archived'] as int? ?? 0) == 1) {
        throw const WalletException('Ví đã lưu trữ không thể đặt làm mặc định');
      }
      await txn.update('wallets', {'is_default': 0});
      await txn.update('wallets', {'is_default': 1}, where: 'id = ?', whereArgs: [id]);
    });
  }

  /// Số giao dịch / mẫu định kỳ đang dùng ví.
  Future<int> usageCount(int id) async {
    final db = await _db.database;
    return _usageCount(db, id);
  }

  Future<int> _usageCount(DatabaseExecutor exec, int id) async {
    final tx = await exec.rawQuery(
        'SELECT COUNT(*) AS n FROM transactions WHERE wallet_id = ? OR target_wallet_id = ?',
        [id, id]);
    final rec = await exec.rawQuery(
        'SELECT COUNT(*) AS n FROM recurring_transactions WHERE wallet_id = ?', [id]);
    return ((tx.first['n'] as int?) ?? 0) + ((rec.first['n'] as int?) ?? 0);
  }

  /// Xóa ví chưa có giao dịch nào. Có giao dịch hoặc là ví mặc định → [WalletException].
  Future<void> delete(int id) async {
    final db = await _db.database;
    await db.transaction((txn) async {
      final used = await _usageCount(txn, id);
      if (used > 0) {
        throw WalletException('Ví đang có $used giao dịch, không thể xóa. Hãy lưu trữ ví thay thế.');
      }
      final def = await txn.query('wallets', where: 'id = ? AND is_default = 1', whereArgs: [id]);
      if (def.isNotEmpty) {
        throw const WalletException('Không thể xóa ví mặc định');
      }
      await txn.delete('wallets', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<void> _ensureDefault(DatabaseExecutor txn) async {
    final rows = await txn.rawQuery(
        'SELECT COUNT(*) AS n FROM wallets WHERE is_default = 1');
    if (((rows.first['n'] as int?) ?? 0) > 0) return;
    await txn.rawUpdate(
        'UPDATE wallets SET is_default = 1 WHERE id = (SELECT id FROM wallets WHERE is_archived = 0 ORDER BY sort_order, id LIMIT 1)');
  }
}
