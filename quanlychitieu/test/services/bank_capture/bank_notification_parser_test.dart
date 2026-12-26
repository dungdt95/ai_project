import 'package:flutter_test/flutter_test.dart';
import 'package:quanlychitieu/data/models/category.dart';
import 'package:quanlychitieu/services/bank_capture/bank_notification_parser.dart';
import 'package:quanlychitieu/services/bank_capture/bank_registry.dart';

void main() {
  const categories = [
    Category(id: 1, name: 'Ăn uống', type: 'expense', icon: 'restaurant', color: '#F44336'),
    Category(id: 2, name: 'Đi lại', type: 'expense', icon: 'directions_car', color: '#FF9800'),
    Category(id: 3, name: 'Mua sắm', type: 'expense', icon: 'shopping_bag', color: '#9C27B0'),
    Category(id: 4, name: 'Hóa đơn', type: 'expense', icon: 'receipt', color: '#3F51B5'),
    Category(id: 5, name: 'Giải trí', type: 'expense', icon: 'movie', color: '#E91E63'),
    Category(id: 6, name: 'Sức khỏe', type: 'expense', icon: 'local_hospital', color: '#F44336'),
    Category(id: 7, name: 'Học tập', type: 'expense', icon: 'school', color: '#2196F3'),
    Category(id: 8, name: 'Khác', type: 'expense', icon: 'more_horiz', color: '#9E9E9E'),
    Category(id: 9, name: 'Lương', type: 'income', icon: 'payments', color: '#4CAF50'),
  ];

  final receivedAt = DateTime(2026, 12, 16, 12, 5);

  group('BankRegistry', () {
    test('đặt 3 ngân hàng ưu tiên TPBank, MB Bank, Techcombank lên đầu', () {
      expect(
        BankRegistry.all.take(3).map((b) => b.code).toList(),
        ['TPB', 'MB', 'TCB'],
      );
      expect(BankRegistry.all.take(3).every((b) => b.isPriority), isTrue);
      expect(BankRegistry.findByPackage('com.tpb.mb.gprsandroid')?.name, 'TPBank');
      expect(BankRegistry.findByPackage('com.mbmobile')?.name, 'MB Bank');
      expect(BankRegistry.findByPackage('vn.com.techcombank.bb.app')?.name, 'Techcombank');
      expect(BankRegistry.findByPackage('com.mservice.momotransfer')?.defaultWalletType, 'ewallet');
      expect(BankRegistry.findByPackage('com.unknown.app'), isNull);
    });
  });

  group('Ngân hàng ưu tiên: TPBank, MB Bank, Techcombank', () {
    test('TPBank: dấu trừ + SD + ND', () {
      final res = parseBankExpenseNotification(
        packageName: 'com.tpb.mb.gprsandroid',
        title: 'Biến động số dư',
        body: 'TK 01234567890 -150,000 VND lúc 12:05 16/12/2026. SD: 5,000,000 VND. ND: HIGHLANDS COFFEE',
        receivedAt: receivedAt,
        categories: categories,
      );
      expect(res, isNotNull);
      expect(res!.amount, 150000);
      expect(res.bankCode, 'TPB');
      expect(res.bankName, 'TPBank');
      expect(res.txDate, '2026-12-16');
      expect(res.suggestedNote, 'HIGHLANDS COFFEE');
      expect(res.suggestedCategoryName, 'Ăn uống');
    });

    test('TPBank: PS: -250,000 VND và thanh toán thẻ không dấu trừ', () {
      final ps = parseBankExpenseNotification(
        packageName: 'com.tpb.mb.gprsandroid',
        title: null,
        body: 'TK 0123xxx PS: -250,000 VND luc 10:00 15/12/2026. SD: 1,200,000 VND. ND: XANH SM',
        receivedAt: receivedAt,
        categories: categories,
      );
      expect(ps, isNotNull);
      expect(ps!.amount, 250000);
      expect(ps.txDate, '2026-12-15');
      expect(ps.suggestedCategoryName, 'Đi lại');

      final card = parseBankExpenseNotification(
        packageName: 'com.tpb.mb.gprsandroid',
        title: 'TPBank',
        body: 'Thanh toan the 4567xxxx so tien 120,000 VND tai PHARMACITY',
        receivedAt: receivedAt,
        categories: categories,
      );
      expect(card, isNotNull);
      expect(card!.amount, 120000);
      expect(card.suggestedNote, 'PHARMACITY');
      expect(card.suggestedCategoryName, 'Sức khỏe');
    });

    test('MB Bank: GD: -85,000VND, Biến động số dư, Giao dịch thẻ', () {
      final gd = parseBankExpenseNotification(
        packageName: 'com.mbmobile',
        title: 'MB Bank',
        body: 'TK 098xxx789 | GD: -85,000VND 16/12/26 08:30 | SD: 12,345,000VND | ND: GRABFOOD',
        receivedAt: receivedAt,
        categories: categories,
      );
      expect(gd, isNotNull);
      expect(gd!.amount, 85000);
      expect(gd.txDate, '2026-12-16');
      expect(gd.suggestedNote, 'GRABFOOD');
      expect(gd.suggestedCategoryName, 'Ăn uống');

      final delta = parseBankExpenseNotification(
        packageName: 'com.mbmobile',
        title: null,
        body: 'Biến động số dư: -500,000 VND. Số dư hiện tại: 9,500,000 VND',
        receivedAt: receivedAt,
        categories: categories,
      );
      expect(delta, isNotNull);
      expect(delta!.amount, 500000);
      expect(delta.suggestedNote, 'Chi tiêu qua MB Bank');
      expect(delta.suggestedCategoryName, 'Khác');

      final card = parseBankExpenseNotification(
        packageName: 'com.mbmobile',
        title: null,
        body: 'Giao dịch thẻ 4123xxxx -320,000 VND tại CGV VINCOM',
        receivedAt: receivedAt,
        categories: categories,
      );
      expect(card, isNotNull);
      expect(card!.amount, 320000);
      expect(card.suggestedNote, 'CGV VINCOM');
      expect(card.suggestedCategoryName, 'Giải trí');
    });

    test('Techcombank: Số tiền GD, thanh toán tại merchant, dấu trừ trực tiếp', () {
      final tcb1 = parseBankExpenseNotification(
        packageName: 'vn.com.techcombank.bb.app',
        title: 'Techcombank',
        body: 'Tài khoản: 1903xxx | Số tiền GD: -200,000 VND | Số dư: 10,000,000 VND | Nội dung: SHOPEE PAY',
        receivedAt: receivedAt,
        categories: categories,
      );
      expect(tcb1, isNotNull);
      expect(tcb1!.amount, 200000);
      expect(tcb1.suggestedNote, 'SHOPEE PAY');
      expect(tcb1.suggestedCategoryName, 'Mua sắm');

      final tcb2 = parseBankExpenseNotification(
        packageName: 'vn.com.techcombank.bb.app',
        title: null,
        body: 'Quý khách vừa thanh toán 150,000 VND tại CIRCLE K',
        receivedAt: receivedAt,
        categories: categories,
      );
      expect(tcb2, isNotNull);
      expect(tcb2!.amount, 150000);
      expect(tcb2.suggestedNote, 'CIRCLE K');
      expect(tcb2.suggestedCategoryName, 'Ăn uống');

      final tcb3 = parseBankExpenseNotification(
        packageName: 'vn.com.techcombank.bb.app',
        title: null,
        body: '-1,250,000 VND. Số dư: 8,750,000 VND. Nội dung: EVN HANOI',
        receivedAt: receivedAt,
        categories: categories,
      );
      expect(tcb3, isNotNull);
      expect(tcb3!.amount, 1250000);
      expect(tcb3.suggestedCategoryName, 'Hóa đơn');
    });
  });

  group('Ngân hàng khác & Ví điện tử', () {
    test('Vietcombank, MoMo, ZaloPay đều parse chính xác', () {
      final vcb = parseBankExpenseNotification(
        packageName: 'com.VCB',
        title: 'VCB Digibank',
        body: 'Số dư TK VCB 001100xxx thay đổi -250,000 VND lúc 16-12-2026. Số dư 10,500,000 VND. Ref: FT26350123456789 PETROLIMEX',
        receivedAt: receivedAt,
        categories: categories,
      );
      expect(vcb, isNotNull);
      expect(vcb!.amount, 250000);
      expect(vcb.suggestedNote, 'PETROLIMEX');
      expect(vcb.suggestedCategoryName, 'Đi lại');

      final momo = parseBankExpenseNotification(
        packageName: 'com.mservice.momotransfer',
        title: 'Thanh toán thành công',
        body: 'Bạn vừa thanh toán 45.000đ cho Phúc Long Coffee',
        receivedAt: receivedAt,
        categories: categories,
      );
      expect(momo, isNotNull);
      expect(momo!.amount, 45000);
      expect(momo.suggestedNote, 'Phúc Long Coffee');
      expect(momo.suggestedCategoryName, 'Ăn uống');

      final zlp = parseBankExpenseNotification(
        packageName: 'vn.com.vng.zalopay',
        title: 'ZaloPay',
        body: 'Chuyển tiền thành công 300.000đ đến Nguyễn Văn A',
        receivedAt: receivedAt,
        categories: categories,
      );
      expect(zlp, isNotNull);
      expect(zlp!.amount, 300000);
      expect(zlp.suggestedNote, 'Nguyễn Văn A');
    });

    test('Ghi nợ ACB & Rút tiền BIDV', () {
      final acb = parseBankExpenseNotification(
        packageName: 'mobile.acb.com.vn',
        title: null,
        body: 'Ghi nợ 500,000 VND từ TK 123456. SD: 2,000,000 VND',
        receivedAt: receivedAt,
        categories: categories,
      );
      expect(acb, isNotNull);
      expect(acb!.amount, 500000);

      final bidv = parseBankExpenseNotification(
        packageName: 'com.vnpay.bidv',
        title: null,
        body: 'Rút tiền 1,000,000 VND tại ATM BIDV lúc 10:00',
        receivedAt: receivedAt,
        categories: categories,
      );
      expect(bidv, isNotNull);
      expect(bidv!.amount, 1000000);
      expect(bidv.suggestedNote, 'ATM BIDV');
    });
  });

  group('Lọc nhiễu & Từ chối cộng tiền', () {
    test('loại bỏ thông báo OTP, quảng cáo, đăng nhập dù có chứa số tiền', () {
      final samples = [
        'Mã OTP của bạn là 123456 cho giao dịch -500,000 VND',
        'Mã xác thực giao dịch 200,000 VND là 889900',
        'Mã bảo mật Smart OTP: 654321',
        'Verification code for 100,000 VND payment',
        'Ưu đãi giảm ngay 50,000đ khi thanh toán qua TPBank',
        'Khuyến mãi voucher 100,000đ hoàn tiền lên đến 20%',
        'Mở thẻ tín dụng ngay nhận quà, vay tiêu dùng lãi suất thấp',
        'Tặng ngay 50k cho giao dịch đầu tiên',
        'Cảnh báo đăng nhập trên thiết bị mới lúc 12:00',
      ];
      for (final body in samples) {
        final res = parseBankExpenseNotification(
          packageName: 'com.tpb.mb.gprsandroid',
          title: null,
          body: body,
          receivedAt: receivedAt,
          categories: categories,
        );
        expect(res, isNull, reason: 'Phải loại bỏ: $body');
      }
    });

    test('loại bỏ thông báo cộng tiền / nhận tiền / hoàn tiền', () {
      final credits = [
        'TK 01234567890 +150,000 VND lúc 12:05 16/12/2026. SD: 5,150,000 VND.',
        'TK 098xxx789 | GD: +1,000,000VND | SD: 13,000,000VND | ND: LUONG',
        'TK 0123xxx PS: +500,000 VND. SD: 2,500,000 VND',
        'Tài khoản: 1903xxx | Số tiền GD: +2,000,000 VND | Số dư: 12,000,000 VND',
        'Ghi có 500,000 VND vào tài khoản 123456',
        'Bạn vừa nhận được 200.000đ từ Nguyễn Văn B',
        'Tài khoản được cộng 100,000 VND',
        'Biến động số dư tăng 300,000 VND',
        'Quý khách nhận tiền 400,000 VND',
      ];
      for (final body in credits) {
        final res = parseBankExpenseNotification(
          packageName: 'com.mbmobile',
          title: null,
          body: body,
          receivedAt: receivedAt,
          categories: categories,
        );
        expect(res, isNull, reason: 'Phải từ chối cộng tiền: $body');
      }
    });

    test('loại bỏ thông báo chỉ báo số dư, body rỗng hoặc package lạ', () {
      expect(
        parseBankExpenseNotification(
          packageName: 'com.tpb.mb.gprsandroid',
          title: null,
          body: 'Số dư hiện tại của quý khách là 5,000,000 VND',
          receivedAt: receivedAt,
          categories: categories,
        ),
        isNull,
      );
      expect(
        parseBankExpenseNotification(
          packageName: 'com.tpb.mb.gprsandroid',
          title: null,
          body: '   ',
          receivedAt: receivedAt,
          categories: categories,
        ),
        isNull,
      );
      expect(
        parseBankExpenseNotification(
          packageName: 'com.facebook.katana',
          title: null,
          body: 'TK 0123 -150,000 VND',
          receivedAt: receivedAt,
          categories: categories,
        ),
        isNull,
      );
    });
  });

  group('Ca biên: ND dài, từ khóa trong ND, dedupeHash', () {
    test('từ khóa cộng tiền nằm trong ND của giao dịch trừ tiền vẫn được ghi nhận', () {
      final res = parseBankExpenseNotification(
        packageName: 'com.tpb.mb.gprsandroid',
        title: null,
        body: 'TK 0123 -150,000 VND luc 12:05 16/12/2026. SD: 5,000,000 VND. ND: TRA LAI TIEN NHAN DUOC',
        receivedAt: receivedAt,
        categories: categories,
      );
      expect(res, isNotNull);
      expect(res!.amount, 150000);
    });

    test('cắt bớt ghi chú dài hơn 120 ký tự và loại bỏ mã trace/SD dư', () {
      final longMerchant = List.filled(30, 'ABCDE').join(' ');
      final res = parseBankExpenseNotification(
        packageName: 'com.mbmobile',
        title: null,
        body: 'TK 098 | GD: -50,000VND 16/12/26 | ND: $longMerchant FT26350123456789. SD: 9,000,000 VND',
        receivedAt: receivedAt,
        categories: categories,
      );
      expect(res, isNotNull);
      expect(res!.suggestedNote.length, lessThanOrEqualTo(120));
      expect(res.suggestedNote, isNot(contains('FT26350123456789')));
      expect(res.suggestedNote, isNot(contains('9,000,000')));
    });

    test('dedupeHash giống nhau trong cùng bucket 2 phút và khác khi đổi bucket/số tiền', () {
      const body = 'TK 0123 -150,000 VND luc 12:05 16/12/2026. SD: 5,000,000 VND. ND: HIGHLANDS';
      final t1 = DateTime.utc(2026, 12, 16, 12, 0, 10);
      final t2 = DateTime.utc(2026, 12, 16, 12, 1, 50); // cùng bucket 2 phút [12:00..12:02)
      final t3 = DateTime.utc(2026, 12, 16, 12, 2, 10); // sang bucket tiếp theo

      final r1 = parseBankExpenseNotification(
        packageName: 'com.tpb.mb.gprsandroid',
        title: null,
        body: body,
        receivedAt: t1,
        categories: categories,
      )!;
      final r2 = parseBankExpenseNotification(
        packageName: 'com.tpb.mb.gprsandroid',
        title: null,
        body: body,
        receivedAt: t2,
        categories: categories,
      )!;
      final r3 = parseBankExpenseNotification(
        packageName: 'com.tpb.mb.gprsandroid',
        title: null,
        body: body,
        receivedAt: t3,
        categories: categories,
      )!;

      expect(r1.dedupeHash, r2.dedupeHash);
      expect(r1.dedupeHash, hasLength(16));
      expect(r1.dedupeHash, isNot(r3.dedupeHash));
    });
  });

  group('Techcombank Mobile: định dạng VND đứng trước số tiền', () {
    test('khớp tiêu đề - VND 150,000 và bỏ qua Số dư: VND 10,000,000', () {
      final res = parseBankExpenseNotification(
        packageName: 'vn.com.techcombank.bb.app',
        title: '- VND 150,000',
        body: 'Tài khoản: 1903xxx\nSố dư: VND 10,000,000\nNội dung: HIGHLANDS COFFEE',
        receivedAt: receivedAt,
        categories: categories,
      );
      expect(res, isNotNull);
      expect(res!.amount, 150000);
      expect(res.bankCode, 'TCB');
      expect(res.suggestedCategoryName, 'Ăn uống');
      expect(res.suggestedNote, 'HIGHLANDS COFFEE');
    });

    test('khớp tiêu đề -VND 85,000 không khoảng trắng sau dấu trừ', () {
      final res = parseBankExpenseNotification(
        packageName: 'vn.com.techcombank.bb.app',
        title: '-VND 85,000',
        body: 'Tài khoản: 1903xxx | Số dư: VND 5,000,000 | Nội dung: GRABFOOD',
        receivedAt: receivedAt,
        categories: categories,
      );
      expect(res, isNotNull);
      expect(res!.amount, 85000);
      expect(res.bankCode, 'TCB');
      expect(res.suggestedCategoryName, 'Ăn uống');
      expect(res.suggestedNote, 'GRABFOOD');
    });

    test('khớp dấu trừ Unicode U+2212 và các dấu gạch ngang Unicode', () {
      final unicodeMinus = parseBankExpenseNotification(
        packageName: 'vn.com.techcombank.bb.app',
        title: '\u2212 VND 250,000',
        body: 'Tài khoản: 1903xxx | Số dư: VND 5,000,000',
        receivedAt: receivedAt,
        categories: categories,
      );
      expect(unicodeMinus, isNotNull);
      expect(unicodeMinus!.amount, 250000);

      final enDash = parseBankExpenseNotification(
        packageName: 'vn.com.techcombank.bb.app',
        title: '\u2013 VND 120,000',
        body: '',
        receivedAt: receivedAt,
        categories: categories,
      );
      expect(enDash, isNotNull);
      expect(enDash!.amount, 120000);
    });

    test('khớp VND -320,000, VND - 150,000 và - VND 50000', () {
      final prefix1 = parseBankExpenseNotification(
        packageName: 'vn.com.techcombank.bb.app',
        title: 'VND -320,000',
        body: 'Tài khoản: 1903xxx | Số dư: VND 8,000,000',
        receivedAt: receivedAt,
        categories: categories,
      );
      expect(prefix1, isNotNull);
      expect(prefix1!.amount, 320000);

      final prefix2 = parseBankExpenseNotification(
        packageName: 'vn.com.techcombank.bb.app',
        title: 'VND - 150,000',
        body: 'Tài khoản: 1903xxx | Số dư: VND 8,000,000',
        receivedAt: receivedAt,
        categories: categories,
      );
      expect(prefix2, isNotNull);
      expect(prefix2!.amount, 150000);

      final ungrouped = parseBankExpenseNotification(
        packageName: 'vn.com.techcombank.bb.app',
        title: '- VND 50000',
        body: 'Số dư: VND 1,000,000',
        receivedAt: receivedAt,
        categories: categories,
      );
      expect(ungrouped, isNotNull);
      expect(ungrouped!.amount, 50000);
    });

    test('hỗ trợ chỉ có title chứa số tiền khi body rỗng và bỏ qua title không có tiền', () {
      final titleOnly = parseBankExpenseNotification(
        packageName: 'vn.com.techcombank.bb.app',
        title: '- VND 150,000',
        body: '',
        receivedAt: receivedAt,
        categories: categories,
      );
      expect(titleOnly, isNotNull);
      expect(titleOnly!.amount, 150000);
      expect(titleOnly.bankCode, 'TCB');

      final titleWithoutAmount = parseBankExpenseNotification(
        packageName: 'vn.com.techcombank.bb.app',
        title: 'Thông báo Techcombank',
        body: '',
        receivedAt: receivedAt,
        categories: categories,
      );
      expect(titleWithoutAmount, isNull);
    });

    test('hỗ trợ mẫu Thanh toán VND..., Số tiền: VND... và Số tiền: - VND...', () {
      final verbPrefix = parseBankExpenseNotification(
        packageName: 'vn.com.techcombank.bb.app',
        title: 'Techcombank',
        body: 'Thanh toán VND 150,000 tại HIGHLANDS COFFEE',
        receivedAt: receivedAt,
        categories: categories,
      );
      expect(verbPrefix, isNotNull);
      expect(verbPrefix!.amount, 150000);
      expect(verbPrefix.suggestedNote, 'HIGHLANDS COFFEE');

      final soTienPrefix = parseBankExpenseNotification(
        packageName: 'vn.com.techcombank.bb.app',
        title: 'Techcombank',
        body: 'Giao dịch thẻ 4567xxxx. Số tiền: VND 180,000',
        receivedAt: receivedAt,
        categories: categories,
      );
      expect(soTienPrefix, isNotNull);
      expect(soTienPrefix!.amount, 180000);

      final labeledMinusPrefix = parseBankExpenseNotification(
        packageName: 'vn.com.techcombank.bb.app',
        title: 'Techcombank',
        body: 'Số tiền: - VND 210,000. Số dư: VND 5,000,000',
        receivedAt: receivedAt,
        categories: categories,
      );
      expect(labeledMinusPrefix, isNotNull);
      expect(labeledMinusPrefix!.amount, 210000);
    });

    test('chặn tiền vào dạng + VND 500,000 và VND +500,000', () {
      final plusBefore = parseBankExpenseNotification(
        packageName: 'vn.com.techcombank.bb.app',
        title: '+ VND 500,000',
        body: 'Tài khoản: 1903xxx\nSố dư: VND 15,000,000',
        receivedAt: receivedAt,
        categories: categories,
      );
      expect(plusBefore, isNull);

      final vndPlus = parseBankExpenseNotification(
        packageName: 'vn.com.techcombank.bb.app',
        title: 'VND +500,000',
        body: 'Tài khoản: 1903xxx\nSố dư: VND 15,000,000',
        receivedAt: receivedAt,
        categories: categories,
      );
      expect(vndPlus, isNull);
    });

    test('chặn các cụm nhiễu mới quay so, trung thuong, gui tiet kiem, lai suat', () {
      final noiseSamples = [
        'Tham gia quay số nhận quà - VND 100,000',
        'Chúc mừng trúng thưởng chương trình - VND 200,000',
        'Gửi tiết kiệm online nhận ngay ưu đãi 500,000 VND',
        'Lãi suất tiết kiệm hấp dẫn cho khoản 10,000,000 VND',
      ];
      for (final body in noiseSamples) {
        final res = parseBankExpenseNotification(
          packageName: 'vn.com.techcombank.bb.app',
          title: 'Techcombank',
          body: body,
          receivedAt: receivedAt,
          categories: categories,
        );
        expect(res, isNull, reason: 'Phải loại bỏ cụm nhiễu: $body');
      }
    });
  });
}
