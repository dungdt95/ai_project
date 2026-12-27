import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Thông báo thô nhận từ Android NotificationListenerService.
class RawBankNotification {
  final String eventId;
  final String packageName;
  final String title;
  final String body;
  final DateTime receivedAt;

  const RawBankNotification({
    required this.eventId,
    required this.packageName,
    required this.title,
    required this.body,
    required this.receivedAt,
  });

  factory RawBankNotification.fromMap(Map<Object?, Object?> map) {
    final rawMs = map['receivedAtMs'];
    final ms = rawMs is int ? rawMs : (rawMs is num ? rawMs.toInt() : 0);
    final receivedAt =
        ms > 0 ? DateTime.fromMillisecondsSinceEpoch(ms) : DateTime.now();

    return RawBankNotification(
      eventId: _asString(map['eventId']),
      packageName: _asString(map['packageName']),
      title: _asString(map['title']),
      body: _asString(map['body']),
      receivedAt: receivedAt,
    );
  }

  static String _asString(Object? value) => value is String ? value : '';
}

/// Giao diện cầu nối tới dịch vụ lắng nghe thông báo ngân hàng trên thiết bị.
abstract class BankCaptureBridge {
  bool get isSupportedPlatform;

  Future<bool> isPermissionGranted();

  Future<void> openPermissionSettings();

  Future<void> openAppDetailsSettings();

  Future<void> syncConfig({
    required bool enabled,
    required List<String> packages,
  });

  Future<List<RawBankNotification>> drainQueue();

  Future<String?> consumePendingRoute();

  Stream<RawBankNotification> get events;

  Stream<String> get routeEvents;
}

/// Triển khai cầu nối bằng MethodChannel & EventChannel cho Android.
/// An toàn trên các nền tảng khác (trả rỗng / false thay vì throw MissingPluginException).
class MethodChannelBankCaptureBridge implements BankCaptureBridge {
  static const _methodChannel =
      MethodChannel('com.quanlychitieu.app/bank_capture');
  static const _eventChannel =
      EventChannel('com.quanlychitieu.app/bank_capture_events');

  final StreamController<String> _routeController =
      StreamController<String>.broadcast();
  Stream<RawBankNotification>? _eventStream;
  bool _handlerRegistered = false;

  MethodChannelBankCaptureBridge() {
    _ensureMethodHandler();
  }

  @override
  bool get isSupportedPlatform =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  void _ensureMethodHandler() {
    if (_handlerRegistered || !isSupportedPlatform) return;
    _handlerRegistered = true;
    _methodChannel.setMethodCallHandler((call) async {
      if (call.method == 'openRoute') {
        final route = call.arguments;
        if (route is String && route.isNotEmpty && !_routeController.isClosed) {
          _routeController.add(route);
        }
      }
    });
  }

  @override
  Future<bool> isPermissionGranted() async {
    if (!isSupportedPlatform) return false;
    try {
      final res = await _methodChannel.invokeMethod<bool>('isPermissionGranted');
      return res ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException catch (e) {
      debugPrint('Kiểm tra quyền đọc thông báo lỗi: ${e.code}');
      return false;
    }
  }

  @override
  Future<void> openPermissionSettings() async {
    if (!isSupportedPlatform) return;
    try {
      await _methodChannel.invokeMethod<void>('openPermissionSettings');
    } on MissingPluginException {
      // Bỏ qua trên môi trường test không có plugin native.
    } on PlatformException catch (e) {
      debugPrint('Mở cài đặt quyền thông báo lỗi: ${e.code}');
    }
  }

  @override
  Future<void> openAppDetailsSettings() async {
    if (!isSupportedPlatform) return;
    try {
      await _methodChannel.invokeMethod<void>('openAppDetailsSettings');
    } on MissingPluginException {
      // Bỏ qua trên môi trường test không có plugin native.
    } on PlatformException catch (e) {
      debugPrint('Mở thông tin ứng dụng lỗi: ${e.code}');
    }
  }

  @override
  Future<void> syncConfig({
    required bool enabled,
    required List<String> packages,
  }) async {
    if (!isSupportedPlatform) return;
    try {
      await _methodChannel.invokeMethod<void>('syncConfig', {
        'enabled': enabled,
        'packages': packages,
      });
    } on MissingPluginException {
      // Bỏ qua trên môi trường test không có plugin native.
    } on PlatformException catch (e) {
      debugPrint('Đồng bộ cấu hình đọc thông báo lỗi: ${e.code}');
    }
  }

  @override
  Future<List<RawBankNotification>> drainQueue() async {
    if (!isSupportedPlatform) return const [];
    try {
      final list =
          await _methodChannel.invokeMethod<List<Object?>>('drainQueue');
      if (list == null || list.isEmpty) return const [];
      final result = <RawBankNotification>[];
      for (final item in list) {
        if (item is Map<Object?, Object?>) {
          final parsed = RawBankNotification.fromMap(item);
          if (parsed.packageName.isNotEmpty && parsed.body.trim().isNotEmpty) {
            result.add(parsed);
          }
        }
      }
      return result;
    } on MissingPluginException {
      return const [];
    } on PlatformException catch (e) {
      debugPrint('Đọc hàng đợi thông báo lỗi: ${e.code}');
      return const [];
    }
  }

  @override
  Future<String?> consumePendingRoute() async {
    if (!isSupportedPlatform) return null;
    try {
      final route =
          await _methodChannel.invokeMethod<String>('consumePendingRoute');
      if (route == null || route.isEmpty) return null;
      return route;
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      debugPrint('Đọc route chờ mở lỗi: ${e.code}');
      return null;
    }
  }

  @override
  Stream<RawBankNotification> get events {
    if (!isSupportedPlatform) return const Stream.empty();
    _eventStream ??= _eventChannel
        .receiveBroadcastStream()
        .where((event) => event is Map<Object?, Object?>)
        .map((event) =>
            RawBankNotification.fromMap(event as Map<Object?, Object?>))
        .where(
            (raw) => raw.packageName.isNotEmpty && raw.body.trim().isNotEmpty)
        .handleError((Object err) {
          debugPrint('Luồng thông báo ngân hàng lỗi: ${err.runtimeType}');
        });
    return _eventStream!;
  }

  @override
  Stream<String> get routeEvents {
    if (!isSupportedPlatform) return const Stream.empty();
    _ensureMethodHandler();
    return _routeController.stream;
  }
}
