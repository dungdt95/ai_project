import 'dart:convert';

/// Số ký tự tối đa gửi cho AI từ một trang web / đoạn dán (PLAN_PHASE2 §5.1).
const int maxImportChars = 20000;

final RegExp _comment = RegExp(r'<!--[\s\S]*?(?:-->|$)');
final RegExp _entity = RegExp(r'&(#x[0-9a-fA-F]+|#[0-9]+|[a-zA-Z]+);');

/// Các thẻ bỏ cả nội dung bên trong. Thẻ chưa đóng thì bỏ tới hết chuỗi.
final List<RegExp> _dropBlocks = [
  for (final tag in const [
    'script',
    'style',
    'nav',
    'footer',
    'noscript',
    'svg',
    'template',
    'iframe',
  ])
    RegExp('<$tag\\b[^>]*>[\\s\\S]*?(?:</$tag\\s*>|\$)', caseSensitive: false),
];

final RegExp _lineBreakTags = RegExp(
  r'</?(?:p|div|br|li|ul|ol|h[1-6]|tr|table|section|article|header|main|aside|blockquote|dd|dt|figure)\b[^>]*>',
  caseSensitive: false,
);
final RegExp _listItem = RegExp(r'<li\b[^>]*>', caseSensitive: false);
final RegExp _anyTag = RegExp(r'<[^>]*>');

const Map<String, String> _namedEntities = {
  'amp': '&',
  'lt': '<',
  'gt': '>',
  'quot': '"',
  'apos': "'",
  'nbsp': ' ',
  'ndash': '–',
  'mdash': '—',
  'hellip': '…',
  'deg': '°',
  'frac12': '½',
  'frac14': '¼',
  'frac34': '¾',
};

/// HTML → chữ thường đọc được: bỏ script/style/nav/footer, giữ xuống dòng theo
/// khối, giải mã ký tự đặc biệt, cắt còn [maxChars] ký tự. Thuần, không phụ thuộc UI.
String htmlToText(String html, {int maxChars = maxImportChars}) {
  var s = html.replaceAll(_comment, ' ');
  for (final re in _dropBlocks) {
    s = s.replaceAll(re, ' ');
  }
  s = s.replaceAllMapped(
    _listItem,
    (_) => '\n- ',
  ); // gạch đầu dòng cho danh sách nguyên liệu
  s = s.replaceAll(_lineBreakTags, '\n');
  s = s.replaceAll(_anyTag, ' ');
  s = _decodeEntities(s);
  final lines = <String>[];
  for (final raw in s.split('\n')) {
    final line = raw.replaceAll(RegExp(r'[ \t\r ]+'), ' ').trim();
    if (line.isEmpty || line == '-') continue;
    lines.add(line);
  }
  final text = lines.join('\n').trim();
  return text.length <= maxChars
      ? text
      : text.substring(0, maxChars).trimRight();
}

String _decodeEntities(String s) => s.replaceAllMapped(_entity, (m) {
  final body = m.group(1) ?? '';
  if (body.startsWith('#')) {
    final isHex = body.length > 1 && (body[1] == 'x' || body[1] == 'X');
    final code = int.tryParse(
      body.substring(isHex ? 2 : 1),
      radix: isHex ? 16 : 10,
    );
    if (code == null || code <= 0 || code > 0x10FFFF) return ' ';
    if (code >= 0xD800 && code <= 0xDFFF) return ' ';
    return String.fromCharCode(code);
  }
  return _namedEntities[body] ?? m.group(0) ?? '';
});

final RegExp _ldJson = RegExp(
  r'<script\b[^>]*type\s*=\s*["\x27]?application/ld\+json["\x27]?[^>]*>([\s\S]*?)</script\s*>',
  caseSensitive: false,
);

/// Các trường của schema.org/Recipe đủ để AI dựng công thức (bỏ ảnh, đánh giá…).
const List<String> _recipeKeys = [
  'name',
  'description',
  'recipeYield',
  'prepTime',
  'cookTime',
  'totalTime',
  'recipeCategory',
  'recipeCuisine',
  'recipeIngredient',
  'recipeInstructions',
];

/// Tìm khối JSON-LD `"@type": "Recipe"` đầu tiên trong HTML và trả về JSON rút gọn
/// (chuỗi), hoặc null nếu không có / JSON hỏng. Hỗ trợ `@graph` và mảng lồng.
String? extractRecipeJsonLd(String html, {int maxChars = maxImportChars}) {
  for (final m in _ldJson.allMatches(html)) {
    final Object? data;
    try {
      data = jsonDecode((m.group(1) ?? '').trim());
    } on FormatException {
      continue;
    }
    final recipe = _findRecipe(data, 0);
    if (recipe == null) continue;
    final slim = <String, Object?>{
      for (final k in _recipeKeys)
        if (recipe[k] != null) k: recipe[k],
    };
    if (slim.isEmpty) continue;
    final text = jsonEncode(slim);
    return text.length <= maxChars ? text : text.substring(0, maxChars);
  }
  return null;
}

Map<String, Object?>? _findRecipe(Object? node, int depth) {
  if (depth > 6) return null;
  if (node is List) {
    for (final e in node) {
      final r = _findRecipe(e, depth + 1);
      if (r != null) return r;
    }
    return null;
  }
  if (node is! Map) return null;
  final type = node['@type'];
  final isRecipe =
      type == 'Recipe' || (type is List && type.contains('Recipe'));
  if (isRecipe) return node.cast<String, Object?>();
  return _findRecipe(node['@graph'], depth + 1);
}
