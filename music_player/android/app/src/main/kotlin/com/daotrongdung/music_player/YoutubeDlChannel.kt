package com.daotrongdung.music_player

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Log
import com.yausername.ffmpeg.FFmpeg
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLRequest
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import java.io.File
import java.util.Collections

/**
 * Cầu nối Flutter <-> yt-dlp/FFmpeg (youtubedl-android).
 * Mọi việc nặng chạy trên Dispatchers.IO; kết quả/sự kiện được đưa về main thread.
 */
class YoutubeDlChannel(private val context: Context) {
    companion object {
        private const val TAG = "YoutubeDlChannel"
        private const val METHOD_CHANNEL = "com.daotrongdung.music_player/ytdlp"
        private const val EVENT_CHANNEL = "com.daotrongdung.music_player/ytdlp_progress"
    }

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val mainHandler = Handler(Looper.getMainLooper())
    private var eventSink: EventChannel.EventSink? = null

    // Các taskId đã bị yêu cầu huỷ: yt-dlp có thể báo lỗi thường thay vì CanceledException.
    private val cancelledTasks: MutableSet<String> = Collections.synchronizedSet(mutableSetOf())

    // Init một lần; mọi lệnh khác await kết quả này.
    private val initJob: Deferred<Unit> = scope.async {
        YoutubeDL.getInstance().init(context)
        FFmpeg.getInstance().init(context)
    }

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, METHOD_CHANNEL).setMethodCallHandler(::onMethodCall)
        EventChannel(messenger, EVENT_CHANNEL).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                eventSink = events
            }

            override fun onCancel(arguments: Any?) {
                eventSink = null
            }
        })
    }

    fun dispose() {
        eventSink = null
        scope.cancel()
    }

    private fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "downloadAudio" -> {
                val url = call.argument<String>("url")
                val outputDir = call.argument<String>("outputDir")
                val taskId = call.argument<String>("taskId")
                if (url == null || outputDir == null || taskId == null) {
                    result.error("DOWNLOAD_FAILED", "Thiếu tham số url/outputDir/taskId", null)
                    return
                }
                downloadAudio(url, outputDir, taskId, call.argument<String>("videoId"), result)
            }
            "cancelDownload" -> {
                val taskId = call.argument<String>("taskId")
                if (taskId == null) {
                    result.error("DOWNLOAD_FAILED", "Thiếu taskId", null)
                    return
                }
                cancelledTasks.add(taskId)
                // destroyProcessById có thể chặn ngắn; không chạy trên main thread.
                scope.launch {
                    val ok = YoutubeDL.getInstance().destroyProcessById(taskId)
                    postResult { result.success(ok) }
                }
            }
            "updateYtDlp" -> runCommand(result) {
                val status = YoutubeDL.getInstance()
                    .updateYoutubeDL(context, YoutubeDL.UpdateChannel._STABLE)
                status?.name ?: "ALREADY_UP_TO_DATE"
            }
            "version" -> runCommand(result) {
                YoutubeDL.getInstance().version(context)
            }
            else -> result.notImplemented()
        }
    }

    /** Chạy [block] sau khi init xong, trả kết quả về main thread. */
    private fun runCommand(result: MethodChannel.Result, block: () -> String?) {
        scope.launch {
            try {
                awaitInit()
                val value = block()
                postResult { result.success(value) }
            } catch (e: InitFailure) {
                postResult { result.error("INIT_FAILED", e.message, null) }
            } catch (e: CancellationException) {
                throw e
            } catch (e: Throwable) {
                Log.w(TAG, "command failed", e)
                postResult { result.error("COMMAND_FAILED", e.message ?: e.javaClass.simpleName, null) }
            }
        }
    }

    private fun downloadAudio(
        url: String,
        outputDir: String,
        taskId: String,
        videoId: String?,
        result: MethodChannel.Result,
    ) {
        scope.launch {
            val dir = File(outputDir)
            val startedAt = System.currentTimeMillis()
            // Dọn file dở dang TRƯỚC khi báo lỗi: sau khi nhận lỗi, Dart có thể fallback
            // sang engine khác ghi file cùng mẫu tên `.<videoId>.` — dọn muộn sẽ xoá nhầm.
            fun cleanup() {
                if (videoId != null) cleanupPartial(dir, videoId, startedAt)
            }
            try {
                awaitInit()
                // taskId là duy nhất mỗi lần tải: người dùng có thể đã huỷ trong lúc
                // chờ init (lần đầu mất vài giây) — không được xoá cờ đó. Cờ còn đó nên
                // nhánh catch bên dưới sẽ trả CANCELLED.
                if (cancelledTasks.contains(taskId)) throw IllegalStateException("cancelled")
                dir.mkdirs()

                val request = YoutubeDLRequest(url).apply {
                    addOption("--no-playlist")
                    addOption("-f", "bestaudio[ext=m4a]/bestaudio")
                    addOption("-x")
                    addOption("--audio-format", "m4a")
                    addOption("-o", "${dir.absolutePath}/%(title).80B.%(id)s.%(ext)s")
                    addOption("--no-mtime")
                    // --print ngầm bật chế độ yên lặng; --progress giữ lại dòng tiến độ.
                    addOption("--progress")
                    addOption("--print", "after_move:filepath")
                }

                var lastProgress = -1f
                val response = YoutubeDL.getInstance().execute(request, taskId) { progress, eta, _ ->
                    // progress là 0..100, âm khi chưa có số liệu.
                    if (progress >= 0f && progress != lastProgress) {
                        lastProgress = progress
                        sendProgress(taskId, (progress / 100f).coerceIn(0f, 1f), eta)
                    }
                }

                val path = findOutputFile(response.out, dir, videoId, startedAt)
                    ?: throw IllegalStateException("Không tìm thấy file âm thanh sau khi tải")
                postResult { result.success(path) }
            } catch (e: InitFailure) {
                postResult { result.error("INIT_FAILED", e.message, null) }
            } catch (e: CancellationException) {
                cleanup()
                postResult { result.error("CANCELLED", "Đã huỷ", null) }
                throw e
            } catch (e: Throwable) {
                cleanup()
                if (e is YoutubeDL.CanceledException || cancelledTasks.contains(taskId)) {
                    postResult { result.error("CANCELLED", "Đã huỷ", null) }
                } else {
                    Log.w(TAG, "download failed", e)
                    postResult {
                        result.error("DOWNLOAD_FAILED", e.message ?: e.javaClass.simpleName, null)
                    }
                }
            } finally {
                cancelledTasks.remove(taskId)
            }
        }
    }

    /** Huỷ/lỗi: xoá file dở dang (.part, .ytdl, file gốc chưa convert…) của lần tải này. */
    private fun cleanupPartial(dir: File, videoId: String, startedAt: Long) {
        try {
            dir.listFiles { f ->
                f.isFile && f.name.contains(".$videoId.") && f.lastModified() >= startedAt - 5_000
            }?.forEach { if (!it.delete()) Log.w(TAG, "Không xoá được ${it.name}") }
        } catch (e: Throwable) {
            Log.w(TAG, "cleanup failed", e)
        }
    }

    /** Ưu tiên đường dẫn do yt-dlp in ra; không có thì quét thư mục theo videoId. */
    private fun findOutputFile(stdout: String?, dir: File, videoId: String?, startedAt: Long): String? {
        stdout?.lineSequence()
            ?.map { it.trim() }
            ?.lastOrNull { it.startsWith("/") && File(it).isFile }
            ?.let { return it }

        if (videoId == null) return null
        return dir.listFiles { f ->
            f.isFile && f.name.contains(".$videoId.") && f.name.endsWith(".m4a") &&
                f.lastModified() >= startedAt - 5_000
        }?.maxByOrNull { it.lastModified() }?.absolutePath
    }

    private class InitFailure(cause: Throwable) :
        Exception(cause.message ?: "Khởi tạo yt-dlp thất bại", cause)

    private suspend fun awaitInit() {
        try {
            initJob.await()
        } catch (e: CancellationException) {
            throw e
        } catch (e: Throwable) {
            Log.w(TAG, "init failed", e)
            throw InitFailure(e)
        }
    }

    private fun sendProgress(taskId: String, progress: Float, etaSec: Long) {
        mainHandler.post {
            eventSink?.success(
                mapOf("taskId" to taskId, "progress" to progress.toDouble(), "etaSec" to etaSec)
            )
        }
    }

    private fun postResult(block: () -> Unit) {
        mainHandler.post(block)
    }
}
