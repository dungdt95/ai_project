// Mẫu bản thảo Hợp đồng thuê nhà / Biên bản bàn giao (thuần Dart, không AI).
// Điền thông tin chủ nhà, phòng, khách, tiền thuê, cọc, thời hạn, tài sản.
// Chỉ là BẢN THẢO để tham khảo: người dùng tự kiểm tra, chỉnh sửa trước khi ký.

import '../models/location.dart';
import '../models/room.dart';
import '../models/room_asset.dart';
import '../models/tenant.dart';
import 'format_utils.dart';

const String _blank = '..................';

String _or(String? v, [String fallback = _blank]) {
  final s = v?.trim() ?? '';
  return s.isEmpty ? fallback : s;
}

String _money(int v) => v > 0 ? FormatUtils.moneyVnd(v) : _blank;

String _date(DateTime? d) => d == null ? _blank : FormatUtils.date(d);

/// Số tháng nguyên giữa [a] và [b] (làm tròn xuống), null nếu thiếu ngày.
int? contractMonths(DateTime? a, DateTime? b) {
  if (a == null || b == null || b.isBefore(a)) return null;
  var m = (b.year - a.year) * 12 + (b.month - a.month);
  if (b.day < a.day) m--;
  return m < 0 ? 0 : m;
}

String _signature(String owner, String tenant) =>
    'ĐẠI DIỆN BÊN A (Chủ nhà)\t\t\tĐẠI DIỆN BÊN B (Bên thuê)\n'
    '(Ký, ghi rõ họ tên)\t\t\t\t(Ký, ghi rõ họ tên)\n\n\n\n'
    '$owner\t\t\t\t\t$tenant';

String _assetLines(List<RoomAsset> assets) {
  if (assets.isEmpty) return '(Chưa ghi nhận tài sản nào của phòng)';
  return [
    for (var i = 0; i < assets.length; i++)
      '${i + 1}. ${assets[i].name} - SL: ${assets[i].quantity} - Tình trạng: '
          '${assets[i].conditionLabel}'
          '${(assets[i].notes ?? '').trim().isEmpty ? '' : ' (${assets[i].notes!.trim()})'}',
  ].join('\n');
}

