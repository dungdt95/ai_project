// Tiện ích VietQR (thuần Dart, không import Flutter).
// Gồm bảng tra ngân hàng, bỏ dấu, sanitize nội dung CK, CRC16 và payload VietQR.

import '../models/location.dart';

class BankInfo {
  final String shortName;
  final String fullName;
  final String bin;

  const BankInfo(this.shortName, this.fullName, this.bin);
}

/// Mã BIN theo danh mục Napas.
const List<BankInfo> kVietBanks = [
  BankInfo('VCB', 'Ngân hàng TMCP Ngoại thương Việt Nam (Vietcombank)', '970436'),
  BankInfo('BIDV', 'Ngân hàng TMCP Đầu tư và Phát triển Việt Nam', '970418'),
  BankInfo('VietinBank', 'Ngân hàng TMCP Công thương Việt Nam', '970415'),
  BankInfo('Techcombank', 'Ngân hàng TMCP Kỹ thương Việt Nam', '970407'),
  BankInfo('MB', 'Ngân hàng TMCP Quân đội (MB Bank)', '970422'),
  BankInfo('ACB', 'Ngân hàng TMCP Á Châu', '970416'),
  BankInfo('TPBank', 'Ngân hàng TMCP Tiên Phong', '970423'),
  BankInfo('VPBank', 'Ngân hàng TMCP Việt Nam Thịnh Vượng', '970432'),
  BankInfo('Agribank', 'Ngân hàng Nông nghiệp và Phát triển Nông thôn Việt Nam', '970405'),
  BankInfo('Sacombank', 'Ngân hàng TMCP Sài Gòn Thương Tín', '970403'),
  BankInfo('VIB', 'Ngân hàng TMCP Quốc tế Việt Nam', '970441'),
  BankInfo('HDBank', 'Ngân hàng TMCP Phát triển TP.HCM', '970437'),
  BankInfo('SHB', 'Ngân hàng TMCP Sài Gòn - Hà Nội', '970443'),
  BankInfo('MSB', 'Ngân hàng TMCP Hàng Hải Việt Nam', '970426'),
  BankInfo('OCB', 'Ngân hàng TMCP Phương Đông', '970448'),
];

const String _withDiacritics =
    'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ'
    'ÀÁẠẢÃÂẦẤẬẨẪĂẰẮẶẲẴÈÉẸẺẼÊỀẾỆỂỄÌÍỊỈĨÒÓỌỎÕÔỒỐỘỔỖƠỜỚỢỞỠÙÚỤỦŨƯỪỨỰỬỮỲÝỴỶỸĐ';
const String _withoutDiacritics =
    'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd'
    'AAAAAAAAAAAAAAAAAEEEEEEEEEEEIIIIIOOOOOOOOOOOOOOOOOUUUUUUUUUUUYYYYYD';

/// Bỏ dấu tiếng Việt (đ/Đ → d/D).
String removeVietnameseDiacritics(String s) {
  final sb = StringBuffer();
  for (final rune in s.runes) {
    final ch = String.fromCharCode(rune);
    final i = _withDiacritics.indexOf(ch);
    sb.write(i >= 0 ? _withoutDiacritics[i] : ch);
  }
  return sb.toString();
}

String _normalizeName(String s) =>
    removeVietnameseDiacritics(s).toLowerCase().trim();

/// Tìm ngân hàng theo tên viết tắt (không phân biệt hoa thường/dấu).
/// Trả về null nếu không khớp.
BankInfo? findBankByName(String? name) {
  if (name == null) return null;
  final key = _normalizeName(name);
  if (key.isEmpty) return null;
  for (final b in kVietBanks) {
    if (_normalizeName(b.shortName) == key) return b;
  }
  return null;
}

