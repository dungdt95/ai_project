import 'dart:io';
import 'package:flutter/foundation.dart';

/// `true` khi chạy trên hệ điều hành desktop (Windows, Linux, macOS).
bool get isDesktopPlatform =>
    !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

/// `true` khi chạy trên thiết bị di động (Android, iOS).
bool get isMobilePlatform => !kIsWeb && (Platform.isAndroid || Platform.isIOS);
