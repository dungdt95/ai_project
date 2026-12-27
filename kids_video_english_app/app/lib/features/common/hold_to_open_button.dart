import 'package:flutter/material.dart';

/// Nút phải nhấn giữ đủ [duration] mới kích hoạt (khóa cho phụ huynh), có vòng tiến trình.
class HoldToOpenButton extends StatefulWidget {
  const HoldToOpenButton({
    super.key,
    required this.onCompleted,
    this.duration = const Duration(seconds: 3),
    this.size = 64,
    this.icon = Icons.lock_rounded,
    this.semanticLabel = 'Góc phụ huynh',
    this.hint = 'Nhấn giữ 3 giây để mở Góc phụ huynh',
  });

  final VoidCallback onCompleted;
  final Duration duration;
  final double size;
  final IconData icon;
  final String semanticLabel;
  final String hint;

  @override
  State<HoldToOpenButton> createState() => _HoldToOpenButtonState();
}

class _HoldToOpenButtonState extends State<HoldToOpenButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          _controller.reset();
          widget.onCompleted();
        }
      });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _release() {
    final held = _controller.value > 0;
    _controller.reset();
    if (held) {
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(widget.hint)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      hint: widget.hint,
      excludeSemantics: true,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => _controller.forward(from: 0),
        onPointerUp: (_) => _release(),
        onPointerCancel: (_) => _release(),
        child: SizedBox(
          width: widget.size,
          height: widget.size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: widget.size - 8,
                height: widget.size - 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: scheme.surfaceContainerHighest,
                ),
                child: Icon(
                  widget.icon,
                  color: scheme.onSurfaceVariant,
                  size: widget.size * 0.45,
                ),
              ),
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _controller,
                  builder: (_, _) => CircularProgressIndicator(
                    value: _controller.value,
                    strokeWidth: 5,
                    color: scheme.primary,
                    backgroundColor: Colors.transparent,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
