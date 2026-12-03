import 'package:cooking_app/core/utils/grocery_category.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  GroceryCategory c(String s) => categorizeIngredient(s);

  group('categorizeIngredient: ca dễ nhầm', () {
    test('cà chua không phải cá', () {
      expect(c('Cà chua'), GroceryCategory.rauCu);
      expect(c('cà chua bi'), GroceryCategory.rauCu);
      expect(c('Cà rốt'), GroceryCategory.rauCu);
      expect(c('cà tím'), GroceryCategory.rauCu);
    });
    test('cá lóc là thịt cá', () {
      expect(c('Cá lóc'), GroceryCategory.thitCa);
      expect(c('cá hồi'), GroceryCategory.thitCa);
    });
    test('đậu hũ khác đậu que', () {
      expect(c('Đậu hũ'), GroceryCategory.suaDongLanh);
      expect(c('đậu phụ'), GroceryCategory.suaDongLanh);
      expect(c('Đậu que'), GroceryCategory.rauCu);
    });
    test('dầu ăn không bị tính là đậu', () {
      expect(c('Dầu ăn'), GroceryCategory.kho);
      expect(c('đậu xanh'), GroceryCategory.kho);
    });
    test('đậu đứng một mình chưa rõ -> khác', () {
      expect(c('Đậu'), GroceryCategory.khac);
    });
  });

  group('categorizeIngredient: nhóm cơ bản', () {
    test('thịt cá trứng', () {
      expect(c('Thịt ba chỉ'), GroceryCategory.thitCa);
      expect(c('Trứng gà'), GroceryCategory.thitCa);
      expect(c('Tôm'), GroceryCategory.thitCa);
      expect(c('Sườn non'), GroceryCategory.thitCa);
    });
    test('rau củ', () {
      expect(c('Hành lá'), GroceryCategory.rauCu);
      expect(c('Khoai tây'), GroceryCategory.rauCu);
      expect(c('Rau muống'), GroceryCategory.rauCu);
      expect(c('Gừng'), GroceryCategory.rauCu);
    });
    test('đồ khô gia vị', () {
      expect(c('Nước mắm'), GroceryCategory.kho);
      expect(c('Muối'), GroceryCategory.kho);
      expect(c('Gạo tẻ'), GroceryCategory.kho);
      expect(c('Bún tươi'), GroceryCategory.kho);
    });
    test('sữa đông lạnh', () {
      expect(c('Sữa tươi'), GroceryCategory.suaDongLanh);
      expect(c('Phô mai'), GroceryCategory.suaDongLanh);
    });
  });

  group('categorizeIngredient: ranh giới và ca lỗi', () {
    test('khớp theo từ, không khớp giữa từ', () {
      // "cam" (rau củ) nằm trong "camera" nhưng không phải một từ riêng.
      expect(c('camera'), GroceryCategory.khac);
      expect(c('xyz lạ'), GroceryCategory.khac);
    });
    test('chuỗi rỗng / chỉ khoảng trắng / ký tự lạ', () {
      expect(c(''), GroceryCategory.khac);
      expect(c('   '), GroceryCategory.khac);
      expect(c('!!!'), GroceryCategory.khac);
    });
    test('không phân biệt hoa thường, có/không dấu, dư khoảng trắng', () {
      expect(c('  CÀ   CHUA '), GroceryCategory.rauCu);
      expect(c('ca chua'), GroceryCategory.rauCu);
    });
    test('cụm dài thắng cụm ngắn trong cùng tên', () {
      expect(c('Thịt bò xào hành'), GroceryCategory.thitCa);
      expect(c('Cà chua nhồi thịt'), GroceryCategory.rauCu);
    });
  });

  test('fromCode: mã lạ -> khác', () {
    expect(GroceryCategory.fromCode('thit_ca'), GroceryCategory.thitCa);
    expect(GroceryCategory.fromCode('???'), GroceryCategory.khac);
    expect(GroceryCategory.fromCode(null), GroceryCategory.khac);
  });

  test('có dấu thì không nhầm từ trùng chữ khi bỏ dấu', () {
    expect(categorizeIngredient('Bơ'), GroceryCategory.rauCu);
    expect(categorizeIngredient('Thịt bò'), GroceryCategory.thitCa);
    expect(categorizeIngredient('Bơ lạt'), GroceryCategory.suaDongLanh);
    expect(categorizeIngredient('Gia vị lẩu'), GroceryCategory.kho);
    expect(categorizeIngredient('Giá đỗ'), GroceryCategory.rauCu);
    expect(categorizeIngredient('Khổ qua'), GroceryCategory.rauCu);
    expect(categorizeIngredient('Dứa'), GroceryCategory.rauCu);
    expect(categorizeIngredient('Bạc hà (dọc mùng)'), GroceryCategory.rauCu);
    expect(categorizeIngredient('Nấm mèo'), GroceryCategory.kho);
    expect(categorizeIngredient('Nấm rơm'), GroceryCategory.rauCu);
  });

  test('chuỗi dấu rời (NFD) vẫn phân nhóm được', () {
    // "Cá" dạng NFD: 'Ca' + dấu sắc rời.
    expect(categorizeIngredient('Cá lóc'), GroceryCategory.thitCa);
  });
}
