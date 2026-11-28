import 'package:flutter/material.dart';
import 'package:jpack_core/jpack_core.dart' show parseRubyLenient;

import '../../core/widgets/ruby_text.dart';
import '../../data/chat/message_blocks.dart';
import 'chat_tokens.dart';

/// Hiển thị tin nhắn của AI bằng renderer nhẹ: đoạn, gạch đầu dòng, **đậm**, dòng ❌/✅ có màu,
/// chữ tiếng Nhật qua [RubyText] khoan dung (ruby lỗi không làm vỡ bong bóng). Văn bản chỉ để HIỂN THỊ.
class ChatMessageText extends StatelessWidget {
  const ChatMessageText(this.text, {super.key, this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final base = style ?? DefaultTextStyle.of(context).style;
    final scheme = Theme.of(context).colorScheme;
    final blocks = parseMessageBlocks(text);
    if (blocks.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [for (final b in blocks) _block(b, base, scheme)],
    );
  }

  Widget _block(MessageBlock b, TextStyle base, ColorScheme scheme) {
    switch (b.kind) {
      case BlockKind.paragraph:
        return _runs(b.runs, base);
      case BlockKind.bullet:
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 4, right: 8),
              child: Text('•', style: base),
            ),
            Expanded(child: _runs(b.runs, base)),
          ],
        );
      case BlockKind.good || BlockKind.bad:
        final good = b.kind == BlockKind.good;
        final fg = good ? ChatColors.rightForeground(scheme) : ChatColors.wrongForeground(scheme);
        return Container(
          key: ValueKey(good ? 'block_good' : 'block_bad'),
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: good ? ChatColors.rightBackground(scheme) : ChatColors.wrongBackground(scheme),
            borderRadius: BorderRadius.circular(8),
          ),
          child: _runs(b.runs, base.copyWith(color: fg)),
        );
    }
  }

  /// Không có ruby: một `Text.rich` duy nhất (xuống dòng tự nhiên). Có ruby: mỗi run là một [RubyText] trong Wrap.
  Widget _runs(List<InlineRun> runs, TextStyle base) {
    final hasRuby = runs.any((r) => parseRubyLenient(r.text).any((s) => s.hasRuby));
    TextStyle styleOf(InlineRun r) => r.bold ? base.copyWith(fontWeight: FontWeight.bold) : base;
    if (!hasRuby) {
      return Text.rich(
        TextSpan(
          children: [for (final r in runs) TextSpan(text: r.text, style: styleOf(r))],
        ),
        style: base,
      );
    }
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.end,
      children: [for (final r in runs) RubyText(r.text, style: styleOf(r), lenient: true)],
    );
  }
}
