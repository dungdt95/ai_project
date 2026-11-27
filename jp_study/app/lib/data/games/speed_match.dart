import 'dart:math';

/// Một Kanji làm nguồn cho trò Ghép 60 giây: chữ + nhãn (Hán-Việt hoặc nghĩa).
class MatchCard {
  const MatchCard({required this.uid, required this.character, required this.label});

  final String uid, character, label;
}

/// Một ô trên bảng 4×3.
class MatchTile {
  const MatchTile({required this.pairUid, required this.text, required this.isKanji});

  final String pairUid, text;
  final bool isKanji;
}

enum MatchEvent { selected, deselected, matched, mismatch, ignored }

const matchPairsPerBoard = 6;

/// Nguồn hợp lệ: bỏ trùng chữ/trùng nhãn (để mỗi cặp ghép là duy nhất) và mục rỗng.
List<MatchCard> uniqueMatchPool(Iterable<MatchCard> cards) {
  final chars = <String>{}, labels = <String>{};
  return [
    for (final c in cards)
      if (c.character.trim().isNotEmpty && c.label.trim().isNotEmpty && chars.add(c.character) && labels.add(c.label))
        c,
  ];
}

/// Trạng thái trò Ghép Kanji: bảng 12 ô (6 Kanji + 6 nghĩa), ghép đúng thì ẩn cặp; hết bảng sinh bảng mới.
/// Thuần: [random] truyền vào để test lặp lại được; giờ do `TimedRound` quản, không nằm ở đây.
class SpeedMatchGame {
  SpeedMatchGame({required Iterable<MatchCard> pool, required this.random}) : _pool = uniqueMatchPool(pool) {
    if (_pool.length < matchPairsPerBoard) {
      throw ArgumentError('Cần ít nhất $matchPairsPerBoard Kanji khác nhau để chơi.');
    }
    _newBoard();
  }

  static bool canPlay(Iterable<MatchCard> pool) => uniqueMatchPool(pool).length >= matchPairsPerBoard;

  final List<MatchCard> _pool;
  final Random random;
  List<MatchTile> _tiles = const [];
  final Set<int> _matched = {};
  int? _selected;
  int _score = 0, _attempts = 0, _boards = 1;

  List<MatchTile> get tiles => _tiles;
  Set<int> get matchedTiles => Set.unmodifiable(_matched);
  int? get selected => _selected;

  /// Số cặp đã ghép đúng (điểm).
  int get score => _score;

  /// Số lần thử ghép (đúng + sai) — lưu làm `max_score`.
  int get attempts => _attempts;
  int get boards => _boards;

  void _newBoard() {
    final picked = ([..._pool]..shuffle(random)).take(matchPairsPerBoard);
    _tiles = [
      for (final c in picked) ...[
        MatchTile(pairUid: c.uid, text: c.character, isKanji: true),
        MatchTile(pairUid: c.uid, text: c.label, isKanji: false),
      ],
    ]..shuffle(random);
    _matched.clear();
    _selected = null;
  }

  /// Chạm ô [index]. Ghép đúng → ẩn cặp (hết bảng thì sinh bảng mới); sai → bỏ chọn.
  MatchEvent tap(int index) {
    if (index < 0 || index >= _tiles.length || _matched.contains(index)) return MatchEvent.ignored;
    final first = _selected;
    if (first == null) {
      _selected = index;
      return MatchEvent.selected;
    }
    if (first == index) {
      _selected = null;
      return MatchEvent.deselected;
    }
    final a = _tiles[first], b = _tiles[index];
    if (a.isKanji == b.isKanji) {
      _selected = index; // cùng loại: đổi lựa chọn, không tính là lượt thử
      return MatchEvent.selected;
    }
    _attempts++;
    _selected = null;
    if (a.pairUid != b.pairUid) return MatchEvent.mismatch;
    _score++;
    _matched
      ..add(first)
      ..add(index);
    if (_matched.length == _tiles.length) {
      _boards++;
      _newBoard();
    }
    return MatchEvent.matched;
  }
}
