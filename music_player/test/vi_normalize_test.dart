import 'package:flutter_test/flutter_test.dart';
import 'package:music_player/core/util/vi_normalize.dart';

void main() {
  test('bỏ dấu và về chữ thường', () {
    expect(foldVietnamese('Sơn Tùng M-TP'), contains('son tung'));
    expect(foldVietnamese('Sơn Tùng M-TP'), 'son tung m-tp');
  });

  test('đ/Đ thành d', () {
    expect(foldVietnamese('ĐEN'), 'den');
    expect(foldVietnamese('Đình Dũng'), 'dinh dung');
  });

  test('gộp khoảng trắng và cắt hai đầu', () {
    expect(foldVietnamese('  Hà   Nội \n'), 'ha noi');
  });

  test('chuỗi rỗng và ký tự không phải tiếng Việt giữ nguyên', () {
    expect(foldVietnamese(''), '');
    expect(foldVietnamese('Beyoncé 123'), 'beyonce 123');
    expect(foldVietnamese('日本語'), '日本語');
  });

  test('dạng tổ hợp (NFD) cũng bỏ dấu', () {
    expect(foldVietnamese('Tu\u0300ng'), 'tung');
  });
}
