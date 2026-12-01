import 'dart:typed_data';

import '../../utils/vietqr_utils.dart' show removeVietnameseDiacritics;
import 'gemini_client.dart';

// Thuần Dart (không import flutter) để unit test được.
// AI CHỈ trích xuất giao dịch từ ảnh; việc khớp với hóa đơn làm bằng code.

const String bankStatementPrompt =
    '''Bạn đọc ảnh chụp màn hình app ngân hàng Việt Nam (lịch sử giao dịch, biến động số dư, hoặc thông báo tiền về).
Trích xuất MỌI giao dịch nhìn thấy, mỗi giao dịch một phần tử:
- amount: số tiền (VNĐ), số nguyên dương, bỏ dấu phân cách và ký hiệu tiền tệ (vd "+2.500.000 VND" -> 2500000).
- content: nội dung/lời nhắn chuyển khoản, giữ nguyên như hiển thị (không bịa, không dịch). Không có thì chuỗi rỗng.
- time: thời gian giao dịch như hiển thị (vd "05/12/2026 09:41"), không thấy thì null.
- direction: "in" nếu tiền VÀO tài khoản (dấu +, "nhận", "tiền về", "cộng"); "out" nếu tiền RA (dấu -, "chuyển đi", "trừ"). Không chắc thì "out".
Không bỏ sót, không lặp lại cùng một giao dịch trong một ảnh. Ảnh không có giao dịch thì trả mảng rỗng.
Trả về JSON đúng schema.''';

const Map<String, dynamic> bankResponseSchema = {
  'type': 'OBJECT',
  'properties': {
    'transactions': {
      'type': 'ARRAY',
      'items': {
        'type': 'OBJECT',
        'properties': {
          'amount': {'type': 'INTEGER'},
          'content': {'type': 'STRING'},
          'time': {'type': 'STRING', 'nullable': true},
          'direction': {
            'type': 'STRING',
            'enum': ['in', 'out']
          },
        },
        'required': ['amount', 'content', 'direction'],
      },
    },
  },
  'required': ['transactions'],
};

/// Một giao dịch đọc từ ảnh.
class BankTxn {
  final int amount;
  final String content;
  final String? time;
  final bool isCredit; // true = tiền vào

  const BankTxn({
    required this.amount,
    required this.content,
    this.time,
    this.isCredit = true,
  });

  @override
  String toString() => 'BankTxn($amount, "$content", $time, in=$isCredit)';
}

/// Chuyển JSON của AI thành danh sách giao dịch TIỀN VÀO (số tiền > 0).
/// Bỏ qua phần tử sai kiểu thay vì ném lỗi.
List<BankTxn> parseBankResponse(Map<String, dynamic> json) {
  final raw = json['transactions'];
  if (raw is! List) return [];
  final out = <BankTxn>[];
  for (final e in raw) {
    if (e is! Map) continue;
    final amount = e['amount'];
    if (amount is! num) continue;
    final isCredit = (e['direction'] as String?)?.toLowerCase() == 'in';
    final a = amount.toInt();
    if (!isCredit || a <= 0) continue;
    final t = (e['time'] as String?)?.trim();
    out.add(BankTxn(
      amount: a,
      content: ((e['content'] as String?) ?? '').trim(),
      time: (t == null || t.isEmpty) ? null : t,
    ));
  }
  return out;
}

/// Gộp giao dịch từ nhiều ảnh, bỏ trùng khi các ảnh chụp chồng nhau:
/// cùng số tiền + cùng nội dung (đã chuẩn hóa) + cùng thời gian (khác null).
/// Giao dịch không có thời gian được giữ nguyên (không thể chắc là trùng).
List<BankTxn> dedupeTransactions(Iterable<BankTxn> txns) {
  final seen = <String>{};
  final out = <BankTxn>[];
  for (final t in txns) {
    if (t.time != null) {
      final key = '${t.amount}|${normalizeBankText(t.content)}|${t.time}';
      if (!seen.add(key)) continue;
    }
    out.add(t);
  }
  return out;
}

class BankReconcileService {
  final GeminiClient client;
  final String apiKey;
  final List<String> models;

  BankReconcileService(
      {required this.client, required this.apiKey, required this.models});

