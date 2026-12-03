// Mẹo bếp & thay thế nguyên liệu (PLAN_PHASE3 §2.3). Thuần Dart, không import Flutter.

import '../core/utils/vn_text.dart';

enum TipCategory {
  soChe('so_che', 'Sơ chế'),
  choMua('chon_mua', 'Chọn mua'),
  nauNuong('nau_nuong', 'Nấu nướng'),
  baoQuan('bao_quan', 'Bảo quản'),
  cuuBep('cuu_bep', 'Cứu bếp');

  const TipCategory(this.code, this.label);

  final String code;
  final String label;

  static TipCategory? parse(Object? v) {
    if (v is! String) return null;
    for (final c in TipCategory.values) {
      if (c.code == v) return c;
    }
    return null;
  }
}

/// Một mục trong thư viện mẹo: mẹo hoặc nguyên liệu thay thế.
sealed class TipEntry {
  const TipEntry({required this.id, required this.keywords});

  final String id;
  final List<String> keywords;

  /// Tiêu đề hiển thị trong danh sách.
  String get title;

  /// Toàn bộ chữ để tìm kiếm (đã chuẩn hoá bỏ dấu).
  String get searchBody;
}

class Tip extends TipEntry {
  const Tip({
    required super.id,
    required super.keywords,
    required this.category,
    required this.question,
    required this.answer,
  });

  final TipCategory category;
  final String question;
  final String answer;

  @override
  String get title => question;

  @override
  String get searchBody => normalizeSearch(answer);
}

class SubstituteOption {
  const SubstituteOption({
    required this.name,
    required this.ratio,
    required this.note,
  });

  final String name;
  final String ratio;
  final String note;
}

class Substitute extends TipEntry {
  const Substitute({
    required super.id,
    required super.keywords,
    required this.ingredient,
    required this.options,
  });

  final String ingredient;
  final List<SubstituteOption> options;

  @override
  String get title => 'Thay thế $ingredient';

  @override
  String get searchBody =>
      normalizeSearch(options.map((o) => '${o.name} ${o.note}').join(' '));

  /// Tên chính + từng tên trong ngoặc, giữ dấu, chữ thường: "Me (nước me)" ->
  /// ["me", "nước me"].
  List<String> get rawNames {
    final m = RegExp(r'^(.*?)\s*\((.*)\)\s*$').firstMatch(ingredient);
    final names = m == null ? [ingredient] : [m.group(1)!, m.group(2)!];
    return [
      for (final n in names)
        if (n.trim().isNotEmpty) n.trim().toLowerCase(),
    ];
  }

  /// Như [rawNames] nhưng đã bỏ dấu, dùng để khớp với công thức.
  List<String> get matchNames => [for (final n in rawNames) normalizeSearch(n)];
}

/// Nhóm lọc ở màn Mẹo bếp.
enum TipFilter {
  all('Tất cả'),
  soChe('Sơ chế'),
  choMua('Chọn mua'),
  nauNuong('Nấu nướng'),
  baoQuan('Bảo quản'),
  cuuBep('Cứu bếp'),
  substitute('Thay thế nguyên liệu');

  const TipFilter(this.label);

  final String label;

  bool accepts(TipEntry e) => switch (this) {
    TipFilter.all => true,
    TipFilter.substitute => e is Substitute,
    TipFilter.soChe => e is Tip && e.category == TipCategory.soChe,
    TipFilter.choMua => e is Tip && e.category == TipCategory.choMua,
    TipFilter.nauNuong => e is Tip && e.category == TipCategory.nauNuong,
    TipFilter.baoQuan => e is Tip && e.category == TipCategory.baoQuan,
    TipFilter.cuuBep => e is Tip && e.category == TipCategory.cuuBep,
  };
}

class TipContent {
  const TipContent({
    required this.contentVersion,
    required this.tips,
    required this.substitutes,
  });

  final int contentVersion;
  final List<Tip> tips;
  final List<Substitute> substitutes;

  List<TipEntry> get all => [...tips, ...substitutes];

  TipEntry? entryById(String id) {
    for (final e in all) {
      if (e.id == id) return e;
    }
    return null;
  }

  Tip? tipById(String id) {
    final e = entryById(id);
    return e is Tip ? e : null;
  }

  int countOf(TipCategory c) => tips.where((t) => t.category == c).length;

  /// Tìm không dấu theo `question/answer/ingredient/keywords`: mọi từ của
  /// [query] phải xuất hiện ở đâu đó trong mục. Tiêu đề > từ khoá > nội dung.
  /// Truy vấn rỗng trả toàn bộ mục thuộc [filter] theo thứ tự trong file.
  List<TipEntry> search(String query, {TipFilter filter = TipFilter.all}) {
    final tokens = normalizeSearch(query)
        .split(' ')
        .where((t) => t.isNotEmpty)
        .toList();
    final pool = all.where(filter.accepts).toList();
    if (tokens.isEmpty) return pool;
    final scored = <(TipEntry, int)>[];
    for (final e in pool) {
      final title = normalizeSearch(e is Substitute ? e.ingredient : e.title);
      final kw = normalizeSearch(e.keywords.join(' '));
      final body = e.searchBody;
      var score = 0;
      var ok = true;
      for (final t in tokens) {
        if (title.contains(t)) {
          score += 4;
        } else if (kw.contains(t)) {
          score += 2;
        } else if (body.contains(t)) {
          score += 1;
        } else {
          ok = false;
          break;
        }
      }
      if (ok) scored.add((e, score));
    }
    // sort ổn định: cùng điểm giữ thứ tự trong file.
    final indexed = [for (var i = 0; i < scored.length; i++) (scored[i], i)];
    indexed.sort((a, b) {
      final c = b.$1.$2.compareTo(a.$1.$2);
      return c != 0 ? c : a.$2.compareTo(b.$2);
    });
    return [for (final x in indexed) x.$1.$1];
  }

  /// Mục thay thế cho nguyên liệu [ingredientName] của một công thức: khớp theo
  /// cụm từ nguyên vẹn, lấy cụm dài nhất. Tên có dấu thì so khớp CÓ dấu (để
  /// "mè" không nhầm với "me", "bò" với "bơ"); tên gõ không dấu thì so khớp
  /// không dấu.
  Substitute? substituteFor(String ingredientName) {
    final lower = ingredientName.toLowerCase();
    final plain = normalizeSearch(ingredientName);
    final accented = plain != lower.replaceAll(RegExp(r'\s+'), ' ').trim();
    final words = _words(accented ? lower : plain);
    Substitute? best;
    var bestLen = 0;
    for (final s in substitutes) {
      for (final name in accented ? s.rawNames : s.matchNames) {
        final phrase = _words(name);
        if (phrase.length > bestLen && _containsPhrase(words, phrase)) {
          best = s;
          bestLen = phrase.length;
        }
      }
    }
    return best;
  }

  static List<String> _words(String text) => [
    for (final w in text.split(RegExp(r'[\s,;/()]+')))
      if (w.isNotEmpty) w,
  ];

  static bool _containsPhrase(List<String> words, List<String> phrase) {
    if (phrase.isEmpty || phrase.length > words.length) return false;
    for (var i = 0; i + phrase.length <= words.length; i++) {
      var match = true;
      for (var j = 0; j < phrase.length; j++) {
        if (words[i + j] != phrase[j]) {
          match = false;
          break;
        }
      }
      if (match) return true;
    }
    return false;
  }
}
