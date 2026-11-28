package com.personal.jpstudy

import android.content.pm.PackageManager
import android.os.Build
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// audio_service yêu cầu Activity dùng chung FlutterEngine với dịch vụ nền.
class MainActivity : AudioServiceActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Android 13+: thông báo media của Nghe rảnh tay cần quyền POST_NOTIFICATIONS lúc chạy.
        // Dùng API của Activity (không thêm package). Trả về: đã có quyền hay chưa (trước khi hỏi).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "jpstudy/permissions")
            .setMethodCallHandler { call, result ->
                if (call.method != "requestNotifications") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
                    result.success(true)
                    return@setMethodCallHandler
                }
                val perm = android.Manifest.permission.POST_NOTIFICATIONS
                val granted = checkSelfPermission(perm) == PackageManager.PERMISSION_GRANTED
                if (!granted) requestPermissions(arrayOf(perm), 1001)
                result.success(granted)
            }
    }
}
