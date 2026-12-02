import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../core/fit_content.dart';
import '../../data/languages.dart';
import '../../data/models.dart';

class WarmupActivity extends StatefulWidget {
  const WarmupActivity({
    super.key,
    required this.lesson,
    required this.onFinished,
    required this.playAudio,
    this.lang = kEnglish,
  });

  final Lesson lesson;
  final VoidCallback onFinished;
  final void Function(String? path, String text, {String? viText}) playAudio;

  /// Ngôn ngữ đang học (chốt một lần khi mở hoạt động).
  final LanguageConfig lang;

  @override
  State<WarmupActivity> createState() => _WarmupActivityState();
}

class _WarmupActivityState extends State<WarmupActivity> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final p = widget.lang.prompts;
      widget.playAudio(p.instructionPath('warmup_start.mp3'), p.warmupSpeech, viText: p.warmupSpeechVi);
    });
  }

  @override
  Widget build(BuildContext context) {
    // Màn hình thấp (điện thoại nhỏ để ngang): thu nhỏ cả cụm Momo + tiêu đề + nút cho vừa khung,
    // để nút "I'm Ready!" luôn nhìn thấy và bấm được. Màn hình đủ lớn thì giữ nguyên kích thước.
    return FitContent(child: _content());
  }

  Widget _content() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('🐵', style: TextStyle(fontSize: 100))
              .animate(onPlay: (c) => c.repeat(reverse: true))
              .scale(
                begin: const Offset(1, 1),
                end: const Offset(1.15, 1.15),
                duration: 800.ms,
                curve: Curves.easeInOut,
              )
              .shake(hz: 2, curve: Curves.easeInOut),
          const SizedBox(height: 16),
          Text(
            widget.lang.prompts.warmupTitle,
            style: TextStyle(
              fontSize: 36,
              fontWeight: FontWeight.w900,
              color: const Color(0xFF3D2C2E),
              locale: widget.lang.locale,
            ),
          ).animate().fadeIn(duration: 400.ms).slideY(begin: 0.2, end: 0),
          const SizedBox(height: 24),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFFF9F1C),
              padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 20),
            ),
            onPressed: widget.onFinished,
            icon: const Icon(Icons.play_arrow_rounded, size: 40),
            label: Text(widget.lang.prompts.readyButton, style: TextStyle(fontSize: 28, locale: widget.lang.locale)),
          ).animate(delay: 500.ms).scale(curve: Curves.elasticOut),
        ],
      ),
    );
  }
}
