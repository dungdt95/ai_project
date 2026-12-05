import 'package:appraisal_app/core/utils/vi_normalize.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('foldVietnamese', () {
    test('bỏ dấu và chữ thường', () {
      expect(foldVietnamese('Trầu bà lá xẻ'), 'trau ba la xe');
      expect(foldVietnamese('Đuôi'), 'duoi');
      expect(foldVietnamese('ĐƯỜNG ƯỚC LƯỢNG'), 'duong uoc luong');
      expect(foldVietnamese('Mèo Anh lông ngắn'), 'meo anh long ngan');
    });

    test('đủ các nguyên âm có dấu', () {
      expect(foldVietnamese('àáảãạăằắẳẵặâầấẩẫậ'), 'a' * 17);
      expect(foldVietnamese('èéẻẽẹêềếểễệ'), 'e' * 11);
      expect(foldVietnamese('òóỏõọôồốổỗộơờớởỡợ'), 'o' * 17);
      expect(foldVietnamese('ùúủũụưừứửữự'), 'u' * 11);
      expect(foldVietnamese('ỳýỷỹỵ ìíỉĩị'), 'yyyyy iiiii');
    });

    test('gộp khoảng trắng, cắt hai đầu', () {
      expect(foldVietnamese('  Áo   khoác \t bomber \n'), 'ao khoac bomber');
    });

    test('chuỗi rỗng, số, ký tự khác giữ nguyên', () {
      expect(foldVietnamese(''), '');
      expect(foldVietnamese('   '), '');
      expect(
        foldVietnamese('Nike Air-Max 90 (2020)'),
        'nike air-max 90 (2020)',
      );
    });

    test('chuỗi dạng tổ hợp (NFD) cũng bỏ dấu', () {
      // "Trầu" gồm a + dấu mũ + dấu huyền ở dạng tách rời.
      expect(foldVietnamese('Trầu'), 'trau');
    });

    test('chạy được với emoji (cặp thay thế)', () {
      expect(foldVietnamese('Cây 🌿 Đẹp'), 'cay 🌿 dep');
    });
  });
}
