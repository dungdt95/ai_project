import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/m11_providers.dart';
import '../../app/m6_providers.dart';

/// Kiểm tra huy hiệu sau một phiên ôn / lượt thi / trò chơi (M11.3). Mở khoá mới thì phát âm `sessionDone`
/// và hiện SnackBar. Huy hiệu là phần phụ nên mọi lỗi đều bị bỏ qua, không làm hỏng luồng học.
/// Gọi khi widget còn mounted; phần sau `await` chỉ dùng các đối tượng đã lấy trước đó.
Future<void> checkAchievements(WidgetRef ref, BuildContext context) async {
  final service = ref.read(achievementServiceProvider);
  final feedback = ref.read(feedbackServiceProvider);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final container = ProviderScope.containerOf(context);
  try {
    final fresh = await service.checkAndUnlock();
    if (fresh.isEmpty) return;
    feedback.sessionDone();
    container.invalidate(achievementStatusesProvider);
    final names = fresh.map((d) => d.title).join(', ');
    messenger?.showSnackBar(
      SnackBar(
        key: const ValueKey('achievement_snack'),
        content: Text(fresh.length == 1 ? 'Huy hiệu mới: $names' : 'Huy hiệu mới (${fresh.length}): $names'),
      ),
    );
  } on Object {
    // Bỏ qua: sẽ kiểm lại ở lần sau.
  }
}
