import 'dart:io';

import 'package:flutter/services.dart';

import 'app_updater_platform_interface.dart';

export 'app_updater_platform_interface.dart';

/// Triển khai [AppUpdaterPlatform] qua `MethodChannel` cho Android.
class MethodChannelAppUpdaterPlatform implements AppUpdaterPlatform {
  MethodChannelAppUpdaterPlatform({
    MethodChannel? channel,
    bool Function()? isAndroidOverride,
  })  : _channel = channel ?? _defaultChannel,
        _isAndroid = isAndroidOverride ?? (() => Platform.isAndroid);

  static const MethodChannel _defaultChannel =
      MethodChannel('com.aiproject.appupdater/methods');

  final MethodChannel _channel;
  final bool Function() _isAndroid;

  @override
  bool get isSupported => _isAndroid();

  @override
  Future<AppRuntimeInfo> getAppInfo() async {
    if (!isSupported) {
      throw UnsupportedError('Tính năng tự cập nhật chỉ hỗ trợ trên Android.');
    }

    final raw =
        await _channel.invokeMethod<Map<Object?, Object?>>('getAppInfo');
    if (raw == null) {
      throw const FormatException(
          'Không nhận được thông tin ứng dụng từ hệ thống.');
    }

    final packageName = raw['packageName'];
    final versionName = raw['versionName'];
    final versionCode = raw['versionCode'];
    final cacheDir = raw['cacheDir'];
    final filesDir = raw['filesDir'];
    final supportedAbisRaw = raw['supportedAbis'];

    if (packageName is! String ||
        versionName is! String ||
        versionCode is! int ||
        cacheDir is! String ||
        filesDir is! String) {
      throw const FormatException(
          'Dữ liệu thông tin ứng dụng từ Android không hợp lệ.');
    }

    final supportedAbis = supportedAbisRaw is List
        ? supportedAbisRaw.whereType<String>().toList()
        : const <String>[];

    return AppRuntimeInfo(
      packageName: packageName,
      versionName: versionName,
      versionCode: versionCode,
      cacheDir: cacheDir,
      filesDir: filesDir,
      supportedAbis: supportedAbis,
    );
  }

  @override
  Future<bool> canInstallPackages() async {
    if (!isSupported) {
      return false;
    }
    final result = await _channel.invokeMethod<bool>('canInstallPackages');
    return result == true;
  }

  @override
  Future<bool> openInstallPermissionSettings() async {
    if (!isSupported) {
      return false;
    }
    final result =
        await _channel.invokeMethod<bool>('openInstallPermissionSettings');
    return result == true;
  }

  @override
  Future<bool> installApk(String filePath) async {
    if (!isSupported) {
      return false;
    }
    final result = await _channel.invokeMethod<bool>(
      'installApk',
      <String, Object?>{'filePath': filePath},
    );
    return result == true;
  }
}
