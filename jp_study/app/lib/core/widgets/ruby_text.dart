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
    this.highlight,
    this.lenient = false,
  });

  final String text;
  final TextStyle? style;
  final bool? showFurigana;

  /// Cỡ chữ furigana so với chữ gốc.
  final double rubyScale;
  final TextAlign textAlign;

  /// Khoảng ký tự `[start, end)` cần tô trên chuỗi đã bỏ ruby (vd cụm ngữ pháp). Cắt ngang khối ruby thì tô cả khối;
  /// `null`/rỗng/ngoài phạm vi → hiển thị như cũ.
  final TextRange? highlight;

  /// Dùng parser khoan dung (văn bản không tin cậy như câu trả lời của AI): ngoặc ruby lỗi hiển thị như chữ thường
  /// thay vì cả chuỗi bị in nguyên văn; bỏ qua [highlight].
  final bool lenient;

  static final _token = RegExp(r'[A-Za-z0-9]+|.', unicode: true, dotAll: true);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool show = showFurigana ?? ref.watch(settingsProvider.select((s) => s.showFurigana));
    final List<RubySegment> segments;
    try {
      segments = lenient ? parseRubyLenient(text) : parseRuby(text);
    } on RubyFormatException {
      return Text(text, style: style, textAlign: textAlign);
    }
    final range = _snapped();
    final scheme = Theme.of(context).colorScheme;
    final markBg = scheme.primaryContainer;
    final markFg = scheme.onPrimaryContainer;
    if (!show || !segments.any((s) => s.hasRuby)) {
      final plain = segments.map((s) => s.text).join();
      if (range == null) return Text(plain, style: style, textAlign: textAlign);
      return Text.rich(
        TextSpan(
          children: [
            TextSpan(text: plain.substring(0, range.start)),
            TextSpan(
              text: plain.substring(range.start, range.end),
              style: TextStyle(backgroundColor: markBg, color: markFg, fontWeight: FontWeight.bold),
            ),
            TextSpan(text: plain.substring(range.end)),
          ],
        ),
        style: style,
        textAlign: textAlign,
      );
    }

    final base = DefaultTextStyle.of(context).style.merge(style);
    final rubyStyle = base.copyWith(fontSize: (base.fontSize ?? 14) * rubyScale, height: 1.1);
    final baseStyle = base.copyWith(height: 1.2);
    final WrapAlignment alignment = switch (textAlign) {
      TextAlign.center => WrapAlignment.center,
      TextAlign.end || TextAlign.right => WrapAlignment.end,
      _ => WrapAlignment.start,
    };

    final markStyle = baseStyle.copyWith(color: markFg, fontWeight: FontWeight.bold);
    final children = <Widget>[];
    var pos = 0;
    // Phần tử nào chạm khoảng tô [from, to) trên chuỗi đã bỏ ruby thì được tô nền.
    bool marked(int from, int to) => range != null && from < range.end && to > range.start;
    Widget mark(Widget w, int from, int to) => marked(from, to)
        ? DecoratedBox(
            decoration: BoxDecoration(color: markBg),
            child: w,
          )
        : w;
    for (final s in segments) {
      if (s.hasRuby) {
        final to = pos + s.text.length;
        final on = marked(pos, to);
        children.add(
          mark(
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  s.ruby!,
                  style: on ? rubyStyle.copyWith(color: markFg) : rubyStyle,
                  textAlign: TextAlign.center,
                ),
                Text(s.text, style: on ? markStyle : baseStyle),
              ],
            ),
            pos,
            to,
          ),
        );
        pos = to;
      } else {
        for (final m in _token.allMatches(s.text)) {
          final to = pos + m.group(0)!.length;
          children.add(mark(Text(m.group(0)!, style: marked(pos, to) ? markStyle : baseStyle), pos, to));
          pos = to;
        }
      }
    }
    return Wrap(alignment: alignment, crossAxisAlignment: WrapCrossAlignment.end, children: children);
  }

  /// Khoảng tô đã khớp ranh giới ruby; `null` nếu không tô.
  TextRange? _snapped() {
    final h = lenient ? null : highlight;
    if (h == null || !h.isValid || h.isCollapsed) return null;
    final r = snapRangeToRuby(text, h.start, h.end);
    return r == null ? null : TextRange(start: r.start, end: r.end);
  }
}