  /// Trích xuất giao dịch TIỀN VÀO từ một ảnh ĐÃ nén. Ảnh không được lưu.
  /// Ném [GeminiException].
  Future<List<BankTxn>> extractTransactions(Uint8List bytes) async {
    final res = await client.generateJsonFromImage(
      apiKey: apiKey,
      models: models,
      imageBytes: bytes,
      prompt: bankStatementPrompt,
      responseSchema: bankResponseSchema,
    );
    return parseBankResponse(res.json);
  }
}

// ---------------------------------------------------------------------------
// Khớp giao dịch với hóa đơn (thuần Dart)
// ---------------------------------------------------------------------------

/// Hóa đơn còn phải thu, đưa vào để khớp.
class ReconcileCandidate {
  final int invoiceId;
  final String roomNumber;
  final int remaining;

  /// Nội dung CK mẫu đã sanitize (vd "Phong 101 T12 2026").
  final String transferContent;

  /// Kỳ của hóa đơn, dùng để ưu tiên khi một phòng nợ nhiều tháng.
  final int month;
  final int year;

  const ReconcileCandidate({
    required this.invoiceId,
    required this.roomNumber,
    required this.remaining,
    this.transferContent = '',
    this.month = 0,
    this.year = 0,
  });

  int get period => year * 12 + month;
}

enum MatchLevel {
  /// Có mã phòng và đúng số tiền còn thiếu.
  strong,

  /// Có mã phòng, số tiền nhỏ hơn còn thiếu: gợi ý ghi thu 1 phần.
  partial,

  /// Có mã phòng, số tiền lớn hơn còn thiếu: cảnh báo dư.
  review,

  /// Không có mã phòng nhưng đúng số tiền của duy nhất một hóa đơn.
  amountOnly,

  /// Không có gợi ý.
  none,
}

class MatchSuggestion {
  final BankTxn txn;
  final ReconcileCandidate? candidate;
  final MatchLevel level;
  final String reason;

  const MatchSuggestion({
    required this.txn,
    required this.candidate,
    required this.level,
    required this.reason,
  });

  /// Tick sẵn: chỉ strong và partial.
  bool get defaultChecked =>
      level == MatchLevel.strong || level == MatchLevel.partial;

  /// Số tiền sẽ ghi thu: không bao giờ vượt phần còn thiếu của hóa đơn.
  int get payAmount {
    final c = candidate;
    if (c == null) return 0;
    return txn.amount < c.remaining ? txn.amount : c.remaining;
  }

  /// Phần dư so với còn thiếu (chỉ có khi `review`).
  int get excess {
    final c = candidate;
    if (c == null || txn.amount <= c.remaining) return 0;
    return txn.amount - c.remaining;
  }
}

/// Bỏ dấu, viết thường, mọi ký tự ngoài [a-z0-9] thành khoảng trắng, gộp khoảng trắng.
String normalizeBankText(String s) => removeVietnameseDiacritics(s)
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
    .trim();

/// Nội dung có chứa mã phòng [room] như một token riêng không?
/// Chấp nhận `101`, `p101`, `phong101`, `phong 101` ("101" là một token
/// riêng nên "1010" hoặc "2101" KHÔNG khớp).
bool contentHasRoom(String content, String room) {
  final r = normalizeBankText(room).replaceAll(' ', '');
  if (r.isEmpty) return false;
  for (final t in normalizeBankText(content).split(' ')) {
    if (t == r || t == 'p$r' || t == 'phong$r') return true;
  }
  return false;
}

