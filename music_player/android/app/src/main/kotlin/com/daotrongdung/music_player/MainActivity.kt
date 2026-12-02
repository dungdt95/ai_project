package com.daotrongdung.music_player

import com.ryanheise.audioservice.AudioServiceFragmentActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : AudioServiceFragmentActivity() {
    companion object {
        // Một kênh cho cả tiến trình: AudioServiceFragmentActivity dùng FlutterEngine
        // chung sống lâu hơn Activity. Huỷ scope theo Activity sẽ cắt ngang lượt tải
        // đang chạy khi Activity bị tạo lại (xoay màn, hệ thống thu hồi...).
        @Volatile private var channel: YoutubeDlChannel? = null
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ch = channel ?: synchronized(MainActivity::class.java) {
            channel ?: YoutubeDlChannel(applicationContext).also { channel = it }
        }
        // Đăng ký lại handler trên messenger hiện tại (ghi đè handler cũ nếu có).
        ch.register(flutterEngine.dartExecutor.binaryMessenger)
    }
}
