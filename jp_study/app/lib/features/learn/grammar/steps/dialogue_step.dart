import 'package:flutter/material.dart';
import 'package:jpack_core/jpack_core.dart';

import '../../../../core/widgets/ruby_text.dart';
import '../../../../data/content/study_models.dart';
import '../../learn_widgets.dart';

/// Khoảng cần tô của một câu hội thoại: lần xuất hiện đầu tiên của [highlight] trong câu đã bỏ ruby.
/// `null` nếu không có highlight, không xuất hiện hoặc ruby sai (khi đó không tô).
TextRange? dialogueHighlightRange(String rubyJp, String? highlight) {
  if (highlight == null || highlight.isEmpty || tryParseRuby(rubyJp) == null) return null;
  final i = stripRuby(rubyJp).indexOf(highlight);
  return i < 0 ? null : TextRange(start: i, end: i + highlight.length);
}

/// Bước 1 "Tình huống": hội thoại 2–3 câu dạng bong bóng chat, loa phát âm thanh, cụm ngữ pháp được tô màu.
class DialogueStep extends StatefulWidget {
  const DialogueStep({super.key, required this.item, required this.lines});

  final GrammarItem item;
  final List<DialogueLine> lines;

  @override
  State<DialogueStep> createState() => _DialogueStepState();
}

class _DialogueStepState extends State<DialogueStep> {
  bool _showVi = true;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final speakers = <String>[];
    for (final l in widget.lines) {
      if (!speakers.contains(l.speaker)) speakers.add(l.speaker);
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Tình huống', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          'Đọc/nghe đoạn hội thoại và đoán xem mẫu câu được dùng khi nào. Cụm được tô màu là mẫu ngữ pháp cần học.',
          style: TextStyle(color: scheme.onSurfaceVariant),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            key: const ValueKey('dialogue_toggle_vi'),
            onPressed: () => setState(() => _showVi = !_showVi),
            icon: Icon(_showVi ? Icons.visibility_off_outlined : Icons.visibility_outlined),
            label: Text(_showVi ? 'Ẩn nghĩa' : 'Hiện nghĩa'),
          ),
        ),
        for (var i = 0; i < widget.lines.length; i++)
          _Bubble(
            key: ValueKey('dialogue_line_$i'),
            index: i,
            line: widget.lines[i],
            mediaDir: widget.item.mediaDir,
            onRight: speakers.indexOf(widget.lines[i].speaker).isOdd,
            showVi: _showVi,
          ),
      ],
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    super.key,
    required this.index,
    required this.line,
    required this.mediaDir,
    required this.onRight,
    required this.showVi,
  });

  final int index;
  final DialogueLine line;
  final String mediaDir;
  final bool onRight, showVi;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = onRight ? scheme.secondaryContainer : scheme.surfaceContainerHighest;
    final fg = onRight ? scheme.onSecondaryContainer : scheme.onSurface;
    final range = dialogueHighlightRange(line.jp, line.highlight);
    final avatar = CircleAvatar(
      radius: 16,
      backgroundColor: onRight ? scheme.secondary : scheme.primary,
      child: Text(
        line.speaker.isEmpty ? '?' : line.speaker.characters.first,
        style: TextStyle(color: onRight ? scheme.onSecondary : scheme.onPrimary, fontWeight: FontWeight.bold),
      ),
    );
    final bubble = Flexible(
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DefaultTextStyle.merge(
                    style: TextStyle(color: fg),
                    child: RubyText(
                      line.jp,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(color: fg),
                      highlight: range,
                    ),
                  ),
                  if (showVi) ...[
                    const SizedBox(height: 4),
                    Text(line.vi, style: TextStyle(color: fg.withValues(alpha: 0.75))),
                  ],
                ],
              ),
            ),
            if (line.audioRef != null)
              AudioButton(
                key: ValueKey('dialogue_audio_$index'),
                mediaDir: mediaDir,
                audioRef: line.audioRef,
                tooltip: 'Nghe câu hội thoại',
              ),
          ],
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: onRight ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: onRight ? [bubble, const SizedBox(width: 8), avatar] : [avatar, const SizedBox(width: 8), bubble],
      ),
    );
  }
}