/// Làm sạch nội dung chuyển khoản: bỏ dấu, chỉ giữ [A-Za-z0-9 ], gộp khoảng
/// trắng, cắt tối đa 25 ký tự.
String sanitizeTransferContent(String s) {
  final ascii = removeVietnameseDiacritics(s)
      .replaceAll(RegExp(r'[^A-Za-z0-9 ]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (ascii.length <= 25) return ascii;
  return ascii.substring(0, 25).trim();
}

/// Thay `[PHONG]` bằng số phòng, `[THANG]` bằng `T{month} {year}`.
String buildTransferContent(
    String template, String roomNumber, int month, int year) {
  return template
      .replaceAll('[PHONG]', roomNumber)
      .replaceAll('[THANG]', 'T$month $year');
}

/// CRC16-CCITT-FALSE (poly 0x1021, init 0xFFFF) trên các byte của chuỗi.
/// Trả về 4 ký tự hex HOA.
String crc16Ccitt(String input) {
  var crc = 0xFFFF;
  for (final byte in input.codeUnits) {
    crc ^= (byte & 0xFF) << 8;
    for (var i = 0; i < 8; i++) {
      crc = (crc & 0x8000) != 0 ? ((crc << 1) ^ 0x1021) : (crc << 1);
      crc &= 0xFFFF;
    }
  }
  return crc.toRadixString(16).toUpperCase().padLeft(4, '0');
}

String _tlv(String id, String value) =>
    '$id${value.length.toString().padLeft(2, '0')}$value';

/// Chuỗi VietQR (EMVCo/Napas 247). `amount <= 0` → không có trường 54 và
/// dùng QR tĩnh (`01` = `11`). Nội dung được sanitize trước khi đưa vào.
String buildVietQrPayload({
  required String bankBin,
  required String accountNumber,
  required int amount,
  required String description,
}) {
  final hasAmount = amount > 0;
  final account = _tlv('00', bankBin) + _tlv('01', accountNumber);
  final merchant = _tlv('00', 'A000000727') +
      _tlv('01', account) +
      _tlv('02', 'QRIBFTTA');
  final desc = sanitizeTransferContent(description);
  final sb = StringBuffer()
    ..write(_tlv('00', '01'))
    ..write(_tlv('01', hasAmount ? '12' : '11'))
    ..write(_tlv('38', merchant))
    ..write(_tlv('53', '704'));
  if (hasAmount) sb.write(_tlv('54', amount.toString()));
  sb.write(_tlv('58', 'VN'));
  if (desc.isNotEmpty) sb.write(_tlv('62', _tlv('08', desc)));
  sb.write('6304');
  final body = sb.toString();
  return body + crc16Ccitt(body);
}

/// Thông tin thanh toán của MỘT địa điểm (không fallback sang địa điểm khác).
class PaymentInfo {
  final String bankName;
  final String? bankBin; // null nếu không xác định được → không tạo QR động
  final String accountNumber;
  final String holder;

  const PaymentInfo({
    required this.bankName,
    required this.bankBin,
    required this.accountNumber,
    required this.holder,
  });

  bool get canBuildQr => bankBin != null && bankBin!.isNotEmpty;
}

/// BIN của location: ưu tiên `bankBin`, nếu không thì tra theo `bankName`.
String? resolveBankBin(Location? loc) {
  if (loc == null) return null;
  final bin = loc.bankBin?.trim();
  if (bin != null && bin.isNotEmpty) return bin;
  return findBankByName(loc.bankName)?.bin;
}

/// Trả về null nếu location không có số tài khoản.
PaymentInfo? resolvePaymentInfo(Location? loc) {
  if (loc == null) return null;
  final acc = loc.bankAccount?.trim() ?? '';
  if (acc.isEmpty) return null;
  return PaymentInfo(
    bankName: loc.bankName?.trim() ?? '',
    bankBin: resolveBankBin(loc),
    accountNumber: acc,
    holder: loc.bankHolder?.trim() ?? '',
  );
}

/// Tài khoản được mã hóa trong ảnh QR tĩnh mặc định `assets/images/qr.png`
/// (đã giải mã: VietQR tĩnh ACB, BIN 970416, STK 658746).
const String kDefaultStaticQrBin = '970416';
const String kDefaultStaticQrAccount = '658746';

/// Chỉ true khi địa điểm đúng là tài khoản của ảnh QR mặc định.
/// Địa điểm chưa có STK hoặc STK khác → false (không được hiện QR mặc định).
bool isDefaultStaticQrAccount(Location? loc) {
  final acc = loc?.bankAccount?.trim() ?? '';
  if (acc != kDefaultStaticQrAccount) return false;
  final bin = resolveBankBin(loc);
  return bin == null || bin == kDefaultStaticQrBin;
}
