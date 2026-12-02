import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jpack_core/jpack_core.dart';

import '../../../app/providers.dart';
import '../../../data/srs/review_mode.dart';
import '../../../data/srs/review_service.dart';
import 'card_back.dart';
import 'mode_face.dart';

/// Chế độ gõ kana (M7.3): hiện từ, người học gõ cách đọc (kana hoặc romaji — romaji đổi ngay sang hiragana khi gõ).
/// "Kiểm tra" báo kết quả lên [onChecked]; màn ôn quyết định khoá/mở nút đánh giá (sai → chỉ "Quên" + "Tôi gõ nhầm").
class TypingModeFace extends ConsumerStatefulWidget {
  const TypingModeFace({super.key, required this.entry, required this.revealed, required this.onChecked});

  final ReviewEntry entry;
  final bool revealed;
  final void Function(bool correct) onChecked;

  @override
  ConsumerState<TypingModeFace> createState() => _TypingModeFaceState();
}

class _TypingModeFaceState extends ConsumerState<TypingModeFace> {
  final _controller = TextEditingController();
  bool? _correct;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String raw) {
    final converted = romajiToHiragana(raw);
    if (converted == raw) return;
    _controller.value = TextEditingValue(
      text: converted,
      selection: TextSelection.collapsed(offset: converted.length),
    );
  }

  void _check(String reading) {
    final ok = isKanaAnswerCorrect(_controller.text, reading);
    setState(() => _correct = ok);
    widget.onChecked(ok);
  }

  @override
  Widget build(BuildContext context) {
    final v = ref.watch(vocabProvider(widget.entry.uid)).asData?.value;
    if (v == null) return const MissingFace();
    final scheme = Theme.of(context).colorScheme;
    final r = v.row;
    final checked = _correct != null;
    return ModeFace(
      mode: ReviewMode.typing,
      revealed: widget.revealed,
      front: Column(
        key: const ValueKey('card_front'),
        mainAxisSize: MainAxisSize.min,
        spacing: 10,
        children: [
          Text(r.word, style: Theme.of(context).textTheme.displaySmall),
          Text(r.meaningVi, style: Theme.of(context).textTheme.titleMedium),
          SizedBox(
            width: 280,
            child: ValueListenableBuilder<TextEditingValue>(
              valueListenable: _controller,
              builder: (context, value, _) => Column(
                spacing: 10,
                children: [
                  TextField(
                    key: const ValueKey('typing_input'),
                    controller: _controller,
                    enabled: !checked,
                    autocorrect: false,
                    enableSuggestions: false,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      hintText: 'Gõ cách đọc (kana hoặc romaji)',
                    ),
                    onChanged: _onChanged,
                    onSubmitted: checked || value.text.isEmpty ? null : (_) => _check(r.reading),
                  ),
                  if (!checked)
                    FilledButton(
                      key: const ValueKey('typing_check'),
                      onPressed: value.text.trim().isEmpty ? null : () => _check(r.reading),
                      child: const Text('Kiểm tra'),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
      back: [
        if (checked)
          _correct!
              ? Row(
                  key: const ValueKey('typing_correct'),
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    Icon(Icons.check_circle, color: scheme.primary),
                    Text('Chính xác', style: TextStyle(color: scheme.primary)),
                  ],
                )
              : Column(
                  key: const ValueKey('typing_wrong'),
                  spacing: 2,
                  children: [
                    Text('Bạn gõ: ${_controller.text}', style: TextStyle(color: scheme.error)),
                    Text(
                      'Đáp án: ${r.reading}',
                      style: TextStyle(color: scheme.primary, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
        ...vocabBack(context, v),
      ],
    );
  }
}
