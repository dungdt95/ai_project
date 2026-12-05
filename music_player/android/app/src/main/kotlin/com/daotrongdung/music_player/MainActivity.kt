package com.daotrongdung.music_player

import android.view.WindowManager
import com.ryanheise.audioservice.AudioServiceFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

class MainActivity : AudioServiceFragmentActivity() {
    companion object {
        // Một kênh cho cả tiến trình: AudioServiceFragmentActivity dùng FlutterEngine
        // chung sống lâu hơn Activity. Huỷ scope theo Activity sẽ cắt ngang lượt tải
        // đang chạy khi Activity bị tạo lại (xoay màn, hệ thống thu hồi...).
        @Volatile private var channel: YoutubeDlChannel? = null
        private const val SCREEN_CHANNEL = "com.daotrongdung.music_player/screen"
        private const val AUDIO_TOOLS_CHANNEL = "com.daotrongdung.music_player/audio_tools"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ch = channel ?: synchronized(MainActivity::class.java) {
            channel ?: YoutubeDlChannel(applicationContext).also { channel = it }
        }
        // Đăng ký lại handler trên messenger hiện tại (ghi đè handler cũ nếu có).
        ch.register(flutterEngine.dartExecutor.binaryMessenger)

        // Chuyển nhạc của app ra thư mục Music công cộng (MediaStore).
        MediaExportChannel(applicationContext).register(flutterEngine.dartExecutor.binaryMessenger)

        // Giữ sáng màn hình khi người dùng đang xem lời Karaoke hoặc Bắt nhịp tay.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SCREEN_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "setKeepScreenOn") {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    runOnUiThread {
                        if (enabled) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                        result.success(null)
                    }
                } else {
                    result.notImplemented()
                }
            }

        // Cắt file nhạc .m4a thành từng khúc 60s cho AI Karaoke chính xác cả bài.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, AUDIO_TOOLS_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "splitAudioChunks") {
                    val filePath = call.argument<String>("filePath")
                    val outputDir = call.argument<String>("outputDir")
                    val chunkSeconds = call.argument<Int>("chunkSeconds") ?: 60
                    if (filePath == null || outputDir == null) {
                        result.error("INVALID_ARGS", "Thiếu filePath/outputDir", null)
                        return@setMethodCallHandler
                    }
                    thread {
                        try {
                            val chunks = AudioChunkerNative.splitToChunks(
                                filePath = filePath,
                                outputDir = outputDir,
                                chunkSeconds = chunkSeconds,
                            )
                            runOnUiThread { result.success(chunks) }
                        } catch (e: Throwable) {
                            runOnUiThread {
                                result.error("SPLIT_FAILED", e.message ?: "Lỗi cắt file", null)
                            }
                        }
                    }
                } else if (call.method == "cutAudioRange") {
                    val filePath = call.argument<String>("filePath")
                    val outPath = call.argument<String>("outPath")
                    val startMs = call.argument<Number>("startMs")?.toLong()
                    val endMs = call.argument<Number>("endMs")?.toLong()
                    if (filePath == null || outPath == null || startMs == null || endMs == null) {
                        result.error("INVALID_ARGS", "Thiếu filePath/outPath/startMs/endMs", null)
                        return@setMethodCallHandler
                    }
                    thread {
                        try {
                            val clip = AudioChunkerNative.cutRange(filePath, startMs, endMs, outPath)
                            runOnUiThread { result.success(clip) }
                        } catch (e: Throwable) {
                            runOnUiThread {
                                result.error("CUT_FAILED", e.message ?: "Lỗi cắt đoạn", null)
                            }
                        }
                    }
                } else {
                    result.notImplemented()
                }
            }
    }
}
