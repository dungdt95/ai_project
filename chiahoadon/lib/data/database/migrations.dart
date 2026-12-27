import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants/db_constants.dart';
import '../../core/utils/vn_text.dart';
import '../../domain/models/enums.dart';
import '../../domain/settlement/debt_simplifier.dart';
import '../../domain/stats/stats_models.dart';

/// Nâng cấp lược đồ qua từng phiên bản (PLAN §4.5).
///
/// Quy tắc bắt buộc:
/// - **Không bao giờ** `DROP COLUMN` hay `DROP TABLE` — dữ liệu người dùng là
///   thứ duy nhất không tạo lại được, và app không có bản sao trên cloud.
/// - Cột mới luôn có `DEFAULT`, để bản ghi cũ đọc được ngay mà không cần backfill.
/// - Mỗi phiên bản là một hàm riêng, chạy tuần tự, nên nhảy từ v1 lên v5 vẫn đúng.
/// - **Đổi `schema.dart` thì phải tăng `AppConstants.dbVersion` và thêm một bước
///   ở đây.** Thiếu bước này, máy đã cài bản cũ sẽ giữ nguyên lược đồ cũ và app
///   đổ lỗi ngay khi ghi — xem 13.13.
class Migrations {
  const Migrations._();

  /// Khóa là phiên bản **đích** của bước nâng cấp.
  static final Map<int, Future<void> Function(Database db)> steps = {
    2: _addBillTitleNorm,
    3: _addItemPresets,
    4: _addSettlementSyncColumns,
    5: reconcileBillPayments,
    6: _addItemPresetPinned,
  };

  /// Chạy mọi bước từ [from] (không bao gồm) tới [to] (bao gồm).
  static Future<void> run(Database db, int from, int to) async {
    for (var version = from + 1; version <= to; version++) {
      final step = steps[version];
      if (step == null) {
        throw StateError(
          'Thiếu bước nâng cấp DB lên phiên bản $version. '
          'Kiểm tra Migrations.steps.',
        );
      }
      await step(db);
    }
  }

  /// v2 — thêm cột tìm kiếm không dấu cho hóa đơn (SPEC FR-3.12).
  ///
  /// Hóa đơn cũ được điền lại giá trị ngay trong bước này: `title_norm` phải
  /// sinh bằng `VnText.normalize`, mà SQLite không có hàm bỏ dấu tiếng Việt,
  /// nên phải tính bằng Dart rồi ghi ngược xuống.
  static Future<void> _addBillTitleNorm(Database db) async {
    await db.execute(
      "ALTER TABLE ${Tables.bills} ADD COLUMN title_norm TEXT NOT NULL "
      "DEFAULT ''",
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_bills_title_norm '
      'ON ${Tables.bills}(title_norm)',
    );

    final rows = await db.query(Tables.bills, columns: ['id', 'title']);
    final batch = db.batch();
    for (final row in rows) {
      batch.update(
        Tables.bills,
        {'title_norm': VnText.normalize(row['title']! as String)},
        where: 'id = ?',
        whereArgs: [row['id']],
      );
    }
    await batch.commit(noResult: true);
  }

  /// v4 — đồng bộ quyết toán sang từng hóa đơn.
  ///
  /// `settled_by_payment_id` nhớ lần chuyển tiền nào đã tự đánh dấu "đã trả",
  /// `settle_prev_paid` nhớ số đã trả trước đó, để xóa ghi nhận thì hoàn tác
  /// được mà không đụng tới những gì người dùng tự đánh dấu.
  static Future<void> _addSettlementSyncColumns(Database db) async {
    await db.execute(
      'ALTER TABLE ${Tables.billParticipants} '
      'ADD COLUMN settled_by_payment_id TEXT',
    );
    await db.execute(
      'ALTER TABLE ${Tables.billParticipants} '
      'ADD COLUMN settle_prev_paid INTEGER NOT NULL DEFAULT 0',
    );
  }

  /// v3 — thêm bảng món đặt sẵn.
  ///
  /// Bảng mới nên không có dữ liệu cũ phải điền lại. `IF NOT EXISTS` để bước
  /// này chạy lại được mà không hỏng, phòng khi nâng cấp bị ngắt giữa chừng.
  static Future<void> _addItemPresets(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS ${Tables.itemPresets} (
        id          TEXT    PRIMARY KEY,
        name        TEXT    NOT NULL,
        name_norm   TEXT    NOT NULL,
        unit_price  INTEGER NOT NULL DEFAULT 0,
        sort_order  INTEGER NOT NULL DEFAULT 0,
        created_at  INTEGER NOT NULL,
        updated_at  INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_item_presets_norm '
      'ON ${Tables.itemPresets}(name_norm)',
    );
  }

