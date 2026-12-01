import 'package:flutter_test/flutter_test.dart';
import 'package:quanlynhatro/models/location.dart';
import 'package:quanlynhatro/models/room.dart';
import 'package:quanlynhatro/models/room_asset.dart';
import 'package:quanlynhatro/models/tenant.dart';
import 'package:quanlynhatro/services/ai/message_composer_service.dart';
import 'package:quanlynhatro/utils/contract_template.dart';

void main() {
  group('invoiceDaysLate', () {
    test('đến hạn cuối tháng: trong tháng = 0, sau đó tính ngày trễ', () {
      expect(invoiceDaysLate(11, 2026, DateTime(2026, 11, 20)), 0);
      expect(invoiceDaysLate(11, 2026, DateTime(2026, 11, 30, 23)), 0);
      expect(invoiceDaysLate(11, 2026, DateTime(2026, 12, 5)), 5);
      expect(invoiceDaysLate(12, 2026, DateTime(2027, 1, 3)), 3);
    });
  });

  group('buildMessagePrompt', () {
    const ctx = MessageContext(
      buildingName: 'Nhà trọ A',
      roomNumber: '201',
      tenantName: 'Nguyễn An',
      amount: 3500000,
      month: 11,
      year: 2026,
      daysLate: 5,
    );

    test('nhắc quá hạn: có phòng, tên, số tiền, ngày trễ, giọng điệu', () {
      final p = buildMessagePrompt(
          MessageScenario.overdueReminder, MessageTone.firm, ctx);
      expect(p, contains('Phòng: 201'));
      expect(p, contains('Tên khách: Nguyễn An'));
      expect(p, contains('3.500.000đ'));
      expect(p, contains('Số ngày đã trễ: 5'));
      expect(p, contains('tháng 11/2026'));
      expect(p, contains('nghiêm túc'));
      expect(p, contains('KHÔNG bịa'));
    });

    test('nhắc lần 1 không đưa số ngày trễ', () {
      final p = buildMessagePrompt(
          MessageScenario.firstReminder, MessageTone.polite, ctx);
      expect(p, isNot(contains('Số ngày đã trễ')));
      expect(p, contains('lịch sự'));
    });

    test('gia hạn có ngày hết hạn; bảo trì/giá có nội dung người dùng nhập', () {
      final renew = buildMessagePrompt(
          MessageScenario.renewalInquiry,
          MessageTone.friendly,
          MessageContext(
              buildingName: 'A',
              roomNumber: '1',
              contractEnd: DateTime(2026, 12, 31)));
      expect(renew, contains('31/12/2026'));
      expect(renew, contains('gia hạn'));
      final maint = buildMessagePrompt(
          MessageScenario.maintenanceNotice,
          MessageTone.polite,
          const MessageContext(
              buildingName: 'A',
              roomNumber: '1',
              extraNote: 'Cắt nước 8h-11h ngày 5/12'));
      expect(maint, contains('Cắt nước 8h-11h ngày 5/12'));
      expect(MessageScenario.priceAdjustment.needsExtraNote, isTrue);
      expect(MessageScenario.firstReminder.needsExtraNote, isFalse);
    });

    test('không bao giờ chứa SĐT/CCCD (ngữ cảnh không có trường đó)', () {
      final p = buildMessagePrompt(
          MessageScenario.firstReminder, MessageTone.polite, ctx);
      expect(p, isNot(contains('SĐT')));
      expect(p, isNot(contains('CCCD')));
    });

    test('đủ 5 tình huống và 3 giọng điệu đều có nhãn + prompt', () {
      for (final s in MessageScenario.values) {
        expect(s.label, isNotEmpty);
        for (final t in MessageTone.values) {
          expect(t.label, isNotEmpty);
          expect(buildMessagePrompt(s, t, ctx), isNotEmpty);
        }
      }
    });
  });

  group('mẫu hợp đồng / biên bản bàn giao', () {
    const location = Location(
      id: 1,
      name: 'Nhà trọ Đại Linh',
      address: '37 Đại Linh, Hà Nội',
      ownerName: 'Đào Thúy Linh',
      ownerPhone: '0912345678',
      elecPrice: 3500,
      waterPrice: 32000,
    );
    final room = Room(
        id: 5,
        locationId: 1,
        roomNumber: '201',
        floor: 2,
        baseRent: 3000000,
        internetFee: 100000);
    final tenant = Tenant(
      roomId: 5,
      fullName: 'Nguyễn Văn An',
      phone: '0900000001',
      idCard: '001099000001',
      contractStart: DateTime(2026, 1, 1),
      contractEnd: DateTime(2026, 12, 31),
      deposit: 3000000,
    );
    final assets = [
      const RoomAsset(roomId: 5, name: 'Điều hòa', quantity: 1, condition: 'good'),
      const RoomAsset(
          roomId: 5,
          name: 'Giường',
          quantity: 2,
          condition: 'broken',
          notes: 'gãy chân'),
    ];

    test('hợp đồng điền đủ thông tin chủ nhà, khách, tiền, thời hạn, tài sản',
        () {
      final t = buildLeaseContractDraft(
          location: location,
          room: room,
          tenant: tenant,
          assets: assets,
          today: DateTime(2026, 1, 1));
      expect(t, contains('HỢP ĐỒNG THUÊ NHÀ'));
      expect(t, contains('Họ tên: Đào Thúy Linh'));
      expect(t, contains('0912345678'));
      expect(t, contains('Họ tên: Nguyễn Văn An'));
      expect(t, contains('001099000001'));
      expect(t, contains('phòng số 201, tầng 2'));
      expect(t, contains('Từ ngày 01/01/2026 đến ngày 31/12/2026'));
      expect(t, contains('khoảng 11 tháng'));
      expect(t, contains('3.000.000đ/tháng'));
      expect(t, contains('Internet: 100.000đ/tháng'));
      expect(t, isNot(contains('Máy giặt'))); // phí 0 không in
      expect(t, contains('đặt cọc 3.000.000đ'));
      expect(t, contains('1. Điều hòa - SL: 1'));
      expect(t, contains('Giường - SL: 2'));
      expect(t, contains('gãy chân'));
      expect(t, contains('ngày 1 tháng 1 năm 2026'));
    });

    test('thiếu thông tin -> chỗ trống để điền tay, không crash', () {
      final t = buildLeaseContractDraft(
        location: const Location(name: 'Nhà X'),
        room: Room(locationId: 1, roomNumber: '1', baseRent: 0),
        tenant: Tenant(roomId: 1, fullName: 'B'),
        assets: const [],
      );
      expect(t, contains('..........'));
      expect(t, contains('Chưa ghi nhận tài sản'));
    });

    test('biên bản bàn giao: tài sản, cọc, chỉ số công tơ để trống', () {
      final t = buildHandoverReportDraft(
          location: location,
          room: room,
          tenant: tenant,
          assets: assets,
          today: DateTime(2026, 1, 1));
      expect(t, contains('BIÊN BẢN BÀN GIAO PHÒNG'));
      expect(t, contains('Phòng bàn giao: 201, tầng 2'));
      expect(t, contains('Điều hòa'));
      expect(t, contains('3.000.000đ'));
      expect(t, contains('Điện: ..................'));
    });

    test('contractMonths', () {
      expect(contractMonths(DateTime(2026, 1, 15), DateTime(2026, 7, 15)), 6);
      expect(contractMonths(DateTime(2026, 1, 15), DateTime(2026, 7, 14)), 5);
      expect(contractMonths(null, DateTime(2026, 7, 14)), isNull);
      expect(contractMonths(DateTime(2026, 8, 1), DateTime(2026, 7, 1)), isNull);
    });
  });
}
