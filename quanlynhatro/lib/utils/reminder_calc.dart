// Tính lịch nhắc (thuần Dart, không import Flutter/plugin). Có unit test.

/// Một thông báo cần đặt lịch.
class PlannedReminder {
  final int id;
  final DateTime when; // giờ địa phương của máy
  final String title;
  final String body;

  const PlannedReminder({
    required this.id,
    required this.when,
    required this.title,
    required this.body,
  });

  @override
  String toString() => 'PlannedReminder($id, $when, $title)';
}

/// Dải ID thông báo: tránh trùng giữa các loại nhắc.
const int kReminderIdMeterBase = 1; // 1..3: chốt số điện nước 3 kỳ tới
const int kReminderIdBackupBase = 10; // 10..11: nhắc sao lưu
const int kReminderIdContractBase = 100000; // + tenantId*4 + chỉ số mốc

/// Số kỳ chốt số được đặt trước (nhỡ vài tháng không mở app vẫn có nhắc).
const int kMeterReminderCount = 3;

/// Các mốc nhắc HĐ sắp hết hạn (số ngày trước ngày hết hạn).
const List<int> kContractReminderDays = [15, 7];

/// Quá bao nhiêu ngày chưa sao lưu thì nhắc.
const int kBackupReminderDays = 30;

/// Giờ mặc định nhắc HĐ và sao lưu.
const int kDefaultReminderHour = 9;

int _lastDayOfMonth(int year, int month) => DateTime(year, month + 1, 0).day;

/// Thời điểm nhắc chốt số của tháng [year]/[month]: ngày [day] (1–31, tháng
/// ngắn hơn thì lùi về ngày cuối tháng) lúc [hour]:[minute].
DateTime meterReminderInMonth(
    int year, int month, int day, int hour, int minute) {
  final d = day.clamp(1, 31);
  final last = _lastDayOfMonth(year, month);
  return DateTime(year, month, d > last ? last : d, hour, minute);
}

/// Các lần nhắc chốt số kế tiếp (sau [now]), tối đa [count] lần.
/// Nếu ngày nhắc của tháng này đã qua thì bắt đầu từ tháng sau.
List<DateTime> nextMeterReminders(
  DateTime now, {
  required int day,
  required int hour,
  required int minute,
  int count = kMeterReminderCount,
}) {
  final out = <DateTime>[];
  var y = now.year;
  var m = now.month;
  // Duyệt tối đa count+1 tháng là đủ (tháng đầu có thể đã qua).
  for (var i = 0; i < count + 1 && out.length < count; i++) {
    final t = meterReminderInMonth(y, m, day, hour, minute);
    if (t.isAfter(now)) out.add(t);
    m++;
    if (m > 12) {
      m = 1;
      y++;
    }
  }
  return out;
}

/// Thông tin HĐ của một khách hiện tại, đủ để lập nhắc.
class ContractInfo {
  final int tenantId;
  final String roomNumber;
  final String tenantName;
  final DateTime contractEnd;

  const ContractInfo({
    required this.tenantId,
    required this.roomNumber,
    required this.tenantName,
    required this.contractEnd,
  });
}

String _fmtDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

/// Nhắc HĐ sắp hết hạn trước [kContractReminderDays] ngày, lúc [hour]:00.
/// Chỉ giữ mốc còn ở tương lai so với [now].
List<PlannedReminder> contractReminders(
  Iterable<ContractInfo> contracts,
  DateTime now, {
  int hour = kDefaultReminderHour,
  List<int> daysBefore = kContractReminderDays,
}) {
  final out = <PlannedReminder>[];
  for (final c in contracts) {
    final end = DateTime(
        c.contractEnd.year, c.contractEnd.month, c.contractEnd.day);
    for (var i = 0; i < daysBefore.length; i++) {
      final days = daysBefore[i];
      final when = DateTime(end.year, end.month, end.day - days, hour);
      if (!when.isAfter(now)) continue;
      final who = c.tenantName.trim().isEmpty ? '' : ' - ${c.tenantName.trim()}';
      out.add(PlannedReminder(
        id: kReminderIdContractBase + c.tenantId * 4 + i,
        when: when,
        title: 'Hợp đồng sắp hết hạn',
        body: 'Phòng ${c.roomNumber}$who: hợp đồng hết hạn ngày '
            '${_fmtDate(end)} (còn $days ngày).',
      ));
    }
  }
  out.sort((a, b) => a.when.compareTo(b.when));
  return out;
}

/// Đã quá [kBackupReminderDays] ngày kể từ [lastBackup] chưa? null = chưa
/// từng sao lưu (xem [lastBackup] thay bằng mốc bắt đầu theo dõi ở tầng gọi).
bool isBackupOverdue(DateTime? lastBackup, DateTime now,
    {int days = kBackupReminderDays}) {
  if (lastBackup == null) return false;
  return now.difference(lastBackup).inDays >= days;
}

/// Lịch nhắc sao lưu: lần đầu vào ngày hạn ([lastBackup] + 30 ngày, lúc
/// [hour]:00); nếu đã quá hạn thì vào [hour]:00 kế tiếp (sau [now] ít nhất 1
/// giờ). Thêm một lần nhắc lại sau 7 ngày. [lastBackup] null -> không nhắc.
List<PlannedReminder> backupReminders(DateTime? lastBackup, DateTime now,
    {int hour = kDefaultReminderHour, int days = kBackupReminderDays}) {
  if (lastBackup == null) return const [];
  var first = DateTime(
      lastBackup.year, lastBackup.month, lastBackup.day + days, hour);
  if (!first.isAfter(now.add(const Duration(hours: 1)))) {
    var t = DateTime(now.year, now.month, now.day, hour);
    while (!t.isAfter(now.add(const Duration(hours: 1)))) {
      t = DateTime(t.year, t.month, t.day + 1, hour);
    }
    first = t;
  }
  final second = DateTime(first.year, first.month, first.day + 7, hour);
  const body = 'Đã hơn 30 ngày bạn chưa sao lưu dữ liệu. Vào Cài đặt > '
      'Sao lưu để xuất file backup.';
  return [
    PlannedReminder(
        id: kReminderIdBackupBase,
        when: first,
        title: 'Nhắc sao lưu dữ liệu',
        body: body),
    PlannedReminder(
        id: kReminderIdBackupBase + 1,
        when: second,
        title: 'Nhắc sao lưu dữ liệu',
        body: body),
  ];
}

/// Nhắc chốt số điện nước hằng tháng.
List<PlannedReminder> meterReminders(
  DateTime now, {
  required int day,
  required int hour,
  required int minute,
}) {
  final times =
      nextMeterReminders(now, day: day, hour: hour, minute: minute);
  return [
    for (var i = 0; i < times.length; i++)
      PlannedReminder(
        id: kReminderIdMeterBase + i,
        when: times[i],
        title: 'Chốt số điện nước',
        body: 'Đến kỳ ghi số điện nước tháng '
            '${times[i].month.toString().padLeft(2, '0')}/${times[i].year}. '
            'Mở app để ghi số các phòng.',
      ),
  ];
}
