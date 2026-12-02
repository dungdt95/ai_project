import 'package:flutter_test/flutter_test.dart';
import 'package:quanlychitieu/data/models/category.dart';
import 'package:quanlychitieu/services/parser/amount_extractor.dart';
import 'package:quanlychitieu/services/parser/category_matcher.dart';
import 'package:quanlychitieu/services/parser/date_extractor.dart';
import 'package:quanlychitieu/services/parser/rule_transaction_parser.dart';
import 'package:quanlychitieu/services/parser/text_normalizer.dart';

// Thứ Năm 03/12/2026.
final now = DateTime(2026, 12, 3, 14, 30);

Category _c(int id, String name, String type, {bool isDefault = true}) =>
    Category(id: id, name: name, type: type, icon: 'x', color: '#000000', isDefault: isDefault);

final cats = <Category>[
  _c(1, 'Ăn uống', 'expense'),
  _c(2, 'Đi lại', 'expense'),
  _c(3, 'Mua sắm', 'expense'),
  _c(4, 'Hóa đơn', 'expense'),
  _c(5, 'Giải trí', 'expense'),
  _c(6, 'Sức khỏe', 'expense'),
  _c(7, 'Học tập', 'expense'),
  _c(8, 'Khác', 'expense'),
  _c(9, 'Lương', 'income'),
  _c(10, 'Thưởng', 'income'),
  _c(11, 'Đầu tư', 'income'),
  _c(12, 'Quà tặng', 'income'),
  _c(13, 'Khác', 'income'),
];

double? amountOf(String s) => extractAmount(foldVietnamese(s))?.value;
DateTime? dateOf(String s) => extractDate(foldVietnamese(s), now)?.date;