/// Bản thảo HỢP ĐỒNG THUÊ NHÀ.
String buildLeaseContractDraft({
  required Location location,
  required Room room,
  required Tenant tenant,
  required List<RoomAsset> assets,
  DateTime? today,
}) {
  final now = today ?? DateTime.now();
  final months = contractMonths(tenant.contractStart, tenant.contractEnd);
  final owner = _or(location.ownerName);
  final lines = <String>[
    'CỘNG HÒA XÃ HỘI CHỦ NGHĨA VIỆT NAM',
    'Độc lập - Tự do - Hạnh phúc',
    '',
    'HỢP ĐỒNG THUÊ NHÀ',
    '',
    'Hôm nay, ngày ${now.day} tháng ${now.month} năm ${now.year}, tại '
        '${_or(location.address)}, hai bên gồm:',
    '',
    'BÊN CHO THUÊ (Bên A):',
    'Họ tên: $owner',
    'Số điện thoại: ${_or(location.ownerPhone)}',
    'Địa chỉ nhà cho thuê: ${_or(location.address)}',
    '',
    'BÊN THUÊ (Bên B):',
    'Họ tên: ${_or(tenant.fullName)}',
    'CCCD/CMND số: ${_or(tenant.idCard)}',
    'Số điện thoại: ${_or(tenant.phone)}',
    if ((tenant.permanentAddress ?? '').trim().isNotEmpty)
      'Hộ khẩu thường trú: ${tenant.permanentAddress!.trim()}',
    '',
    'Hai bên thỏa thuận ký hợp đồng với các điều khoản sau:',
    '',
    'Điều 1. Đối tượng thuê',
    'Bên A cho Bên B thuê phòng số ${_or(room.roomNumber)}'
        '${room.floor != null ? ', tầng ${room.floor}' : ''}'
        ' tại ${_or(location.name)} để ở.',
    '',
    'Điều 2. Thời hạn thuê',
    'Từ ngày ${_date(tenant.contractStart)} đến ngày ${_date(tenant.contractEnd)}'
        '${months != null ? ' (khoảng $months tháng)' : ''}.',
    '',
    'Điều 3. Giá thuê và thanh toán',
    '- Tiền thuê phòng: ${_money(room.baseRent)}/tháng.',
    if (room.internetFee > 0)
      '- Internet: ${FormatUtils.moneyVnd(room.internetFee)}/tháng.',
    if (room.elevatorFee > 0)
      '- Thang máy, vệ sinh: ${FormatUtils.moneyVnd(room.elevatorFee)}/tháng.',
    if (room.washingFee > 0)
      '- Máy giặt: ${FormatUtils.moneyVnd(room.washingFee)}/tháng.',
    '- Điện: ${_money(location.elecPrice)}/kWh; nước: '
        '${_money(location.waterPrice)}/m³ theo chỉ số công tơ.',
    '- Thanh toán hằng tháng, vào khoảng ngày $_blank.',
    '',
    'Điều 4. Tiền đặt cọc',
    'Bên B đặt cọc ${_money(tenant.deposit)}. Tiền cọc được hoàn trả khi kết '
        'thúc hợp đồng, sau khi trừ các khoản chưa thanh toán hoặc hư hỏng '
        'tài sản (nếu có).',
    '',
    'Điều 5. Tài sản bàn giao kèm theo phòng',
    _assetLines(assets),
    '',
    'Điều 6. Quyền và nghĩa vụ',
    '- Bên A: bàn giao phòng và tài sản đúng tình trạng; bảo đảm quyền sử '
        'dụng ổn định cho Bên B trong thời hạn hợp đồng.',
    '- Bên B: thanh toán đầy đủ, đúng hạn; giữ gìn tài sản, vệ sinh và an '
        'ninh chung; không sang nhượng, cho thuê lại khi chưa có đồng ý của '
        'Bên A; báo trước $_blank ngày khi muốn chấm dứt hợp đồng.',
    '',
    'Điều 7. Điều khoản chung',
    'Hai bên cam kết thực hiện đúng hợp đồng. Mọi thay đổi phải được hai bên '
        'đồng ý bằng văn bản. Hợp đồng lập thành 02 bản, mỗi bên giữ 01 bản.',
    '',
    _signature(owner, _or(tenant.fullName)),
    '',
    '(Bản thảo tham khảo - hãy kiểm tra và chỉnh sửa trước khi ký.)',
  ];
  return lines.join('\n');
}

/// Bản thảo BIÊN BẢN BÀN GIAO phòng.
String buildHandoverReportDraft({
  required Location location,
  required Room room,
  required Tenant tenant,
  required List<RoomAsset> assets,
  DateTime? today,
}) {
  final now = today ?? DateTime.now();
  final owner = _or(location.ownerName);
  final lines = <String>[
    'CỘNG HÒA XÃ HỘI CHỦ NGHĨA VIỆT NAM',
    'Độc lập - Tự do - Hạnh phúc',
    '',
    'BIÊN BẢN BÀN GIAO PHÒNG',
    '',
    'Hôm nay, ngày ${now.day} tháng ${now.month} năm ${now.year}, tại '
        '${_or(location.name)} (${_or(location.address)}).',
    '',
    'Bên giao (Bên A - Chủ nhà): $owner',
    'Bên nhận (Bên B - Khách thuê): ${_or(tenant.fullName)}',
    'Phòng bàn giao: ${_or(room.roomNumber)}'
        '${room.floor != null ? ', tầng ${room.floor}' : ''}',
    '',
    'Hai bên cùng kiểm tra và bàn giao tình trạng phòng như sau:',
    '',
    '1. Chỉ số công tơ lúc bàn giao',
    '- Điện: $_blank kWh',
    '- Nước: $_blank m³',
    '',
    '2. Danh sách tài sản và tình trạng',
    _assetLines(assets),
    '',
    '3. Tiền đặt cọc',
    'Bên B đã đặt cọc ${_money(tenant.deposit)}.',
    '',
    '4. Ghi chú khác',
    _blank,
    '',
    'Biên bản lập thành 02 bản, mỗi bên giữ 01 bản có giá trị như nhau.',
    '',
    _signature(owner, _or(tenant.fullName)),
    '',
    '(Bản thảo tham khảo - hãy kiểm tra và chỉnh sửa trước khi ký.)',
  ];
  return lines.join('\n');
}
