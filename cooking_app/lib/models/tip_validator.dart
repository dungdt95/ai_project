import 'tip.dart';

/// Nội dung mẹo bếp sai định dạng; [message] là tiếng Việt.
class TipFormatException implements Exception {
  const TipFormatException(this.path, this.message);

  final String path;
  final String message;

  @override
  String toString() => 'Nội dung mẹo bếp không hợp lệ ($path): $message';
}

/// Kiểm tra + chuẩn hoá JSON `tips_vi.json` (PLAN_PHASE3 §2.4). Thuần.
class TipContentValidator {
  const TipContentValidator._();

  static const int minTips = 40;
  static const int minTipsPerCategory = 6;
  static const int minSubstitutes = 30;

  static TipContent parse(Object? json) {
    if (json is! Map) {
      throw const TipFormatException(
        'tips',
        'File mẹo bếp không đúng định dạng.',
      );
    }
    final version = json['contentVersion'];
    if (version is! int) {
      throw const TipFormatException(
        'contentVersion',
        'Thiếu số phiên bản nội dung.',
      );
    }
    final ids = <String>{};

    final tips = <Tip>[];
    final rawTips = _list(json['tips'], 'tips');
    for (var i = 0; i < rawTips.length; i++) {
      final p = 'tips[$i]';
      final m = _map(rawTips[i], p);
      final id = _id(m, p, ids);
      _type(m, p, 'tip');
      final category = TipCategory.parse(m['category']);
      if (category == null) {
        throw TipFormatException(
          '$p.category',
          'Nhóm mẹo "${m['category']}" không hợp lệ.',
        );
      }
      tips.add(
        Tip(
          id: id,
          category: category,
          question: _text(m['question'], '$p.question'),
          answer: _text(m['answer'], '$p.answer'),
          keywords: _keywords(m['keywords'], p),
        ),
      );
    }

    final subs = <Substitute>[];
    final rawSubs = _list(json['substitutes'], 'substitutes');
    for (var i = 0; i < rawSubs.length; i++) {
      final p = 'substitutes[$i]';
      final m = _map(rawSubs[i], p);
      final id = _id(m, p, ids);
      _type(m, p, 'substitute');
      final rawOptions = _list(m['options'], '$p.options');
      if (rawOptions.isEmpty) {
        throw TipFormatException(
          '$p.options',
          'Mục thay thế "$id" phải có ít nhất một lựa chọn.',
        );
      }
      final options = <SubstituteOption>[];
      for (var o = 0; o < rawOptions.length; o++) {
        final op = '$p.options[$o]';
        final om = _map(rawOptions[o], op);
        options.add(
          SubstituteOption(
            name: _text(om['name'], '$op.name'),
            ratio: _text(om['ratio'], '$op.ratio'),
            note: _text(om['note'], '$op.note'),
          ),
        );
      }
      subs.add(
        Substitute(
          id: id,
          ingredient: _text(m['ingredient'], '$p.ingredient'),
          options: options,
          keywords: _keywords(m['keywords'], p),
        ),
      );
    }

    if (tips.isEmpty && subs.isEmpty) {
      throw const TipFormatException('tips', 'Chưa có mẹo nào.');
    }
    return TipContent(
      contentVersion: version,
      tips: List.unmodifiable(tips),
      substitutes: List.unmodifiable(subs),
    );
  }

  static String _id(Map<String, Object?> m, String p, Set<String> seen) {
    final id = _text(m['id'], '$p.id');
    if (!seen.add(id)) {
      throw TipFormatException('$p.id', 'Mã "$id" bị trùng.');
    }
    return id;
  }

  static void _type(Map<String, Object?> m, String p, String expected) {
    final t = m['type'];
    if (t != expected) {
      throw TipFormatException('$p.type', 'Loại phải là "$expected".');
    }
  }

  static List<String> _keywords(Object? v, String p) {
    final list = _list(v, '$p.keywords');
    if (list.isEmpty) {
      throw TipFormatException('$p.keywords', 'Cần ít nhất một từ khoá.');
    }
    return [
      for (var i = 0; i < list.length; i++) _text(list[i], '$p.keywords[$i]'),
    ];
  }

  static List<Object?> _list(Object? v, String path) {
    if (v is! List) {
      throw TipFormatException(path, 'Phải là một danh sách.');
    }
    return v;
  }

  static Map<String, Object?> _map(Object? v, String path) {
    if (v is! Map) throw TipFormatException(path, 'Phải là một đối tượng.');
    return v.cast<String, Object?>();
  }

  static String _text(Object? v, String path) {
    if (v is! String || v.trim().isEmpty) {
      throw TipFormatException(path, 'Thiếu hoặc rỗng.');
    }
    return v.trim();
  }
}
