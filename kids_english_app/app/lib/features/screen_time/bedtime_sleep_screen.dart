import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/fit_content.dart';
import '../../data/languages.dart';
import 'screen_time_controller.dart';

class BedtimeSleepScreen extends ConsumerStatefulWidget {
  const BedtimeSleepScreen({super.key});

  @override
  ConsumerState<BedtimeSleepScreen> createState() => _BedtimeSleepScreenState();
}

class _BedtimeSleepScreenState extends ConsumerState<BedtimeSleepScreen> {
  late final LanguageConfig _lang = ref.read(activeLanguageConfigProvider);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final p = _lang.prompts;
      ref
          .read(audioProvider)
          .instruction(
            p.instructionPath('time_up_sleep.mp3'),
            p.sleepSpeech,
            viPath: 'audio/vi/time_up_vi.mp3',
            viText: p.sleepSpeechVi,
          );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1E293B), // Màu xanh tím đêm dịu mắt
      body: SafeArea(
        child: FitContent(
          // Màn thấp: thu nhỏ cả cụm cho vừa, nút "Chơi thêm" của phụ huynh luôn hiện.
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Trăng sao và Momo ngủ
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('🌙', style: TextStyle(fontSize: 70))
                      .animate(onPlay: (c) => c.repeat(reverse: true))
                      .scale(begin: const Offset(1, 1), end: const Offset(1.1, 1.1), duration: 2.seconds),
                  const SizedBox(width: 16),
                  const Text(
                    '🐵💤',
                    style: TextStyle(fontSize: 90),
                  ).animate(onPlay: (c) => c.repeat(reverse: true)).moveY(begin: 0, end: -10, duration: 1500.ms),
                ],
              ),
              const SizedBox(height: 24),
              Text(
                _lang.prompts.sleepTitle,
                style: TextStyle(
                  fontSize: 44,
                  fontWeight: FontWeight.w900,
                  color: const Color(0xFFFFD23F),
                  locale: _lang.locale,
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Text(
                  _lang.prompts.sleepBody,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    color: Colors.white70,
                    height: 1.4,
                    locale: _lang.locale,
                  ),
                ),
              ),
              const SizedBox(height: 36),
              // Nút phụ huynh mở khóa thêm giờ nếu cần
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white70,
                  side: const BorderSide(color: Colors.white38),
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                ),
                onPressed: () async {
                  await ref.read(screenTimeProvider.notifier).grantMoreTime(60);
                  if (context.mounted) context.go('/home');
                },
                icon: const Icon(Icons.lock_open_rounded, size: 20),
                label: const Text("Chơi thêm 60 phút", style: TextStyle(fontSize: 18)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
