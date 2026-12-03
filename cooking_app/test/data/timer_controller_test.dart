import 'package:cooking_app/core/services/timer_notification_service.dart';

import 'dart:convert';

import 'package:cooking_app/data/providers.dart';
import 'package:cooking_app/data/timer_repository.dart';
import 'package:cooking_app/features/cooking_mode/timer_controller.dart';
import 'package:cooking_app/models/active_timer.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fakes.dart';

void main() {
  late FakeClock clock;
  late FakeNotifications notifications;
  late SharedPreferences prefs;

  ProviderContainer makeContainer() {
    final c = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        clockProvider.overrideWithValue(clock),
        timerNotificationServiceProvider.overrideWithValue(notifications),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  Future<TimerStartResult> startOne(
    ProviderContainer c, {
    int seconds = 300,
    String label = 'Luộc',
  }) => c
      .read(timerControllerProvider.notifier)
      .start(
        recipeId: 'builtin-test',
        label: label,
        stepOrder: 1,
        durationSeconds: seconds,
      );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    clock = FakeClock(DateTime(2026, 12, 3, 18));
    notifications = FakeNotifications();
  });

  group('ActiveTimer', () {
    test('remaining tính từ endAtMs theo Clock giả, không đếm tick', () async {
      final c = makeContainer();
      final r = await startOne(c, seconds: 90);
      final t = r.timer!;
      expect(t.remainingSeconds(clock.nowMs()), 90);
      clock.advance(const Duration(seconds: 30));
      expect(t.remainingSeconds(clock.nowMs()), 60);
      expect(t.isExpired(clock.nowMs()), isFalse);
      clock.advance(const Duration(seconds: 60));
      expect(t.remainingMs(clock.nowMs()), 0);
      expect(t.isExpired(clock.nowMs()), isTrue);
      clock.advance(const Duration(hours: 1));
      expect(t.remainingMs(clock.nowMs()), 0); // không âm
    });

    test('tryParse từ chối dữ liệu hỏng', () {
      expect(ActiveTimer.tryParse('x'), isNull);
      expect(ActiveTimer.tryParse({'id': 'a'}), isNull);
      final good = ActiveTimer.tryParse({
        'id': 'a',
        'recipeId': 'r',
        'label': 'l',
        'stepOrder': 1,
        'durationSeconds': 60,
        'endAtMs': 1,
        'notificationId': 1001,
      });
      expect(good, isNotNull);
      expect(good!.toJson()['endAtMs'], 1);
    });
  });

  group('start', () {
    test('đặt thông báo đúng giờ kết thúc và lưu shared_preferences', () async {
      final c = makeContainer();
      final r = await startOne(c, seconds: 300, label: 'Ướp thịt');
      expect(r.status, TimerStartStatus.started);
      final t = r.timer!;
      expect(t.endAtMs, clock.nowMs() + 300000);
      final n = notifications.scheduled[t.notificationId]!;
      expect(n.atMs, t.endAtMs);
      expect(n.title, contains('Ướp thịt'));
      expect(c.read(timerControllerProvider), hasLength(1));
      expect(prefs.getString(TimerRepository.prefsKey), isNotNull);
    });

    test('xin quyền thông báo, báo lại khi bị từ chối', () async {
      notifications.permissionResult = false;
      final c = makeContainer();
      final r = await startOne(c);
      expect(r.notificationsGranted, isFalse);
      expect(r.status, TimerStartStatus.started); // không chặn người dùng
      expect(notifications.permissionRequests, 1);
    });

    test('đã được cấp quyền thì không hỏi lại', () async {
      final c = makeContainer();
      await startOne(c);
      await startOne(c, label: 'Kho');
      expect(notifications.permissionRequests, 1);
    });

    test('tối đa 5 timer; cái thứ 6 bị từ chối, không đặt thông báo', () async {
      final c = makeContainer();
      for (var i = 0; i < 5; i++) {
        expect(
          (await startOne(c, label: 'b$i')).status,
          TimerStartStatus.started,
        );
      }
      final r = await startOne(c, label: 'thừa');
      expect(r.status, TimerStartStatus.limitReached);
      expect(c.read(timerControllerProvider), hasLength(5));
      expect(notifications.scheduled, hasLength(5));
      final ids = c
          .read(timerControllerProvider)
          .map((t) => t.notificationId)
          .toSet();
      expect(ids, hasLength(5)); // notificationId không trùng
    });

    test('báo kết quả fallback inexact', () async {
      notifications.outcome = ScheduleOutcome.inexact;
      final r = await startOne(makeContainer());
      expect(r.outcome, ScheduleOutcome.inexact);
    });
  });

  group('addMinute / cancel', () {
    test('+1 phút dời endAt và đặt lại thông báo', () async {
      final c = makeContainer();
      final t = (await startOne(c, seconds: 120)).timer!;
      await c.read(timerControllerProvider.notifier).addMinute(t.id);
      final updated = c.read(timerControllerProvider).single;
      expect(updated.endAtMs, t.endAtMs + 60000);
      expect(updated.durationSeconds, 180);
      expect(notifications.cancelled, contains(t.notificationId));
      expect(notifications.scheduled[t.notificationId]!.atMs, updated.endAtMs);
    });

    test('+1 phút khi đã hết giờ: tính từ bây giờ', () async {
      final c = makeContainer();
      final t = (await startOne(c, seconds: 60)).timer!;
      clock.advance(const Duration(minutes: 5));
      await c.read(timerControllerProvider.notifier).addMinute(t.id);
      final updated = c.read(timerControllerProvider).single;
      expect(updated.endAtMs, clock.nowMs() + 60000);
      expect(updated.isExpired(clock.nowMs()), isFalse);
    });

    test('huỷ timer huỷ luôn thông báo và cập nhật bộ nhớ', () async {
      final c = makeContainer();
      final t = (await startOne(c)).timer!;
      await c.read(timerControllerProvider.notifier).cancel(t.id);
      expect(c.read(timerControllerProvider), isEmpty);
      expect(notifications.scheduled, isEmpty);
      expect(notifications.cancelled, [t.notificationId]);
      final raw =
          jsonDecode(prefs.getString(TimerRepository.prefsKey)!) as List;
      expect(raw, isEmpty);
    });

    test('id không tồn tại: không làm gì, không lỗi', () async {
      final c = makeContainer();
      await c.read(timerControllerProvider.notifier).cancel('khong-co');
      await c.read(timerControllerProvider.notifier).addMinute('khong-co');
      expect(c.read(timerControllerProvider), isEmpty);
    });
  });

  group('khôi phục sau khi mở lại app', () {
    test('giữ timer còn chạy, giữ timer hết dưới 10 phút, bỏ timer hết quá 10 phút', () async {
      final first = makeContainer();
      final running = (await startOne(
        first,
        seconds: 600,
        label: 'chạy',
      )).timer!;
      final justDone = (await startOne(
        first,
        seconds: 60,
        label: 'vừa hết',
      )).timer!;
      final old = (await startOne(first, seconds: 30, label: 'cũ')).timer!;

      // Mở lại sau 5 phút: cả ba đều chưa quá 10 phút kể từ lúc hết giờ.
      clock.advance(const Duration(minutes: 5));
      final second = makeContainer();
      var restored = second.read(timerControllerProvider);
      expect(
        restored.map((t) => t.id),
        containsAll([running.id, justDone.id, old.id]),
      );

      second.dispose();
      // Tổng 12 phút: running hết lúc +10' (2' trước) -> giữ; hai cái kia quá 10' -> bỏ.
      clock.advance(const Duration(minutes: 7));
      final third = makeContainer();
      restored = third.read(timerControllerProvider);
      expect(restored.map((t) => t.id), [running.id]);
      expect(
        notifications.cancelled,
        containsAll([justDone.notificationId, old.notificationId]),
      );
      // Danh sách đã được ghi lại sau khi bỏ.
      final raw =
          jsonDecode(prefs.getString(TimerRepository.prefsKey)!) as List;
      expect(raw, hasLength(1));
    });

    test('còn thời gian thì remaining đúng sau khi khôi phục', () async {
      final first = makeContainer();
      final t = (await startOne(first, seconds: 600)).timer!;
      clock.advance(const Duration(minutes: 4));
      final restored = makeContainer().read(timerControllerProvider).single;
      expect(restored.id, t.id);
      expect(restored.remainingSeconds(clock.nowMs()), 360);
    });

    test('dữ liệu lưu bị hỏng -> danh sách rỗng, không ném lỗi', () async {
      await prefs.setString(TimerRepository.prefsKey, '{không phải json');
      expect(makeContainer().read(timerControllerProvider), isEmpty);
      await prefs.setString(TimerRepository.prefsKey, '{"a":1}');
      expect(makeContainer().read(timerControllerProvider), isEmpty);
      await prefs.setString(TimerRepository.prefsKey, '[1,{"id":"x"}]');
      expect(makeContainer().read(timerControllerProvider), isEmpty);
    });
  });
}