  /// v5 — khớp phần chênh lệch giữa "đã trả trên hóa đơn" và bảng `payments`.
  ///
  /// Ở các phiên bản trước (<= v4), đánh dấu "đã trả" trên hóa đơn không tạo
  /// bản ghi trong `payments`, nên những hóa đơn đã đánh dấu trả tay bị lệch
  /// so với số dư ở màn Quyết toán. Bước này tính đúng phần chênh lệch ròng
  /// (`tổng đã trả trên hóa đơn > tổng payments`) rồi bù đúng các giao dịch
  /// tối giản còn thiếu vào `payments` để hai màn khớp nhau mà không tính trùng
  /// các khoản đã quyết toán từ trước.
  static Future<void> reconcileBillPayments(DatabaseExecutor db) async {
    const live = "b.deleted_at IS NULL AND b.status != 'draft'";

    final rows = await db.rawQuery('''
      WITH bill_payer AS (
        SELECT bill_id, MIN(member_id) AS payer_id
        FROM ${Tables.billPayers}
        GROUP BY bill_id
      ),
      bp_paid AS (
        SELECT bp.member_id      AS from_mid,
               bp_payer.payer_id AS to_mid,
               bp.paid_amount    AS amount
        FROM ${Tables.billParticipants} bp
        JOIN ${Tables.bills} b ON b.id = bp.bill_id
        JOIN bill_payer bp_payer ON bp_payer.bill_id = bp.bill_id
        WHERE $live
          AND bp.member_id != bp_payer.payer_id
          AND bp.paid_amount > 0
      ),
      bp_sent AS (SELECT from_mid AS mid, SUM(amount) AS s FROM bp_paid GROUP BY 1),
      bp_recv AS (SELECT to_mid   AS mid, SUM(amount) AS s FROM bp_paid GROUP BY 1),
      pay_sent AS (
        SELECT p.from_member_id AS mid, SUM(p.amount) AS s
        FROM ${Tables.payments} p
        LEFT JOIN ${Tables.bills} b ON b.id = p.bill_id
        WHERE p.bill_id IS NULL OR ($live)
        GROUP BY 1
      ),
      pay_recv AS (
        SELECT p.to_member_id AS mid, SUM(p.amount) AS s
        FROM ${Tables.payments} p
        LEFT JOIN ${Tables.bills} b ON b.id = p.bill_id
        WHERE p.bill_id IS NULL OR ($live)
        GROUP BY 1
      )
      SELECT m.id           AS member_id,
             m.name         AS member_name,
             m.avatar_color AS avatar_color,
             COALESCE(bp_sent.s, 0)  AS bp_sent,
             COALESCE(bp_recv.s, 0)  AS bp_recv,
             COALESCE(pay_sent.s, 0) AS pay_sent,
             COALESCE(pay_recv.s, 0) AS pay_recv
      FROM ${Tables.members} m
      LEFT JOIN bp_sent  ON bp_sent.mid  = m.id
      LEFT JOIN bp_recv  ON bp_recv.mid  = m.id
      LEFT JOIN pay_sent ON pay_sent.mid = m.id
      LEFT JOIN pay_recv ON pay_recv.mid = m.id
      WHERE m.deleted_at IS NULL
    ''');

    var totalBpPaid = 0;
    var totalPay = 0;
    final deltas = <MemberBalance>[];

    for (final row in rows) {
      final bpSent = (row['bp_sent'] as int?) ?? 0;
      final bpRecv = (row['bp_recv'] as int?) ?? 0;
      final paySent = (row['pay_sent'] as int?) ?? 0;
      final payRecv = (row['pay_recv'] as int?) ?? 0;
      totalBpPaid += bpSent;
      totalPay += paySent;

      // delta = (paySent - payRecv) - (bpSent - bpRecv)
      // Âm nghĩa là người này đã trả trên hóa đơn nhiều hơn `payments` -> cần
      // bổ sung khoản chuyển đi; dương nghĩa là chủ nợ đã nhận trên hóa đơn
      // nhiều hơn `payments` -> cần bổ sung khoản nhận về.
      final delta = (paySent - payRecv) - (bpSent - bpRecv);
      if (delta != 0) {
        deltas.add(
          MemberBalance(
            memberId: row['member_id']! as String,
            memberName: row['member_name']! as String,
            avatarColor: row['avatar_color']! as int,
            advanced: delta > 0 ? delta : 0,
            owed: delta < 0 ? -delta : 0,
            sent: 0,
            received: 0,
          ),
        );
      }
    }

    // Chỉ bù khi hóa đơn thực sự có phần đã trả nhiều hơn bảng `payments`.
    if (totalBpPaid <= totalPay || deltas.isEmpty) return;
    if (DebtSimplifier.balanceSum(deltas) != 0) return;

    final transfers = DebtSimplifier.simplify(deltas);
    if (transfers.isEmpty) return;

    const uuid = Uuid();
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final transfer in transfers) {
      await db.insert(Tables.payments, {
        'id': uuid.v4(),
        'bill_id': null,
        'from_member_id': transfer.fromMemberId,
        'to_member_id': transfer.toMemberId,
        'amount': transfer.amount,
        'paid_at': now,
        'method': PaymentMethod.transfer.dbValue,
        'note': 'Đồng bộ từ hóa đơn đã trả',
        'created_at': now,
      });
    }
  }

  /// v6 — thêm cờ ghim món hay ăn lên đầu danh sách.
  static Future<void> _addItemPresetPinned(Database db) async {
    await db.execute(
      'ALTER TABLE ${Tables.itemPresets} '
      'ADD COLUMN is_pinned INTEGER NOT NULL DEFAULT 0',
    );
  }
}
