import '../database/app_database.dart';
import '../models/bank_deposit.dart';
import '../models/bank.dart';
import '../../core/utils/formatters.dart';

class DepositRepository {
  final _db = AppDatabase();

  static const _selectWithBank = '''
    SELECT d.*, b.code as bank_code, b.name as bank_name, b.logo as bank_logo
    FROM bank_deposits d
    LEFT JOIN banks b ON d.bank_id = b.id
  ''';

  BankDeposit _fromRow(Map<String, Object?> m) {
    final dep = BankDeposit.fromMap(m);
    dep.bank = Bank(
      id: m['bank_id'] as int?,
      code: m['bank_code'] as String? ?? '',
      name: m['bank_name'] as String? ?? '',
      logo: m['bank_logo'] as String?,
    );
    return dep;
  }

  Future<List<BankDeposit>> getAll({String? status}) async {
    final db = await _db.database;
    final maps = await db.rawQuery(
      '$_selectWithBank ${status != null ? 'WHERE d.status = ?' : ''} ORDER BY d.due_date ASC',
      [if (status != null) status],
    );
    return maps.map(_fromRow).toList();
  }

  Future<BankDeposit?> getById(int id) async {
    final db = await _db.database;
    final maps = await db.rawQuery('$_selectWithBank WHERE d.id = ?', [id]);
    return maps.isEmpty ? null : _fromRow(maps.first);
  }

  Future<List<BankDeposit>> getUpcoming(int days, {DateTime? now}) async {
    final db = await _db.database;
    final today = now ?? DateTime.now();
    final from = toIso(today);
    final to = toIso(DateTime(today.year, today.month, today.day + days));
    final maps = await db.rawQuery('''
      $_selectWithBank
      WHERE d.status = 'active' AND d.due_date <= ? AND d.due_date >= ?
      ORDER BY d.due_date ASC
    ''', [to, from]);
    return maps.map(_fromRow).toList();
  }

  /// Sổ đang `active` có ngày đáo hạn trong tháng ([year], [month]).
  Future<List<BankDeposit>> getDueInMonth(int year, int month) async {
    final db = await _db.database;
    final maps = await db.rawQuery('''
      $_selectWithBank
      WHERE d.status = 'active' AND d.due_date >= ? AND d.due_date <= ?
      ORDER BY d.due_date ASC
    ''', [toIso(DateTime(year, month, 1)), toIso(DateTime(year, month + 1, 0))]);
    return maps.map(_fromRow).toList();
  }

  Future<double> getTotalActive() async {
    final db = await _db.database;
    final result = await db.rawQuery(
      "SELECT SUM(amount) as total FROM bank_deposits WHERE status = 'active'",
    );
    return (result.first['total'] as num? ?? 0).toDouble();
  }

  Future<int> insert(BankDeposit d) async {
    final db = await _db.database;
    return db.insert('bank_deposits', d.toMap());
  }

  Future<void> update(BankDeposit d) async {
    final db = await _db.database;
    await db.update('bank_deposits', d.toMap(), where: 'id = ?', whereArgs: [d.id]);
  }

  Future<void> delete(int id) async {
    final db = await _db.database;
    await db.delete('bank_deposits', where: 'id = ?', whereArgs: [id]);
  }
}
