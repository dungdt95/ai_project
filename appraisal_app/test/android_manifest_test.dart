import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Bản release chỉ dùng manifest `main`; quyền INTERNET ở manifest debug/profile
/// không có trong APK release → mọi gọi Gemini báo "không có mạng".
void main() {
  final manifest = File('android/app/src/main/AndroidManifest.xml')
      .readAsStringSync();

  test('manifest main (release) khai báo quyền INTERNET', () {
    expect(manifest, contains('android:name="android.permission.INTERNET"'));
  });

  test('manifest main khai báo quyền CAMERA', () {
    expect(manifest, contains('android:name="android.permission.CAMERA"'));
  });
}
