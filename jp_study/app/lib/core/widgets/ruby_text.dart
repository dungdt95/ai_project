import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jpack_core/jpack_core.dart';

import '../../app/providers.dart';

/// Hiển thị chuỗi tiếng Nhật có ruby `{漢字|かな}`: furigana nhỏ phía trên chữ Hán.
/// Bật/tắt furigana toàn cục theo cài đặt (`app_settings.show_furigana`); [showFurigana] để ghi đè (vd màn xem trước).
/// Chuỗi sai cú pháp ruby được hiển thị nguyên văn thay vì làm vỡ giao diện.
class RubyText extends ConsumerWidget {
  const RubyText(
    this.text, {
    super.key,
    this.style,
    this.showFurigana,
    this.rubyScale = 0.5,
    this.textAlign = TextAlign.start,
  });

  final String text;
  final TextStyle? style;
  final bool? showFurigana;

  /// Cỡ chữ furigana so với chữ gốc.
  final double rubyScale;
  final TextAlign textAlign;

  static final _token = RegExp(r'[A-Za-z0-9]+|.', unicode: true, dotAll: true);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool show = showFurigana ?? ref.watch(settingsProvider.select((s) => s.showFurigana));
    final List<RubySegment> segments;
    try {
      segments = parseRuby(text);
    } on RubyFormatException {
      return Text(text, style: style, textAlign: textAlign);
    }
    if (!show || !segments.any((s) => s.hasRuby)) {
      return Text(segments.map((s) => s.text).join(), style: style, textAlign: textAlign);
    }

    final base = DefaultTextStyle.of(context).style.merge(style);
    final rubyStyle = base.copyWith(fontSize: (base.fontSize ?? 14) * rubyScale, height: 1.1);
    final baseStyle = base.copyWith(height: 1.2);
    final WrapAlignment alignment = switch (textAlign) {
      TextAlign.center => WrapAlignment.center,
      TextAlign.end || TextAlign.right => WrapAlignment.end,
      _ => WrapAlignment.start,
    };

    return Wrap(
      alignment: alignment,
      crossAxisAlignment: WrapCrossAlignment.end,
      children: [
        for (final s in segments)
          if (s.hasRuby)
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(s.ruby!, style: rubyStyle, textAlign: TextAlign.center),
                Text(s.text, style: baseStyle),
              ],
            )
          else
            for (final m in _token.allMatches(s.text)) Text(m.group(0)!, style: baseStyle),
      ],
    );
  }
}
