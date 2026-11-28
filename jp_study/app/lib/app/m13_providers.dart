import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jpack_core/jpack_core.dart' show stableSeed;

import '../data/chat/coach_service.dart';
import '../data/commute/commute_player.dart' show CommutePlayerStop;
import '../data/chat/japanese_speech.dart';
import '../data/commute/tts_service.dart';
import 'm11_providers.dart' show commutePlayerProvider;
import 'm12_providers.dart';
import 'providers.dart';
import 'study_providers.dart';

// Provider của M13: Sentence Coach và đọc tiếng Nhật.

/// Chọn mục cho Sentence Coach. Thẻ ngẫu nhiên tất định theo ngày (DEV_RULES §8.6); test override bằng `Random(seed)`.
final coachPickerProvider = Provider<CoachPicker>((ref) {
  final day = ref.watch(appEnvProvider).clock.now().toUtc().toIso8601String().substring(0, 10);
  return CoachPicker(
    review: ref.watch(reviewServiceProvider),
    content: ref.watch(contentRepositoryProvider),
    progress: ref.watch(progressDbProvider),
    random: Random(stableSeed('coach:$day')),
  );
});

final coachServiceProvider = Provider<CoachService>(
  (ref) => CoachService(repo: ref.watch(chatRepositoryProvider), picker: ref.watch(coachPickerProvider)),
);

/// Giọng đọc của chat (riêng với engine của Nghe rảnh tay). Test override bằng bản giả.
final speechTtsProvider = Provider<TtsService>((ref) {
  final s = FlutterTtsService();
  ref.onDispose(() => s.dispose().ignore());
  return s;
});

/// Máy có giọng `ja-JP` không; không có → ẩn nút loa.
final japaneseTtsAvailableProvider = FutureProvider<bool>(
  (ref) => ref.watch(speechTtsProvider).isLanguageAvailable(ttsLangJapanese),
);

/// Tin nhắn (id) đang được đọc to; `null` = không đọc. Rời màn chat thì dừng.
class ChatSpeech extends Notifier<int?> {
  @override
  int? build() {
    final tts = ref.read(speechTtsProvider);
    ref.onDispose(() => tts.stop().ignore());
    return null;
  }

  /// Bấm loa: đang đọc chính tin này → dừng; ngược lại dừng Nghe rảnh tay/tin khác rồi đọc phần tiếng Nhật.
  Future<void> toggle(int id, String message) async {
    final tts = ref.read(speechTtsProvider);
    if (state == id) {
      state = null;
      await tts.stop();
      return;
    }
    final jp = japaneseSpeechText(message);
    if (jp.isEmpty) return;
    if (state != null) await tts.stop();
    // Một nguồn tiếng tại một thời điểm: dừng Nghe rảnh tay (như audio gói).
    ref.read(commutePlayerProvider).stopIfActive().ignore();
    state = id;
    try {
      await tts.speak(jp, lang: ttsLangJapanese);
    } on Object {
      // Lỗi engine: coi như đọc xong.
    } finally {
      if (ref.mounted && state == id) state = null;
    }
  }
}

final chatSpeechProvider = NotifierProvider.autoDispose<ChatSpeech, int?>(ChatSpeech.new);
