import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/timer_notification_service.dart';
import '../../core/utils/clock.dart';
import '../../data/providers.dart';
import '../../data/timer_repository.dart';
import '../../models/active_timer.dart';

enum TimerStartStatus { started, limitReached }

class TimerStartResult {
  const TimerStartResult(
    this.status, {
    this.timer,
    this.notificationsGranted = true,
    this.outcome = ScheduleOutcome.exact,
  });

  final TimerStartStatus status;
  final ActiveTimer? timer;

  /// false: chưa có quyền thông báo -> chuông có thể không kêu khi tắt màn hình.
  final bool notificationsGranted;
  final ScheduleOutcome outcome;
}

/// Danh sách hẹn giờ; thời gian còn lại luôn tính từ `endAtMs` (không đếm tick).
class TimerController extends Notifier<List<ActiveTimer>> {
  static const int maxTimers = 5;
  static const int _notificationIdBase = 1000;
  static const int _addMs = 60 * 1000;

  bool _permissionGranted = false;

  Clock get _clock => ref.read(clockProvider);
  TimerRepository get _repo => ref.read(timerRepositoryProvider);
  TimerNotificationService get _notifications =>
      ref.read(timerNotificationServiceProvider);

  @override
  List<ActiveTimer> build() {
    final restored = _repo.restore(_clock.nowMs());
    var kept = restored.kept;
    if (kept.length > maxTimers) kept = kept.sublist(0, maxTimers);
    if (restored.dropped.isNotEmpty) {
      unawaited(_repo.save(kept));
      for (final t in restored.dropped) {
        unawaited(_notifications.cancel(t.notificationId));
      }
    }
    return kept;
  }

  int _freeNotificationId() {
    final used = state.map((t) => t.notificationId).toSet();
    var id = _notificationIdBase + 1;
    while (used.contains(id)) {
      id++;
    }
    return id;
  }

  Future<TimerStartResult> start({
    required String recipeId,
    required String label,
    required int stepOrder,
    required int durationSeconds,
    String notificationBody = '',
  }) async {
    if (state.length >= maxTimers) {
      return const TimerStartResult(TimerStartStatus.limitReached);
    }
    // Xin quyền ở lần bấm hẹn giờ đầu tiên; đã được cấp thì không hỏi lại.
    if (!_permissionGranted) {
      _permissionGranted = await _notifications.requestPermission();
    }
    // Có thể có timer khác chen vào trong lúc chờ hộp thoại quyền.
    if (state.length >= maxTimers) {
      return const TimerStartResult(TimerStartStatus.limitReached);
    }
    final now = _clock.nowMs();
    final notificationId = _freeNotificationId();
    final timer = ActiveTimer(
      id: 't$now-$notificationId',
      recipeId: recipeId,
      label: label,
      stepOrder: stepOrder,
      durationSeconds: durationSeconds,
      endAtMs: now + durationSeconds * 1000,
      notificationId: notificationId,
    );
    state = [...state, timer];
    await _repo.save(state);
    final outcome = await _schedule(timer, notificationBody);
    return TimerStartResult(
      TimerStartStatus.started,
      timer: timer,
      notificationsGranted: _permissionGranted,
      outcome: outcome,
    );
  }

  Future<ScheduleOutcome> _schedule(ActiveTimer t, String body) =>
      _notifications.schedule(
        id: t.notificationId,
        title: 'Hết giờ: ${t.label}',
        body: body.isEmpty ? 'Hẹn giờ nấu ăn đã xong.' : body,
        atMs: t.endAtMs,
      );

  /// Cộng thêm 1 phút; nếu đã hết giờ thì tính từ bây giờ. Đặt lại thông báo.
  Future<void> addMinute(String id) async {
    final index = state.indexWhere((t) => t.id == id);
    if (index < 0) return;
    final old = state[index];
    final base = old.endAtMs > _clock.nowMs() ? old.endAtMs : _clock.nowMs();
    final updated = old.copyWith(
      endAtMs: base + _addMs,
      durationSeconds: old.durationSeconds + 60,
    );
    state = [...state]..[index] = updated;
    await _repo.save(state);
    await _notifications.cancel(old.notificationId);
    await _schedule(updated, '');
  }

  /// Huỷ (hoặc tắt khi đã reo) một hẹn giờ và thông báo của nó.
  Future<void> cancel(String id) async {
    final index = state.indexWhere((t) => t.id == id);
    if (index < 0) return;
    final removed = state[index];
    state = [...state]..removeAt(index);
    await _repo.save(state);
    await _notifications.cancel(removed.notificationId);
  }
}

final timerControllerProvider =
    NotifierProvider<TimerController, List<ActiveTimer>>(TimerController.new);
