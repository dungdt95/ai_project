// Logic thuần cho thao tác hàng đợi (không phụ thuộc plugin) để test được.

/// Danh sách sau thao tác và chỉ số mới của bài đang phát.
class QueueEdit<T> {
  const QueueEdit(this.list, this.currentIndex);
  final List<T> list;
  final int currentIndex;
}

/// Chỉ số của bài đang phát ([current]) sau khi chuyển phần tử [from] tới vị trí cuối [to].
int indexAfterMove(int current, int from, int to) {
  if (current == from) return to;
  if (from < current && to >= current) return current - 1;
  if (from > current && to <= current) return current + 1;
  return current;
}

/// Chuyển phần tử [from] tới chỉ số cuối cùng [to]. Trả null nếu không đổi/ngoài biên.
QueueEdit<T>? moveItem<T>(List<T> list, int current, int from, int to) {
  if (from == to || from < 0 || to < 0 || from >= list.length || to >= list.length) {
    return null;
  }
  final out = [...list];
  out.insert(to, out.removeAt(from));
  return QueueEdit(out, indexAfterMove(current, from, to));
}

/// Chèn [item] tại [index]; bài đang phát giữ nguyên, chỉ số dịch nếu chèn trước/ngay tại nó.
QueueEdit<T> insertItem<T>(List<T> list, int current, int index, T item) {
  final out = [...list]..insert(index, item);
  return QueueEdit(out, index <= current && list.isNotEmpty ? current + 1 : current);
}

enum QueueOpKind {
  /// Chèn mới tại [QueueOpPlan.to].
  insert,

  /// Bài đã có: chuyển từ [QueueOpPlan.from] tới [QueueOpPlan.to].
  move,

  /// Không làm gì (đã đúng vị trí / là bài đang phát).
  none,

  /// Từ chối vì trùng (chỉ dùng cho "Thêm vào hàng đợi").
  duplicate,
}

class QueueOpPlan {
  const QueueOpPlan(this.kind, {this.from = -1, this.to = -1});
  final QueueOpKind kind;
  final int from;
  final int to;
}

/// "Phát tiếp theo": chèn ngay sau bài đang phát, hoặc chuyển bài đã có lên đó.
/// [paths] là filePath từng bài trong hàng đợi (không cho trùng).
QueueOpPlan planPlayNext(List<String> paths, int current, String path) {
  final existing = paths.indexOf(path);
  if (existing == current && existing >= 0) return const QueueOpPlan(QueueOpKind.none);
  if (existing < 0) return QueueOpPlan(QueueOpKind.insert, to: current + 1);
  // Bài ở trước bài đang phát: sau khi gỡ, bài đang phát lùi 1 nên đích cuối là `current`.
  final to = existing > current ? current + 1 : current;
  if (to == existing) return const QueueOpPlan(QueueOpKind.none);
  return QueueOpPlan(QueueOpKind.move, from: existing, to: to);
}

/// "Thêm vào hàng đợi": thêm cuối; đã có (kể cả bài đang phát) thì báo trùng.
QueueOpPlan planAddToQueue(List<String> paths, String path) => paths.contains(path)
    ? const QueueOpPlan(QueueOpKind.duplicate)
    : QueueOpPlan(QueueOpKind.insert, to: paths.length);