/// Khớp giao dịch với hóa đơn. Mỗi giao dịch tối đa 1 hóa đơn và ngược lại.
/// Kết quả cùng thứ tự với [txns]; giao dịch không khớp có `level == none`.
///
/// Thứ tự ưu tiên (mỗi lượt chỉ dùng hóa đơn chưa bị lấy):
/// 1. có mã phòng + đúng số tiền -> strong
/// 2. có mã phòng + khác số tiền -> partial (thiếu) / review (dư)
/// 3. không mã phòng + đúng số tiền của DUY NHẤT một hóa đơn -> amountOnly
List<MatchSuggestion> matchTransactions(
  List<BankTxn> txns,
  List<ReconcileCandidate> candidates,
) {
  final taken = <int>{}; // invoiceId đã gán
  final results = List<MatchSuggestion?>.filled(txns.length, null);

  // Các hóa đơn của phòng được nhắc trong nội dung giao dịch.
  List<ReconcileCandidate> roomHits(BankTxn t) => candidates
      .where((c) => contentHasRoom(t.content, c.roomNumber))
      .toList();

  int roomCount(List<ReconcileCandidate> list) =>
      list.map((c) => normalizeBankText(c.roomNumber)).toSet().length;

  // Chọn 1 hóa đơn trong [pool]: ưu tiên nội dung chứa nguyên mẫu CK của
  // hóa đơn (đúng tháng), sau đó kỳ cũ nhất.
  ReconcileCandidate pick(BankTxn t, List<ReconcileCandidate> pool) {
    final content = normalizeBankText(t.content);
    final sorted = [...pool]..sort((a, b) => a.period.compareTo(b.period));
    for (final c in sorted) {
      final tpl = normalizeBankText(c.transferContent);
      if (tpl.isNotEmpty && content.contains(tpl)) return c;
    }
    return sorted.first;
  }

  // Lượt 1: mã phòng + đúng số tiền.
  for (var i = 0; i < txns.length; i++) {
    final t = txns[i];
    final hits = roomHits(t);
    if (roomCount(hits) != 1) continue; // không có mã phòng / mơ hồ nhiều phòng
    final exact = hits
        .where((c) => !taken.contains(c.invoiceId) && c.remaining == t.amount)
        .toList();
    if (exact.isEmpty) continue;
    final c = pick(t, exact);
    taken.add(c.invoiceId);
    results[i] = MatchSuggestion(
      txn: t,
      candidate: c,
      level: MatchLevel.strong,
      reason: 'Nội dung có phòng ${c.roomNumber} và đúng số tiền còn thiếu.',
    );
  }

  // Lượt 2: có mã phòng, khác số tiền.
  for (var i = 0; i < txns.length; i++) {
    if (results[i] != null) continue;
    final t = txns[i];
    final hits = roomHits(t);
    if (roomCount(hits) != 1) continue;
    final free = hits.where((c) => !taken.contains(c.invoiceId)).toList();
    if (free.isEmpty) continue;
    final c = pick(t, free);
    taken.add(c.invoiceId);
    if (t.amount < c.remaining) {
      results[i] = MatchSuggestion(
        txn: t,
        candidate: c,
        level: MatchLevel.partial,
        reason: 'Nội dung có phòng ${c.roomNumber} nhưng số tiền nhỏ hơn còn '
            'thiếu: gợi ý ghi thu 1 phần.',
      );
    } else {
      // amount > remaining (bằng nhau đã xử lý ở lượt 1)
      results[i] = MatchSuggestion(
        txn: t,
        candidate: c,
        level: MatchLevel.review,
        reason: 'Nội dung có phòng ${c.roomNumber} nhưng số tiền LỚN hơn còn '
            'thiếu: hãy kiểm tra phần dư.',
      );
    }
  }

  // Lượt 3: không có mã phòng, chỉ khớp số tiền, duy nhất một hóa đơn.
  for (var i = 0; i < txns.length; i++) {
    if (results[i] != null) continue;
    final t = txns[i];
    if (roomHits(t).isNotEmpty) continue; // có nhắc phòng nhưng không dùng được
    final same = candidates.where((c) => c.remaining == t.amount).toList();
    if (same.length != 1) continue;
    final c = same.first;
    if (taken.contains(c.invoiceId)) continue;
    taken.add(c.invoiceId);
    results[i] = MatchSuggestion(
      txn: t,
      candidate: c,
      level: MatchLevel.amountOnly,
      reason: 'Không có mã phòng, chỉ trùng số tiền với phòng '
          '${c.roomNumber}. Hãy kiểm tra trước khi xác nhận.',
    );
  }

  return [
    for (var i = 0; i < txns.length; i++)
      results[i] ??
          MatchSuggestion(
            txn: txns[i],
            candidate: null,
            level: MatchLevel.none,
            reason: 'Không tìm thấy hóa đơn phù hợp.',
          ),
  ];
}
