/// Trạng thái thuần của bộ flashcard: thẻ hiện tại và mặt trước/sau.
class FlashcardDeck {
  FlashcardDeck(this.count);

  final int count;
  int _index = 0;
  bool _flipped = false;

  int get index => _index;

  /// `true` = đang xem mặt sau (đọc + nghĩa + Hán-Việt).
  bool get flipped => _flipped;
  bool get hasNext => _index < count - 1;
  bool get hasPrevious => _index > 0;

  void flip() => _flipped = !_flipped;

  /// Sang thẻ kế; luôn về mặt trước. Trả `false` nếu đã ở thẻ cuối.
  bool next() {
    if (!hasNext) return false;
    _index++;
    _flipped = false;
    return true;
  }

  bool previous() {
    if (!hasPrevious) return false;
    _index--;
    _flipped = false;
    return true;
  }
}
