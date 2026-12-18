import 'dart:convert';

import '../../data/models/category.dart';
import '../parser/category_matcher.dart';
import '../parser/text_normalizer.dart';
import 'bank_registry.dart';

/// Kết quả phân tích một thông báo trừ tiền (chi tiêu) từ ngân hàng/ví.
class ParsedBankExpense {
  final double amount;
  final String bankCode;
  final String bankName;
  final String txDate; // yyyy-MM-dd
  final int? suggestedCategoryId;
  final String? suggestedCategoryName;
  final String suggestedNote;
  final String dedupeHash;

  const ParsedBankExpense({
    required this.amount,
    required this.bankCode,
    required this.bankName,
    required this.txDate,
    required this.suggestedCategoryId,
    required this.suggestedCategoryName,
    required this.suggestedNote,
    required this.dedupeHash,
  });
}

/// Từ khóa nhiễu (OTP, quảng cáo, đăng nhập) cần bỏ qua ngay.
const _noisePhrases = [
  'ma xac thuc',
  'ma bao mat',
  'ma giao dich otp',
  'verification',
  'verify code',
  'passcode',
  'smart otp',
  'uu dai',
  'khuyen mai',
  'voucher',
  'hoan tien len den',
  'mo the',
  'vay tieu dung',
  'tang ngay',
  'giam ngay',
  'san deal',
  'flash sale',
  'dang nhap',
  'thiet bi moi',
  'doi mat khau',
  'quay so',
  'trung thuong',
  'gui tiet kiem',
  'lai suat',
];

/// Dấu hiệu cộng tiền / hoàn tiền / nạp tiền -> không phải chi tiêu.
const _creditPhrases = [
  'ghi co',
  'nhan tien',
  'nhan duoc',
  'da nhan',
  'duoc cong',
  'cong tien',
  'so du tang',
  'tien vao',
  'hoan tien',
  'nap tien',
  'chuyen den',
];

const _debitCues = [
  'thanh toan',
  'chuyen tien',
  'ghi no',
  'rut tien',
  'chi tieu',
  'tra tien',
  'mua hang',
  'giao dich the',
];

/// Bảng từ khóa merchant phổ biến VN -> tên danh mục chi tiêu mặc định.
const _merchantKeywords = <String, List<String>>{
  'Ăn uống': [
    'grabfood',
    'shopeefood',
    'befood',
    'baemin',
    'gofood',
    'highlands',
    'highlands coffee',
    'phuc long',
    'the coffee house',
    'katinat',
    'starbucks',
    'trung nguyen',
    'circle k',
    'gs25',
    'familymart',
    'ministop',
    '7 eleven',
    'winmart',
    'vinmart',
    'bach hoa xanh',
    'coopmart',
    'lotte mart',
    'aeon',
    'kfc',
    'lotteria',
    'jollibee',
    'mcdonalds',
    'pizza',
    'gogi',
    'kichi',
    'manwah',
    'haidilao',
  ],
  'Đi lại': [
    'grab',
    'grabcar',
    'grabbike',
    'be',
    'be bike',
    'be car',
    'be group',
    'xanh sm',
    'xanhsm',
    'mai linh',
    'vinasun',
    'petrolimex',
    'pvoil',
    'xang',
    'xang dau',
    'vetc',
    'epass',
    'thu phi',
    'vietnam airlines',
    'vietjet',
    'bamboo airways',
    'vexere',
  ],
  'Mua sắm': [
    'shopee',
    'shopee pay',
    'shopeepay',
    'lazada',
    'tiki',
    'tiktok shop',
    'tiktokshop',
    'sendo',
    'uniqlo',
    'zara',
    'guardian',
    'hasaki',
    'cellphones',
    'fpt shop',
    'the gioi di dong',
    'dien may xanh',
    'decathlon',
  ],
  'Hóa đơn': [
    'evn',
    'dien luc',
    'cap nuoc',
    'sawaco',
    'nuoc',
    'vnpt',
    'fpt',
    'fpt telecom',
    'viettel',
    'mobifone',
    'vinaphone',
    'internet',
    'truyen hinh',
  ],
  'Giải trí': [
    'cgv',
    'lotte cinema',
    'galaxy cinema',
    'bhd star',
    'beta cinema',
    'netflix',
    'spotify',
    'youtube',
    'google play',
    'apple',
    'steam',
    'agoda',
    'booking',
    'traveloka',
  ],
  'Sức khỏe': [
    'long chau',
    'pharmacity',
    'an khang',
    'benh vien',
    'nha thuoc',
    'phong kham',
    'medlatec',
    'vinmec',
    'california fitness',
    'citigym',
  ],
  'Học tập': [
    'fahasa',
    'nha sach',
    'ielts',
    'british council',
    'coursera',
    'udemy',
  ],
};

