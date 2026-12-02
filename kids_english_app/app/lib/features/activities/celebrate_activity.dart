import 'package:confetti/confetti.dart';
import 'package:flutter/material.dart';

import '../../core/fit_content.dart';

import 'package:flutter_animate/flutter_animate.dart';

import '../../core/media.dart';
import '../../data/languages.dart';

/// Loại lời chúc: hết bài học (có file giọng đọc hướng dẫn) hoặc hết phiên ôn tập (đọc bằng TTS).
enum CelebrateKind { lesson, review }

class CelebrateActivity extends StatefulWidget {
  const CelebrateActivity({
    super.key,
    required this.stickerPath,
    required this.baseDir,
    required this.onFinished,
    required this.playAudio,
    this.kind = CelebrateKind.lesson,
    this.lang = kEnglish,
  });

  final String? stickerPath;
  final String? baseDir;
  final VoidCallback onFinished;
  final void Function(String? path, String text, {String? viText}) playAudio;
  final CelebrateKind kind;

  /// Ngôn ngữ đang học: lời chúc, giọng đọc và locale vẽ chữ.
  final LanguageConfig lang;

  LanguagePrompts get _p => lang.prompts;
  String get _title => kind == CelebrateKind.review ? _p.reviewCelebrateTitle : _p.celebrateTitle;
  String get _speech => kind == CelebrateKind.review ? _p.reviewCelebrateSpeech : _p.celebrateSpeech;
  String get _speechVi => kind == CelebrateKind.review ? _p.reviewCelebrateSpeechVi : _p.celebrateSpeechVi;
  String? get _speechAudioPath => kind == CelebrateKind.review ? null : _p.instructionPath('celebrate_sticker.mp3');

  @override
  State<CelebrateActivity> createState() => _CelebrateActivityState();
}

class _CelebrateActivityState extends State<CelebrateActivity> {
  late ConfettiController _confetti;

  @override
  void initState() {
    super.initState();
    _confetti = ConfettiController(duration: const Duration(seconds: 3));
    _confetti.play();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.playAudio(widget._speechAudioPath, widget._speech, viText: widget._speechVi);
    });
  }

  @override
  void dispose() {
    _confetti.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Align(
          alignment: Alignment.topCenter,
          child: ConfettiWidget(
            confettiController: _confetti,
            blastDirectionality: BlastDirectionality.explosive,
            shouldLoop: false,
            colors: const [Color(0xFFFF9F1C), Color(0xFF2EC4B6), Color(0xFFFF6B9A), Color(0xFFFFD23F)],
          ),
        ),
        FitContent(
          // Sticker và lời chúc nằm cạnh nhau: dàn trang rộng rồi thu nhỏ cho vừa màn nhỏ.
          designWidth: 760,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 24),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (widget.stickerPath != null) ...[
                  Container(
                    width: 140,
                    height: 140,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 14)],
                      border: Border.all(color: const Color(0xFFFFD23F), width: 5),
                    ),
                    child: MediaImage(widget.stickerPath!, baseDir: widget.baseDir, label: widget._p.stickerLabel),
                  ).animate().rotate(duration: 800.ms, curve: Curves.easeOutBack),
                  const SizedBox(width: 48),
                ],
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      '🌟🌟🌟',
                      style: TextStyle(fontSize: 36),
                    ).animate().scale(duration: 500.ms, curve: Curves.elasticOut),
                    const SizedBox(height: 6),
                    Text(
                      widget._title,
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        color: const Color(0xFF3D2C2E),
                        locale: widget.lang.locale,
                      ),
                    ),
                    const SizedBox(height: 14),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFFF9F1C),
                        padding: const EdgeInsets.symmetric(horizontal: 44, vertical: 14),
                      ),
                      onPressed: widget.onFinished,
                      child: Text(
                        widget._p.finishButton,
                        style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, locale: widget.lang.locale),
                      ),
                    ).animate().scale(delay: 500.ms),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