void main() {
  test('foldVietnamese giữ nguyên độ dài, bỏ dấu và đ', () {
    expect(foldVietnamese('Đi Phở Hôm Qua'), 'di pho hom qua');
    expect(foldVietnamese('ăn uống').length, 'ăn uống'.length);
  });

  group('amount_extractor', () {
    const cases = <String, double>{
      '50k': 50000,
      'cafe 50 k': 50000,
      '50 nghìn': 50000,
      '50 ngàn': 50000,
      '1tr5': 1500000,
      '1tr2': 1200000,
      '1,5tr': 1500000,
      '1.5 triệu': 1500000,
      '2 triệu': 2000000,
      '250.000đ': 250000,
      '250000': 250000,
      'năm mươi nghìn': 50000,
      'năm chục nghìn': 50000,
      'hai trăm nghìn': 200000,
      'một triệu rưỡi': 1500000,
      '1 củ': 1000000,
      '2 triệu 500 nghìn': 2500000,
      'mười lăm nghìn': 15000,
      'một triệu hai trăm nghìn': 1200000,
      '1.250.000': 1250000,
      '35k rưỡi': 35500,
    };
    cases.forEach((input, expected) {
      test('"$input" → $expected', () => expect(amountOf(input), expected));
    });

    test('không bắt nhầm số ngày/giờ/số lượng làm tiền', () {
      expect(amountOf('ngày 15'), isNull);
      expect(amountOf('hôm 15/11'), isNull);
      expect(amountOf('thứ 2 tuần trước'), isNull);
      expect(amountOf('đi chơi lúc 8h'), isNull);
      expect(amountOf('đi 5km'), isNull);
      expect(amountOf('mua 3 cái bánh'), isNull);
      expect(amountOf('ăn phở ngày 15 hết 55k'), 55000);
      expect(amountOf('15/11 trả nợ 2tr'), 2000000);
    });

    test('"thu 5tr" là khoản thu, không phải thứ 5', () {
      expect(amountOf('thu 5tr tiền nhà'), 5000000);
    });

    test('ghi nhận vị trí', () {
      final m = extractAmount(foldVietnamese('an pho 55k hom qua'))!;
      expect(m.start, 7);
      expect(m.end, 10);
    });
  });

  group('date_extractor', () {
    test('hôm nay / qua / kia', () {
      expect(dateOf('hôm nay'), DateTime(2026, 12, 3));
      expect(dateOf('hôm qua'), DateTime(2026, 12, 2));
      expect(dateOf('hôm kia'), DateTime(2026, 12, 1));
    });
    test('buổi nay / qua', () {
      expect(dateOf('sáng nay'), DateTime(2026, 12, 3));
      expect(dateOf('tối nay'), DateTime(2026, 12, 3));
      expect(dateOf('tối qua'), DateTime(2026, 12, 2));
    });
    test('ngày 15 → tháng hiện tại hoặc tháng trước', () {
      expect(dateOf('ngày 2'), DateTime(2026, 12, 2));
      expect(dateOf('ngày 15'), DateTime(2026, 11, 15));
      expect(dateOf('ngày 31'), DateTime(2026, 10, 31));
    });
    test('15/11 và 15/11/2026', () {
      expect(dateOf('15/11'), DateTime(2026, 11, 15));
      expect(dateOf('15/11/2026'), DateTime(2026, 11, 15));
      expect(dateOf('ngày 5/12/25'), DateTime(2025, 12, 5));
      expect(dateOf('20/12'), DateTime(2025, 12, 20)); // chưa tới → năm trước
      expect(dateOf('31/02'), isNull);
    });
    test('thứ trong tuần', () {
      expect(dateOf('thứ 2'), DateTime(2026, 11, 30));
      expect(dateOf('thứ 5'), DateTime(2026, 12, 3)); // hôm nay
      expect(dateOf('thứ 6'), DateTime(2026, 11, 27));
      expect(dateOf('chủ nhật'), DateTime(2026, 11, 29));
      expect(dateOf('thứ 2 tuần trước'), DateTime(2026, 11, 23));
      expect(dateOf('thứ sáu tuần trước'), DateTime(2026, 11, 27));
    });
    test('không có ngày → null', () {
      expect(dateOf('ăn phở'), isNull);
    });
  });

  group('category_matcher', () {
    String? nameOf(String s, [List<Category>? list]) =>
        matchCategory(foldVietnamese(s), list ?? cats)?.category.name;

    test('từ điển mặc định, bỏ dấu', () {
      expect(nameOf('Phở bò'), 'Ăn uống');
      expect(nameOf('cà phê'), 'Ăn uống');
      expect(nameOf('đổ xăng'), 'Đi lại');
      expect(nameOf('tiền điện'), 'Hóa đơn');
      expect(nameOf('xem phim'), 'Giải trí');
    });
    test('khớp theo từ, không theo chuỗi con', () {
      expect(nameOf('tan trang'), isNull); // "an" nằm trong "tan" nhưng không phải từ
    });
    test('nước: hóa đơn hay đồ uống tùy ngữ cảnh', () {
      expect(nameOf('tiền nước'), 'Hóa đơn');
      expect(nameOf('nước ngọt'), 'Ăn uống');
    });
    test('danh mục người dùng ưu tiên khi dài hơn', () {
      final list = [...cats, _c(20, 'Thú cưng', 'expense', isDefault: false)];
      expect(nameOf('mua thức ăn thú cưng', list), 'Thú cưng');
    });
    test('không dùng "Khác" làm căn cứ', () {
      expect(nameOf('chi khác'), isNull);
    });
  });

  group('rule_transaction_parser', () {
    ParsedTransaction p(String s, [List<Category>? list]) =>
        parseTransaction(s, list ?? cats, now: now);

    test('"ăn phở 55k hôm qua"', () {
      final r = p('ăn phở 55k hôm qua');
      expect(r.amount, 55000);
      expect(r.type, 'expense');
      expect(r.categoryName, 'Ăn uống');
      expect(r.categoryId, 1);
      expect(r.date, DateTime(2026, 12, 2));
      expect(r.note, 'ăn phở');
      expect(r.confidence, greaterThanOrEqualTo(0.9));
    });

    test('từ bỏ dấu trùng nghĩa không biến khoản chi thành khoản thu', () {
      expect(p('ăn trưa bình thường 30k').type, 'expense');
      expect(p('mua nhẫn 5tr').type, 'expense');
      expect(p('nhận thưởng 2tr').type, 'income');
      expect(p('nhận thưởng 2tr').categoryName, 'Thưởng');
      // Gõ không dấu: không phân biệt được, vẫn hiểu là thưởng.
      expect(p('thuong tet 5tr').type, 'income');
    });

    const sentences = <(String, double?, String, String?)>[
      ('cafe 30k', 30000, 'expense', 'Ăn uống'),
      ('trà sữa 45 nghìn tối nay', 45000, 'expense', 'Ăn uống'),
      ('bún chả 1tr5 hôm kia', 1500000, 'expense', 'Ăn uống'),
      ('đổ xăng 80k', 80000, 'expense', 'Đi lại'),
      ('grab đi làm 65.000đ', 65000, 'expense', 'Đi lại'),
      ('gửi xe 5k sáng nay', 5000, 'expense', 'Đi lại'),
      ('tiền điện tháng này 850k', 850000, 'expense', 'Hóa đơn'),
      ('đóng tiền internet 250000', 250000, 'expense', 'Hóa đơn'),
      ('wifi nhà 1,5tr ngày 5', 1500000, 'expense', 'Hóa đơn'),
      ('mua áo 2 triệu ngày 20/11', 2000000, 'expense', 'Mua sắm'),
      ('mua giày một triệu rưỡi', 1500000, 'expense', 'Mua sắm'),
      ('xem phim 120k thứ 6', 120000, 'expense', 'Giải trí'),
      ('mua thuốc 85k', 85000, 'expense', 'Sức khỏe'),
      ('khám bệnh năm trăm nghìn', 500000, 'expense', 'Sức khỏe'),
      ('mua sách 150k', 150000, 'expense', 'Học tập'),
      ('học phí 3 triệu', 3000000, 'expense', 'Học tập'),
      ('nhận lương 15tr', 15000000, 'income', 'Lương'),
      ('lương tháng 11 12tr hôm qua', 12000000, 'income', 'Lương'),
      ('thưởng tết 2 củ', 2000000, 'income', 'Thưởng'),
      ('tiền lãi tiết kiệm 350k', 350000, 'income', 'Đầu tư'),
      ('được cho 500k', 500000, 'income', 'Quà tặng'),
      ('nhận 200k từ bạn', 200000, 'income', null),
      ('chi tiêu linh tinh 100 nghìn', 100000, 'expense', null),
      ('ăn tối 15/11 hết 220k', 220000, 'expense', 'Ăn uống'),
    ];
    for (final (input, amount, type, cat) in sentences) {
      test('"$input"', () {
        final r = p(input);
        expect(r.amount, amount);
        expect(r.type, type);
        expect(r.categoryName, cat);
      });
    }

    test('ngày được tách khỏi ghi chú', () {
      final r = p('mua áo 2 triệu ngày 20/11');
      expect(r.date, DateTime(2026, 11, 20));
      expect(r.note, 'mua áo');
    });

    test('thứ 2 tuần trước + ghi chú gọn', () {
      final r = p('Cafe với bạn 70k thứ 2 tuần trước.');
      expect(r.date, DateTime(2026, 11, 23));
      expect(r.note, 'Cafe với bạn');
    });

    test('thiếu số tiền → confidence thấp, amount null', () {
      final r = p('ăn phở hôm qua');
      expect(r.amount, isNull);
      expect(r.categoryName, 'Ăn uống');
      expect(r.confidence, lessThan(0.5));
    });

    test('có số tiền nhưng không khớp danh mục → confidence thấp (< 0.6)', () {
      final r = p('trả nợ anh Ba 2tr');
      expect(r.amount, 2000000);
      expect(r.categoryId, isNull);
      expect(r.confidence, lessThan(0.6));
    });

    test('không có gì → confidence 0, ngày hôm nay', () {
      final r = p('xin chào');
      expect(r.confidence, 0);
      expect(r.date, DateTime(2026, 12, 3));
      expect(r.type, 'expense');
    });

    test('dấu hiệu thu nhập ghi đè danh mục chi', () {
      final r = p('nhận tiền mua sách 300k');
      expect(r.type, 'income');
      expect(r.categoryName, isNot('Học tập'));
    });

    test('fallbackCategory dùng "Khác" theo loại', () {
      expect(fallbackCategory('expense', cats)!.id, 8);
      expect(fallbackCategory('income', cats)!.id, 13);
      expect(fallbackCategory('income', const []), isNull);
    });

    test('câu hoa/thường và dấu cách thừa', () {
      final r = p('  PHỞ   55K   Hôm Qua  ');
      expect(r.amount, 55000);
      expect(r.date, DateTime(2026, 12, 2));
      expect(r.note, 'PHỞ');
    });
  });
}
