import 'package:flutter/material.dart';

import '../../core/utils/pantry_logic.dart';

/// Nhãn hạn dùng: đỏ khi hết hạn, cam khi còn ≤ 2 ngày, thường với phần còn lại.
class ExpiryBadge extends StatelessWidget {
  const ExpiryBadge({super.key, required this.expiresAtMs, required this.now});

  final int? expiresAtMs;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final label = expiryLabel(expiresAtMs, now);
    if (label == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final status = expiryStatus(expiresAtMs, now);
    final color = switch (status) {
      ExpiryStatus.expired => theme.colorScheme.error,
      ExpiryStatus.soon => Colors.orange.shade800,
      _ => theme.colorScheme.onSurfaceVariant,
    };
    return Text(
      label,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: color,
        fontWeight: status == ExpiryStatus.ok ? null : FontWeight.w700,
      ),
    );
  }
}