final _unicodeMinusRe = RegExp(r'[\u2212\u2013\u2014]');
final _otpWordRe = RegExp(r'\botp\b');
final _memoFieldRe = RegExp(
  r'(?:^|[\s|.,;])(?:noi dung(?:\s+(?:gd|chuyen khoan|ck))?|nd|dien giai|ref)\s*[:\-]\s*([^\n|]+)',
);
final _balanceSegmentRe = RegExp(
  r'(?<!bien dong )(?<!thay doi )\b(?:sd|so du(?:\s+(?:hien tai|cuoi|kha dung))?|balance)\s*[:\-]?\s*[+\-]?\s*(?:vnd\s*)?[\d.,]+\s*(?:vnd|d)?',
);
final _plusAmountRe = RegExp(
  r'(?:^|[\s|:(,])(?:\+\s*(?:vnd\s*)?|vnd\s*\+\s*)\d[\d.,]*',
);

final _labeledMinusRe = RegExp(
  r'(?:gd|ps|so tien gd|so tien|bien dong(?:\s+so du)?|thay doi|thanh toan|ghi no)\s*[:\-]?\s*-\s*(?:vnd\s*)?([\d.,]+)\s*(?:vnd|d)?\b',
);
final _standaloneMinusCurrencyPrefixRe = RegExp(
  r'(?:^|[\s|:(])(?:-\s*vnd\s*|vnd\s*-\s*)(\d{1,3}(?:[.,]\d{3})+|\d+)(?=\s|$|[|.,;)])',
);
final _standaloneMinusWithCurrencyRe = RegExp(
  r'(?:^|[\s|:(])-\s*(\d{1,3}(?:[.,]\d{3})+|\d+)\s*(?:vnd|d)(?=\s|$|[|.,;)])',
);
final _standaloneMinusGroupedRe = RegExp(
  r'(?:^|[\s|:(])-\s*(\d{1,3}(?:[.,]\d{3})+)(?=\s|$|[|.,;)])',
);
final _debitVerbAmountRe = RegExp(
  r'(?:thanh toan|chuyen tien(?:\s+thanh cong)?|ghi no|rut tien|chi tieu|tra tien|mua hang)\b[^.\n|]{0,80}?\b(?:vnd\s*(\d[\d.,]*)|(\d[\d.,]*)\s*(?:vnd|d))\b',
);
final _debitSoTienRe = RegExp(
  r'\bso tien(?:\s+(?:gd|thanh toan|giao dich))?\s*[:\-]?\s*(?:vnd\s*(\d[\d.,]*)|(\d[\d.,]*)\s*(?:vnd|d))\b',
);

final _date4Re = RegExp(r'\b(\d{1,2})[/\-](\d{1,2})[/\-](\d{4})\b');
final _date2Re = RegExp(r'\b(\d{1,2})[/\-](\d{1,2})[/\-](\d{2})\b');

