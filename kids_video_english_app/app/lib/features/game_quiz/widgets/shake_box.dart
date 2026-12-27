import 'dart:math';

import 'package:flutter/material.dart';

/// Lắc nhẹ ngang mỗi khi [tick] tăng (tick = 0: đứng yên). Không dùng màu đỏ.
class ShakeBox extends StatelessWidget {
  const ShakeBox({super.key, required this.tick, required this.child});

  final int tick;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      key: ValueKey('shake_$tick'),
      tween: Tween(begin: 0, end: tick == 0 ? 0 : 1),
      duration: const Duration(milliseconds: 450),
      builder: (context, t, child) => Transform.translate(
        offset: Offset(sin(t * pi * 6) * (1 - t) * 10, 0),
        child: child,
      ),
      child: child,
    );
  }
}
