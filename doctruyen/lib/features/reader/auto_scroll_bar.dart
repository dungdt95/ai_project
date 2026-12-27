import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../domain/reader/auto_scroll_logic.dart';

/// Thanh điều khiển tự động cuộn dọc (dạng pill gọn hoặc mở rộng kèm Slider).
class AutoScrollBar extends StatelessWidget {
  const AutoScrollBar({
    required this.speed,
    required this.paused,
    required this.expanded,
    required this.palette,
    required this.onDecrease,
    required this.onIncrease,
    required this.onSpeedChanged,
    required this.onTogglePause,
    required this.onStop,
    super.key,
  });

  final double speed;
  final bool paused;
  final bool expanded;
  final ReaderPalette palette;
  final VoidCallback onDecrease;
  final VoidCallback onIncrease;
  final ValueChanged<double> onSpeedChanged;
  final VoidCallback onTogglePause;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final clampedSpeed = AutoScrollLogic.clampSpeed(speed);
    final canDecrease = clampedSpeed > AutoScrollLogic.minSpeed;
    final canIncrease = clampedSpeed < AutoScrollLogic.maxSpeed;
    final borderColor = palette.muted.withValues(alpha: 0.25);
    final bgColor = palette.background.withValues(
      alpha: expanded ? 0.96 : 0.92,
    );
    final primaryColor = Theme.of(context).colorScheme.primary;

    if (!expanded) {
      return Material(
        color: bgColor,
        elevation: 4,
        shape: StadiumBorder(side: BorderSide(color: borderColor)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: _controlButtons(
              clampedSpeed: clampedSpeed,
              canDecrease: canDecrease,
              canIncrease: canIncrease,
            ),
          ),
        ),
      );
    }

    return Material(
      color: bgColor,
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: borderColor),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Tốc độ cuộn',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: palette.muted,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                ..._controlButtons(
                  clampedSpeed: clampedSpeed,
                  canDecrease: canDecrease,
                  canIncrease: canIncrease,
                ),
              ],
            ),
            Row(
              children: [
                Text(
                  AutoScrollLogic.formatSpeedLabel(AutoScrollLogic.minSpeed),
                  style: TextStyle(fontSize: 12, color: palette.muted),
                ),
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      activeTrackColor: primaryColor,
                      inactiveTrackColor: palette.muted.withValues(alpha: 0.3),
                      thumbColor: primaryColor,
                      overlayColor: primaryColor.withValues(alpha: 0.16),
                    ),
                    child: Slider(
                      value: clampedSpeed,
                      min: AutoScrollLogic.minSpeed,
                      max: AutoScrollLogic.maxSpeed,
                      divisions: 19,
                      onChanged: onSpeedChanged,
                    ),
                  ),
                ),
                Text(
                  AutoScrollLogic.formatSpeedLabel(AutoScrollLogic.maxSpeed),
                  style: TextStyle(fontSize: 12, color: palette.muted),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _controlButtons({
    required double clampedSpeed,
    required bool canDecrease,
    required bool canIncrease,
  }) {
    final disabledColor = palette.muted.withValues(alpha: 0.4);
    const constraints = BoxConstraints(minWidth: 40, minHeight: 40);
    return [
      IconButton(
        tooltip: 'Giảm tốc độ',
        icon: const Icon(Icons.remove),
        color: palette.text,
        disabledColor: disabledColor,
        constraints: constraints,
        visualDensity: VisualDensity.compact,
        onPressed: canDecrease ? onDecrease : null,
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Text(
          AutoScrollLogic.formatSpeedLabel(clampedSpeed),
          style: TextStyle(
            color: palette.text,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
      IconButton(
        tooltip: 'Tăng tốc độ',
        icon: const Icon(Icons.add),
        color: palette.text,
        disabledColor: disabledColor,
        constraints: constraints,
        visualDensity: VisualDensity.compact,
        onPressed: canIncrease ? onIncrease : null,
      ),
      SizedBox(
        height: 20,
        child: VerticalDivider(
          width: 8,
          thickness: 1,
          color: palette.muted.withValues(alpha: 0.25),
        ),
      ),
      IconButton(
        tooltip: paused ? 'Tiếp tục cuộn' : 'Tạm dừng cuộn',
        icon: Icon(paused ? Icons.play_arrow : Icons.pause),
        color: palette.text,
        constraints: constraints,
        visualDensity: VisualDensity.compact,
        onPressed: onTogglePause,
      ),
      IconButton(
        tooltip: 'Tắt tự động cuộn',
        icon: const Icon(Icons.close),
        color: palette.text,
        constraints: constraints,
        visualDensity: VisualDensity.compact,
        onPressed: onStop,
      ),
    ];
  }
}
