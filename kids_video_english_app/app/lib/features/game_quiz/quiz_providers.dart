import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/audio_service.dart';

/// Dịch vụ âm thanh dùng chung; test override bằng bản giả.
final audioServiceProvider = Provider<AudioService>((ref) {
  final service = JustAudioService();
  ref.onDispose(service.dispose);
  return service;
});

/// Nguồn ngẫu nhiên của phiên chơi; test override bằng `Random(seed)`.
final quizRandomProvider = Provider<Random>((ref) => Random());
