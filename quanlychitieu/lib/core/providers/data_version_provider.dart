import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Tăng mỗi khi dữ liệu trong DB thay đổi. Mọi FutureProvider đọc DB đều watch provider này
/// để tự tải lại, kể cả các tab đang được IndexedStack giữ sống.
final dataVersionProvider = StateProvider<int>((ref) => 0);

/// Gọi sau mọi thao tác ghi DB. Nhận được cả [WidgetRef] và [Ref].
void bumpDataVersion(Object ref) {
  final StateController<int> controller;
  if (ref is WidgetRef) {
    controller = ref.read(dataVersionProvider.notifier);
  } else if (ref is Ref) {
    controller = ref.read(dataVersionProvider.notifier);
  } else {
    throw ArgumentError('bumpDataVersion cần WidgetRef hoặc Ref');
  }
  controller.state++;
}
