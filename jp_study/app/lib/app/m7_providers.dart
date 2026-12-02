import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/srs/review_card_plan.dart';
import 'providers.dart';

// Provider của M7: chế độ hỏi của thẻ ôn.

/// Khoá kế hoạch thẻ: uid + loại + số lần ôn thành công (reps). Bản ghi có so sánh theo giá trị.
typedef CardPlanKey = ({String uid, String type, int reps});

/// Kế hoạch hiển thị của thẻ (chế độ + dữ liệu đi kèm); null khi nội dung còn đang tải hoặc không còn.
/// Chế độ chỉ phụ thuộc (uid, reps, cài đặt, dữ liệu gói) nên dựng lại màn hình không đổi chế độ.
final cardPlanProvider = Provider.autoDispose.family<CardPlan?, CardPlanKey>((ref, key) {
  final modes = ref.watch(settingsProvider.select((s) => s.reviewModesEnabled));
  final typing = ref.watch(settingsProvider.select((s) => s.typingModeEnabled));
  switch (key.type) {
    case 'vocab':
      final v = ref.watch(vocabProvider(key.uid)).asData?.value;
      if (v == null) return null;
      final audio = ref.read(packAudioPlayerProvider);
      return planVocab(
        v,
        uid: key.uid,
        reps: key.reps,
        modesEnabled: modes,
        typingEnabled: typing,
        audioExists: audio.exists,
      );
    case 'grammar':
      final g = ref.watch(grammarProvider(key.uid)).asData?.value;
      if (g == null) return null;
      return planGrammar(g, uid: key.uid, reps: key.reps, modesEnabled: modes);
    default:
      return CardPlan.flip;
  }
});
