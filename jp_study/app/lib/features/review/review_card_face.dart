import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/m7_providers.dart';
import '../../data/srs/review_mode.dart';
import '../../data/srs/review_service.dart';
import 'modes/cloze_mode.dart';
import 'modes/flip_mode.dart';
import 'modes/listen_mode.dart';
import 'modes/typing_mode.dart';

/// Nội dung một thẻ ôn: chọn chế độ hỏi theo [cardPlanProvider] (M7) rồi hiện mặt trước/mặt sau tuỳ [revealed].
/// Thiếu dữ liệu cho chế độ nào thì lùi về lật thẻ ([FlipModeFace]).
class ReviewCardFace extends ConsumerWidget {
  const ReviewCardFace({super.key, required this.entry, required this.revealed, this.onTypingChecked});

  final ReviewEntry entry;
  final bool revealed;

  /// Chế độ gõ kana: báo kết quả kiểm tra (đúng/sai) cho màn ôn.
  final void Function(bool correct)? onTypingChecked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(cardPlanProvider((uid: entry.uid, type: entry.type, reps: entry.state.reps)));
    if (plan == null) return FlipModeFace(entry: entry, revealed: revealed);
    switch (plan.mode) {
      case ReviewMode.cloze:
        return ClozeModeFace(entry: entry, revealed: revealed, plan: plan);
      case ReviewMode.listen:
        return ListenModeFace(entry: entry, revealed: revealed, plan: plan);
      case ReviewMode.typing:
        return TypingModeFace(entry: entry, revealed: revealed, onChecked: onTypingChecked ?? (_) {});
      case ReviewMode.flip:
        return FlipModeFace(entry: entry, revealed: revealed);
    }
  }
}
