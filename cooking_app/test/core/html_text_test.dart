import 'dart:convert';

import 'package:cooking_app/core/utils/html_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('htmlToText', () {
    test('bỏ script / style / nav / footer cùng nội dung bên trong', () {
      const html = '''
<html><head><style>.a{color:red}</style><script>var x = "SCRIPT_RAC";</script></head>
<body><nav><a href="/">TRANG_CHU_NAV</a></nav>
<h1>Thịt kho trứng</h1><p>Kho 30 phút.</p>
<footer>BAN_QUYEN_FOOTER</footer></body></html>''';
      final t = htmlToText(html);
      expect(t, contains('Thịt kho trứng'));
      expect(t, contains('Kho 30 phút.'));
      expect(t, isNot(contains('SCRIPT_RAC')));
      expect(t, isNot(contains('color:red')));
      expect(t, isNot(contains('TRANG_CHU_NAV')));
      expect(t, isNot(contains('BAN_QUYEN_FOOTER')));
    });

    test('giữ xuống dòng theo khối và gạch đầu dòng cho danh sách', () {
      final t = htmlToText(
        '<h2>Nguyên liệu</h2><ul><li>500g thịt</li><li>4 quả trứng</li></ul>'
        '<p>Bước 1<br>Luộc trứng</p>',
      );
      expect(t.split('\n'), [
        'Nguyên liệu',
        '- 500g thịt',
        '- 4 quả trứng',
        'Bước 1',
        'Luộc trứng',
      ]);
    });

    test('giải mã ký tự đặc biệt: tên, số thập phân, thập lục phân', () {
      expect(
        htmlToText(
          '<p>Tom &amp; cua &lt;ngon&gt; &quot;lắm&quot; &#233; &#x1F600;&nbsp;hết</p>',
        ),
        'Tom & cua <ngon> "lắm" é 😀 hết',
      );
    });

    test('thực thể lạ hoặc mã sai không làm hỏng', () {
      expect(
        htmlToText('<p>a &unknown; b &#99999999; c</p>'),
        'a &unknown; b c',
      );
    });

    test('script chưa đóng: bỏ tới hết chuỗi, không rò chữ', () {
      final t = htmlToText('<p>Món ngon</p><script>alert("RO_RI")');
      expect(t, 'Món ngon');
    });

    test('bỏ chú thích HTML và gộp khoảng trắng', () {
      expect(
        htmlToText('<!-- ghi chú ẩn --><p>  Nhiều    khoảng \t trắng </p>'),
        'Nhiều khoảng trắng',
      );
    });

    test('rỗng / chỉ thẻ → chuỗi rỗng', () {
      expect(htmlToText(''), '');
      expect(htmlToText('<div><span></span></div><script>x</script>'), '');
    });

    test('cắt đúng giới hạn ký tự', () {
      final long = '<p>${'a' * 30000}</p>';
      expect(htmlToText(long).length, maxImportChars);
      expect(htmlToText(long, maxChars: 10), 'a' * 10);
    });
  });

  group('extractRecipeJsonLd', () {
    String page(String ld) =>
        '<html><head><script type="application/ld+json">$ld</script></head></html>';

    test('lấy Recipe trực tiếp và chỉ giữ các trường cần thiết', () {
      final out = extractRecipeJsonLd(
        page(
          jsonEncode({
            '@context': 'https://schema.org',
            '@type': 'Recipe',
            'name': 'Canh chua',
            'image': 'http://x/y.jpg',
            'aggregateRating': {'ratingValue': 5},
            'recipeIngredient': ['cá', 'dứa'],
            'recipeInstructions': [
              {'@type': 'HowToStep', 'text': 'Nấu'},
            ],
          }),
        ),
      );
      final m = jsonDecode(out!) as Map<String, dynamic>;
      expect(m['name'], 'Canh chua');
      expect(m['recipeIngredient'], ['cá', 'dứa']);
      expect(m.containsKey('image'), isFalse);
      expect(m.containsKey('aggregateRating'), isFalse);
    });

    test('tìm trong @graph và @type dạng mảng', () {
      final out = extractRecipeJsonLd(
        page(
          jsonEncode({
            '@graph': [
              {'@type': 'WebSite', 'name': 'Blog'},
              {
                '@type': ['Recipe', 'Thing'],
                'name': 'Bún riêu',
              },
            ],
          }),
        ),
      );
      expect(jsonDecode(out!)['name'], 'Bún riêu');
    });

    test('bỏ qua khối JSON hỏng và khối không phải Recipe, dùng khối hợp lệ sau đó', () {
      const html =
          '<script type="application/ld+json">{hong</script>'
          '<script type="application/ld+json">{"@type":"Article","name":"Tin"}</script>'
          '<script type="application/ld+json">{"@type":"Recipe","name":"Gà kho gừng"}</script>';
      expect(jsonDecode(extractRecipeJsonLd(html)!)['name'], 'Gà kho gừng');
    });

    test('không có JSON-LD hoặc Recipe rỗng → null', () {
      expect(extractRecipeJsonLd('<p>không có</p>'), isNull);
      expect(extractRecipeJsonLd(page('{"@type":"Recipe"}')), isNull);
      expect(extractRecipeJsonLd(page('[]')), isNull);
    });

    test('nhận thuộc tính type dùng nháy đơn và hoa thường khác', () {
      const html =
          "<SCRIPT TYPE='application/ld+json'>{\"@type\":\"Recipe\",\"name\":\"Trứng\"}</SCRIPT>";
      expect(jsonDecode(extractRecipeJsonLd(html)!)['name'], 'Trứng');
    });
  });
}