/// Phân tích thông báo ngân hàng/ví thuần Dart. Chỉ trả kết quả khi là giao dịch **trừ tiền**.
ParsedBankExpense? parseBankExpenseNotification({
  required String packageName,
  required String? title,
  required String body,
  required DateTime receivedAt,
  required List<Category> categories,
}) {
  final bank = BankRegistry.findByPackage(packageName);
  if (bank == null) return null;

  final rawTitle = (title ?? '').trim();
  final rawBody = body.trim();
  if (rawTitle.isEmpty && rawBody.isEmpty) return null;

  final combined = rawTitle.isEmpty
      ? rawBody
      : rawBody.isEmpty
          ? rawTitle
          : '$rawTitle\n$rawBody';
  final folded = _foldNotificationText(combined);

  if (_isNoiseNotification(folded)) return null;

  // Tách phần nội dung (ND:) ra trước để từ khóa trong nội dung chuyển khoản của người dùng
  // không làm nhầm hướng giao dịch hay số tiền giao dịch.
  final memoMatch = _memoFieldRe.firstMatch(folded);
  final headerOnly = memoMatch == null
      ? folded
      : blankSpans(folded, [(memoMatch.start, memoMatch.end)]);

  // Loại bỏ đoạn "SD: ..." / "Số dư: ..." trước khi dò dấu +/- hoặc số tiền giao dịch.
  final cleanHeader = headerOnly.replaceAll(_balanceSegmentRe, ' ');

  if (_isCreditOrIncoming(cleanHeader)) return null;

  final amount = _extractExpenseAmount(cleanHeader);
  if (amount == null || amount <= 0) return null;

  final txDate = _extractTxDate(cleanHeader, folded, receivedAt);
  final suggestedNote = _extractSuggestedNote(
    combined: combined,
    folded: folded,
    bankName: bank.name,
  );

  final matchedCat = _suggestExpenseCategory(
    note: suggestedNote,
    fallbackContext: cleanHeader,
    categories: categories,
    bankName: bank.name,
  );

  final dedupeHash = _computeDedupeHash(
    packageName: bank.packageName,
    amount: amount,
    note: suggestedNote,
    receivedAt: receivedAt,
  );

  return ParsedBankExpense(
    amount: amount,
    bankCode: bank.code,
    bankName: bank.name,
    txDate: txDate,
    suggestedCategoryId: matchedCat?.id,
    suggestedCategoryName: matchedCat?.name,
    suggestedNote: suggestedNote,
    dedupeHash: dedupeHash,
  );
}

String _foldNotificationText(String input) =>
    foldVietnamese(input).replaceAll(_unicodeMinusRe, '-');

String _padded(String folded) =>
    ' ${folded.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim()} ';

bool _containsPhrase(String padded, String phrase) => padded.contains(' $phrase ');

bool _isNoiseNotification(String folded) {
  if (_otpWordRe.hasMatch(folded)) return true;
  final padded = _padded(folded);
  return _noisePhrases.any((p) => _containsPhrase(padded, p));
}

bool _isCreditOrIncoming(String cleanHeader) {
  if (_plusAmountRe.hasMatch(cleanHeader)) return true;
  final padded = _padded(cleanHeader);
  return _creditPhrases.any((p) => _containsPhrase(padded, p));
}

double? _extractExpenseAmount(String cleanHeader) {
  for (final re in [
    _labeledMinusRe,
    _standaloneMinusCurrencyPrefixRe,
    _standaloneMinusWithCurrencyRe,
    _standaloneMinusGroupedRe,
    _debitVerbAmountRe,
  ]) {
    final m = re.firstMatch(cleanHeader);
    if (m != null) {
      final parsed = _extractMatchedAmount(m);
      if (parsed != null) return parsed;
    }
  }

  final padded = _padded(cleanHeader);
  final hasDebitCue = _debitCues.any((cue) => _containsPhrase(padded, cue));
  if (hasDebitCue) {
    final m = _debitSoTienRe.firstMatch(cleanHeader);
    if (m != null) {
      final parsed = _extractMatchedAmount(m);
      if (parsed != null) return parsed;
    }
  }
  return null;
}

double? _extractMatchedAmount(RegExpMatch match) {
  for (var i = 1; i <= match.groupCount; i++) {
    final raw = match.group(i);
    if (raw != null && raw.isNotEmpty) {
      final parsed = _parseVndAmount(raw);
      if (parsed != null && parsed > 0) return parsed;
    }
  }
  return null;
}

double? _parseVndAmount(String raw) {
  final s = raw.trim();
  if (s.isEmpty) return null;

  if (RegExp(r'^\d{1,3}(,\d{3})+(\.\d{1,2})?$').hasMatch(s)) {
    return double.tryParse(s.replaceAll(',', ''));
  }
  if (RegExp(r'^\d{1,3}(\.\d{3})+(,\d{1,2})?$').hasMatch(s)) {
    return double.tryParse(s.replaceAll('.', '').replaceAll(',', '.'));
  }
  if (RegExp(r'^\d+([.,]\d{1,2})?$').hasMatch(s)) {
    return double.tryParse(s.replaceAll(',', '.'));
  }
  return double.tryParse(s.replaceAll(RegExp(r'[.,]'), ''));
}

