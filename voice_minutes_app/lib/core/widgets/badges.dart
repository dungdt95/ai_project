import 'package:flutter/material.dart';

import '../../models/meeting_status.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

/// Badge ngôn ngữ nhỏ gọn (`VI`, `JA`, `EN`).
class LanguageBadge extends StatelessWidget {
  const LanguageBadge({
    super.key,
    required this.languageCode,
    this.compact = false,
  });

  final String languageCode;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final code = AppFormatters.normalizeLangCode(languageCode);
    final bg = AppTheme.languageBadgeColor(code, brightness);
    final fg = AppTheme.languageBadgeTextColor(code, brightness);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 2 : 3,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        code.toUpperCase(),
        style: TextStyle(
          fontSize: compact ? 10 : 11,
          fontWeight: FontWeight.w700,
          color: fg,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

/// Badge hiển thị trạng thái xử lý của cuộc họp.
class MeetingStatusBadge extends StatelessWidget {
  const MeetingStatusBadge({super.key, required this.status});

  final MeetingStatus status;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    late final Color bg;
    late final Color fg;
    late final IconData icon;

    switch (status) {
      case MeetingStatus.recorded:
        bg = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
        fg = isDark ? const Color(0xFFE2E8F0) : const Color(0xFF334155);
        icon = Icons.mic_none_rounded;
      case MeetingStatus.uploading:
        bg = scheme.primaryContainer;
        fg = scheme.onPrimaryContainer;
        icon = Icons.cloud_upload_outlined;
      case MeetingStatus.processing:
        bg = scheme.tertiaryContainer;
        fg = scheme.onTertiaryContainer;
        icon = Icons.auto_awesome_rounded;
      case MeetingStatus.done:
        bg = isDark ? const Color(0xFF064E3B) : const Color(0xFFD1FAE5);
        fg = isDark ? const Color(0xFF6EE7B7) : const Color(0xFF065F46);
        icon = Icons.check_circle_outline_rounded;
      case MeetingStatus.failed:
        bg = scheme.errorContainer;
        fg = scheme.onErrorContainer;
        icon = Icons.error_outline_rounded;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: fg),
          const SizedBox(width: 4),
          Text(
            status.labelVi,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}
