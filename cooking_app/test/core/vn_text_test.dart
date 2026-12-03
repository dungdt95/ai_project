import 'package:cooking_app/core/utils/vn_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('removeDiacritics', () {
    test('bỏ dấu và chữ thường', () {
      expect(removeDiacritics('Cá kho tộ'), 'ca kho to');
      expect(removeDiacritics('Đậu'), 'dau');
      expect(removeDiacritics('ĐẬU HŨ SỐT CÀ CHUA'), 'dau hu sot ca chua');
      expect(removeDiacritics('Rau muống xào tỏi'), 'rau muong xao toi');
    });

    test('xử lý chuỗi dạng tổ hợp (NFD)', () {
      // "ố" = o + dấu mũ rời + dấu sắc rời
      expect(removeDiacritics('Bố'), 'bo');
    });

    test('chuỗi rỗng và ký tự không dấu giữ nguyên', () {
      expect(removeDiacritics(''), '');
      expect(removeDiacritics('abc 123'), 'abc 123');
    });
  });

  test('normalizeSearch gộp khoảng trắng', () {
    expect(normalizeSearch('  Cá   kho  '), 'ca kho');
  });
}
