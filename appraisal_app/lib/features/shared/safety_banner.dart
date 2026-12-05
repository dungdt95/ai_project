import 'package:flutter/material.dart';

import 'status_tone.dart';

/// Banner an toàn đầu màn: luôn có biểu tượng + tiêu đề chữ + nội dung (không chỉ màu).
class SafetyBanner extends StatelessWidget {
  const SafetyBanner({
    super.key,
    required this.title,
    required this.message,
    this.tone = StatusTone.danger,
    this.icon,
  });

  final String title;
  final String message;
  final StatusTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final style = toneStyle(context, tone);
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: style.background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon ?? style.icon, color: style.foreground),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: style.foreground,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  message,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: style.foreground,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
