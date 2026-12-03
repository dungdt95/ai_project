import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/clock.dart';
import '../../models/active_timer.dart';
import 'cooking_dialogs.dart';
import 'timer_controller.dart';

/// Hết giờ khi app đang mở: xếp hàng, rung/chuông + dialog lần lượt từng timer.
class ExpiredTimerAlerts {
  ExpiredTimerAlerts({
    required this.ref,
    required this.clock,
    required this.context,
    required this.isActive,
  });

  final WidgetRef ref;
  final Clock clock;

  /// Context của màn đang mở (chỉ dùng khi [isActive] là true).
  final BuildContext Function() context;
  final bool Function() isActive;

  bool _open = false;
  final Set<String> _alerted = {};
  final List<ActiveTimer> _queue = [];

  /// Cho phép báo lại timer này khi nó hết lần nữa (sau khi +1 phút).
  void rearm(String id) => _alerted.remove(id);

  void check() {
    if (!isActive()) return;
    final now = clock.nowMs();
    for (final t in ref.read(timerControllerProvider)) {
      if (t.isExpired(now) && _alerted.add(t.id)) _queue.add(t);
    }
    unawaited(_drain());
  }

  Future<void> _drain() async {
    if (_open) return;
    _open = true;
    try {
      while (_queue.isNotEmpty && isActive()) {
        final t = _queue.removeAt(0);
        // Có thể đã huỷ trong lúc chờ trong hàng đợi.
        if (!ref.read(timerControllerProvider).any((x) => x.id == t.id)) {
          continue;
        }
        unawaited(buzzAlert(isActive));
        final controller = ref.read(timerControllerProvider.notifier);
        final addMore = await showTimerExpiredDialog(context(), t);
        if (addMore == true) {
          rearm(t.id);
          await controller.addMinute(t.id);
        } else {
          await controller.cancel(t.id);
        }
      }
    } finally {
      _open = false;
    }
  }
}
