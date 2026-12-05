import 'dart:async';

/// Chạy [fn] cho từng phần tử của [items] với tối đa [limit] việc cùng lúc,
/// kết quả giữ đúng thứ tự của [items]. [fn] nên tự bắt lỗi (trả null/giá trị
/// mặc định) vì một lỗi chưa bắt sẽ làm hỏng cả lô.
Future<List<R>> mapWithConcurrency<T, R>(
  Iterable<T> items,
  int limit,
  Future<R> Function(T item) fn,
) async {
  assert(limit > 0, 'limit phải > 0');
  final list = items.toList();
  final results = List<R?>.filled(list.length, null);
  var next = 0;

  Future<void> worker() async {
    // `next++` chạy đồng bộ giữa hai lần await nên các worker không lấy trùng việc.
    while (next < list.length) {
      final i = next++;
      results[i] = await fn(list[i]);
    }
  }

  final workers = limit < 1 ? 1 : limit;
  await Future.wait(
    List.generate(workers > list.length ? list.length : workers, (_) => worker()),
  );
  return results.cast<R>();
}