String _extractTxDate(String cleanHeader, String folded, DateTime receivedAt) {
  final fromHeader = _matchDateInText(cleanHeader);
  if (fromHeader != null) return _formatIsoDate(fromHeader);

  final fromAll = _matchDateInText(folded);
  if (fromAll != null) return _formatIsoDate(fromAll);

  return _formatIsoDate(receivedAt);
}

DateTime? _matchDateInText(String text) {
  final m4 = _date4Re.firstMatch(text);
  if (m4 != null) {
    final d = int.tryParse(m4.group(1) ?? '');
    final mo = int.tryParse(m4.group(2) ?? '');
    final y = int.tryParse(m4.group(3) ?? '');
    final valid = _validDate(y, mo, d);
    if (valid != null) return valid;
  }
  final m2 = _date2Re.firstMatch(text);
  if (m2 != null) {
    final d = int.tryParse(m2.group(1) ?? '');
    final mo = int.tryParse(m2.group(2) ?? '');
    final yy = int.tryParse(m2.group(3) ?? '');
    final y = yy == null ? null : 2000 + yy;
    final valid = _validDate(y, mo, d);
    if (valid != null) return valid;
  }
  return null;
}

DateTime? _validDate(int? y, int? m, int? d) {
  if (y == null || m == null || d == null) return null;
  if (y < 2000 || y > 2100 || m < 1 || m > 12 || d < 1 || d > 31) return null;
  final dt = DateTime(y, m, d);
  if (dt.year != y || dt.month != m || dt.day != d) return null;
  return dt;
}

String _formatIsoDate(DateTime d) {
  final y = d.year.toString().padLeft(4, '0');
  final m = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  return '$y-$m-$day';
}

String _extractSuggestedNote({
  required String combined,
  required String folded,
  required String bankName,
}) {
  final alignable = folded.length == combined.length;
  final source = alignable ? combined : folded;

  String? rawCapture;
  final memo = _memoFieldRe.firstMatch(folded);
  if (memo != null) {
    rawCapture = _sliceGroup(source, memo, 1);
  } else {
    final atMatch = RegExp(
      r'(?:thanh toan|rut tien|chi tieu|giao dich(?: the)?)\b[^\n|]*?\btai\s+([^\n|.;]+)',
    ).firstMatch(folded);
    if (atMatch != null) {
      rawCapture = _sliceGroup(source, atMatch, 1);
    } else {
      final forMatch = RegExp(
        r'(?:thanh toan|chuyen tien(?:\s+thanh cong)?)\b[^\n|]*?\b(?:cho|den)\s+([^\n|.;]+)',
      ).firstMatch(folded);
      if (forMatch != null) {
        rawCapture = _sliceGroup(source, forMatch, 1);
      }
    }
  }

  if (rawCapture != null) {
    final cleaned = _cleanExtractedNote(rawCapture);
    if (cleaned.isNotEmpty) return cleaned;
  }
  return 'Chi tiêu qua $bankName';
}

String? _sliceGroup(String source, RegExpMatch match, int group) {
  final raw = match.group(group);
  if (raw == null) return null;
  // Nhóm bắt luôn nằm ở cuối regex nên [match.end - raw.length, match.end] là vị trí chính xác.
  final start = match.end - raw.length;
  final end = match.end;
  if (start >= 0 && end <= source.length) {
    return source.substring(start, end);
  }
  return raw;
}

