import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/services/timer_notification_service.dart';
import '../../core/services/voice_command_service.dart';
import '../../core/utils/time_format.dart';
import '../../models/active_timer.dart';
import 'timer_controller.dart';

/// Dialog "Hết giờ!": true = cộng thêm 1 phút, false = tắt.
Future<bool?> showTimerExpiredDialog(BuildContext context, ActiveTimer t) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      icon: const Icon(Icons.alarm_on, size: 48),
      title: const Text('Hết giờ!'),
      content: Text(t.label, style: const TextStyle(fontSize: 22)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('+1 phút', style: TextStyle(fontSize: 20)),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Tắt'),
        ),
      ],
    ),
  );
}

/// Bottom sheet thao tác với một hẹn giờ: 'add' (+1 phút), 'cancel' (huỷ) hoặc null.
Future<String?> showTimerActionsSheet(BuildContext context, ActiveTimer t) {
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: Text(t.label, style: const TextStyle(fontSize: 22)),
            subtitle: Text('Hẹn giờ ${formatDurationVi(t.durationSeconds)}'),
          ),
          ListTile(
            leading: const Icon(Icons.add_alarm),
            title: const Text('Thêm 1 phút', style: TextStyle(fontSize: 20)),
            onTap: () => Navigator.of(ctx).pop('add'),
          ),
          ListTile(
            leading: const Icon(Icons.alarm_off),
            title: const Text('Huỷ hẹn giờ', style: TextStyle(fontSize: 20)),
            onTap: () => Navigator.of(ctx).pop('cancel'),
          ),
        ],
      ),
    ),
  );
}

/// Rung + chuông hệ thống 3 lần; dừng sớm nếu [isActive] trả false.
Future<void> buzzAlert(bool Function() isActive) async {
  for (var i = 0; i < 3; i++) {
    await HapticFeedback.vibrate();
    await SystemSound.play(SystemSoundType.alert);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (!isActive()) return;
  }
}

/// Hỏi lưu bản nháp AI sau khi nấu xong: true = lưu, false = không, null = đóng.
Future<bool?> askSaveDraftDialog(BuildContext context) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Lưu vào Sổ tay món nhà?'),
      content: const Text(
        'Món này do AI soạn và chưa được lưu. Lưu lại để nấu lần sau mà không '
        'cần mạng.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Không lưu'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Lưu'),
        ),
      ],
    ),
  );
}

String voiceErrorMessage(VoiceError error) => switch (error) {
  VoiceError.unavailable =>
    'Máy không hỗ trợ nhận giọng nói. Hãy dùng các nút bấm.',
  VoiceError.noPermission => 'Cần cấp quyền micro để ra lệnh bằng giọng nói.',
  VoiceError.noSpeech => 'Không nghe rõ, hãy bấm mic và nói lại.',
  VoiceError.failed => 'Không nhận được giọng nói. Hãy thử lại.',
};

/// Thông điệp sau khi bắt đầu hẹn giờ + có nên mời mở cài đặt báo thức chính xác.
({String message, bool offerExactSettings}) timerStartFeedback(
  TimerStartResult result,
  int seconds,
) {
  if (result.status == TimerStartStatus.limitReached) {
    return (
      message:
          'Tối đa ${TimerController.maxTimers} hẹn giờ cùng lúc. '
          'Hãy huỷ bớt một hẹn giờ.',
      offerExactSettings: false,
    );
  }
  final label = formatDurationVi(seconds);
  if (!result.notificationsGranted) {
    return (
      message:
          'Đã hẹn giờ $label. Chưa bật thông báo nên máy có thể không báo '
          'khi tắt màn hình.',
      offerExactSettings: false,
    );
  }
  if (result.outcome == ScheduleOutcome.inexact) {
    return (
      message:
          'Đã hẹn giờ $label. Chưa cấp quyền báo thức chính xác nên chuông có '
          'thể trễ.',
      offerExactSettings: true,
    );
  }
  if (result.outcome == ScheduleOutcome.failed) {
    return (
      message:
          'Đã hẹn giờ $label, nhưng không đặt được chuông khi tắt màn hình.',
      offerExactSettings: false,
    );
  }
  return (message: 'Đã hẹn giờ $label', offerExactSettings: false);
}
