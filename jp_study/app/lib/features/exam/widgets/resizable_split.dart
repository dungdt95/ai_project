import 'package:flutter/material.dart';

/// Chia đôi màn hình bằng thanh kéo: xếp dọc (trên/dưới) ở điện thoại dọc, ngang (trái/phải) khi đủ rộng.
class ResizableSplit extends StatefulWidget {
  const ResizableSplit({
    super.key,
    required this.first,
    required this.second,
    this.initialFraction = 0.4,
    this.wideBreakpoint = 720,
  });

  final Widget first, second;

  /// Tỉ lệ kích thước của [first] (0.2–0.8).
  final double initialFraction;
  final double wideBreakpoint;

  @override
  State<ResizableSplit> createState() => _ResizableSplitState();
}

class _ResizableSplitState extends State<ResizableSplit> {
  late double _fraction = widget.initialFraction.clamp(0.2, 0.8);
  static const _handle = 20.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final horizontal = c.maxWidth >= widget.wideBreakpoint;
        final total = (horizontal ? c.maxWidth : c.maxHeight) - _handle;
        final scheme = Theme.of(context).colorScheme;

        void drag(double delta) {
          if (total <= 0) return;
          setState(() => _fraction = (_fraction + delta / total).clamp(0.2, 0.8));
        }

        final handle = GestureDetector(
          key: const ValueKey('split_handle'),
          behavior: HitTestBehavior.opaque,
          onVerticalDragUpdate: horizontal ? null : (d) => drag(d.delta.dy),
          onHorizontalDragUpdate: horizontal ? (d) => drag(d.delta.dx) : null,
          child: SizedBox(
            width: horizontal ? _handle : null,
            height: horizontal ? null : _handle,
            child: Center(
              child: Container(
                width: horizontal ? 4 : 40,
                height: horizontal ? 40 : 4,
                decoration: BoxDecoration(color: scheme.outline, borderRadius: BorderRadius.circular(2)),
              ),
            ),
          ),
        );

        final a = SizedBox(
          width: horizontal ? total * _fraction : null,
          height: horizontal ? null : total * _fraction,
          child: widget.first,
        );
        final b = Expanded(child: widget.second);
        return horizontal ? Row(children: [a, handle, b]) : Column(children: [a, handle, b]);
      },
    );
  }
}