String _cleanExtractedNote(String input) {
  var s = input;
  // Cắt bỏ phần số dư/mã giao dịch nếu nằm phía sau trong cùng dòng.
  final stopRe = RegExp(
    r'\b(?:sd|so du(?:\s+(?:hien tai|cuoi|kha dung))?|balance|ma gd|trace|ref)\s*[:\-]',
    caseSensitive: false,
  );
  final foldedS = foldVietnamese(s);
  final stopMatch = stopRe.firstMatch(foldedS);
  if (stopMatch != null && stopMatch.start > 0) {
    if (foldedS.length == s.length) {
      s = s.substring(0, stopMatch.start);
    } else {
      s = foldedS.substring(0, stopMatch.start);
    }
  }

  // Cắt bỏ phần thời gian ở đuôi như " lúc 12:05 16/12/2026".
  final timeTailRe = RegExp(r'\s+\b(?:luc|vao|ngay)\s+\d{1,2}[:/\-]\d{1,2}.*$');
  final foldedAfterStop = foldVietnamese(s);
  final tailMatch = timeTailRe.firstMatch(foldedAfterStop);
  if (tailMatch != null && tailMatch.start > 0) {
    if (foldedAfterStop.length == s.length) {
      s = s.substring(0, tailMatch.start);
    } else {
      s = foldedAfterStop.substring(0, tailMatch.start);
    }
  }

  // Loại bỏ mã FT/trace hoặc chuỗi số quá dài (>= 10 chữ số).
  s = s
      .replaceAll(RegExp(r'\bFT\d{6,}\b', caseSensitive: false), ' ')
      .replaceAll(RegExp(r'\b\d{10,}\b'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'^[\s,.;:\-|–]+|[\s,.;:\-|–]+$'), '')
      .trim();

  if (s.length > 120) {
    s = s.substring(0, 120).trim();
  }
  return s;
}

Category? _suggestExpenseCategory({
  required String note,
  required String fallbackContext,
  required List<Category> categories,
  required String bankName,
}) {
  final expenseCats = categories.where((c) => c.type == 'expense').toList();
  if (expenseCats.isEmpty) return null;

  final isFallbackNote = note == 'Chi tiêu qua $bankName';
  if (!isFallbackNote) {
    final fromNote = _matchExpenseWithMerchants(
      folded: foldVietnamese(note),
      original: note,
      categories: expenseCats,
    );
    if (fromNote != null) return fromNote;
  }

  // Nếu ghi chú quá ngắn/chung chung, thử khớp từ ngữ cảnh thông báo (đã loại số dư).
  final sanitizedContext = fallbackContext
      .replaceAll(foldVietnamese(bankName), ' ')
      .replaceAll(RegExp(r'\s+'), ' ');
  final fromContext = _matchExpenseWithMerchants(
    folded: sanitizedContext,
    original: null,
    categories: expenseCats,
  );
  if (fromContext != null) return fromContext;

  for (final c in expenseCats) {
    if (foldVietnamese(c.name) == 'khac') return c;
  }
  return expenseCats.first;
}

Category? _matchExpenseWithMerchants({
  required String folded,
  required String? original,
  required List<Category> categories,
}) {
  final padded = _padded(folded);
  Category? bestCategory;
  var bestScore = 0.0;

  final ruleMatch = matchCategory(
    folded,
    categories,
    type: 'expense',
    original: original,
  );
  if (ruleMatch != null) {
    bestCategory = ruleMatch.category;
    bestScore = ruleMatch.keyword.length.toDouble();
  }

  for (final entry in _merchantKeywords.entries) {
    final targets = categories
        .where((c) => foldVietnamese(c.name) == foldVietnamese(entry.key));
    if (targets.isEmpty) continue;
    final target = targets.first;

    for (final kw in entry.value) {
      if (_containsPhrase(padded, kw)) {
        final score = kw.length.toDouble();
        if (score > bestScore) {
          bestCategory = target;
          bestScore = score;
        }
      }
    }
  }
  return bestCategory;
}

String _computeDedupeHash({
  required String packageName,
  required double amount,
  required String note,
  required DateTime receivedAt,
}) {
  final foldedNote = foldVietnamese(note)
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();
  final shortNote =
      foldedNote.length > 40 ? foldedNote.substring(0, 40).trim() : foldedNote;
  final amountInt = amount.round();
  final twoMinBucket = receivedAt.toUtc().millisecondsSinceEpoch ~/ 120000;
  final payload = '$packageName|$amountInt|$shortNote|$twoMinBucket';

  // FNV-1a 64-bit thuần Dart (BigInt tránh tràn số 53-bit trên nền tảng JS nếu có).
  var hash = BigInt.parse('cbf29ce484222325', radix: 16);
  final prime = BigInt.parse('100000001b3', radix: 16);
  final mask64 = BigInt.parse('ffffffffffffffff', radix: 16);

  for (final byte in utf8.encode(payload)) {
    hash = ((hash ^ BigInt.from(byte)) * prime) & mask64;
  }
  return hash.toRadixString(16).padLeft(16, '0');
}
