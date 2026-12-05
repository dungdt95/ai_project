import 'dart:async';
import 'dart:isolate';

/// Chạy [task] trong isolate với [argument] là dữ liệu thuần gửi được.
///
/// Closure được tạo ở đây chỉ bắt `task` và `argument`; nếu tạo `Isolate.run`
/// ngay trong hàm có biến khác (DB, callback, `this`) thì cả context bị gửi đi
/// và có thể ném "object is unsendable". [task] phải là hàm top-level/static.
Future<R> runIsolated<A, R>(
  FutureOr<R> Function(A argument) task,
  A argument,
) => Isolate.run(() => task(argument));
