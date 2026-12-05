package com.daotrongdung.music_player

import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import java.io.File

/**
 * Chép file nhạc của app ra thư mục công cộng `Music/MusicPlayer/` qua MediaStore
 * (Android 10+, không cần quyền ghi). Việc chép chạy trên Dispatchers.IO, kết quả
 * trả về main thread.
 *
 * Mã lỗi cố định: UNSUPPORTED, SOURCE_MISSING, WRITE_FAILED, INVALID_ARGS.
 */
class MediaExportChannel(private val context: Context) {
    companion object {
        private const val TAG = "MediaExportChannel"
        private const val METHOD_CHANNEL = "music_player/media_export"
        private const val RELATIVE_PATH = "Music/MusicPlayer"
    }

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val mainHandler = Handler(Looper.getMainLooper())

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, METHOD_CHANNEL).setMethodCallHandler(::onMethodCall)
    }

    private fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "exportAudio") {
            result.notImplemented()
            return
        }
        val srcPath = call.argument<String>("srcPath")
        val displayName = call.argument<String>("displayName")
        val mimeType = call.argument<String>("mimeType")
        if (srcPath == null || displayName == null || mimeType == null) {
            result.error("INVALID_ARGS", "Thiếu srcPath/displayName/mimeType", null)
            return
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            result.error("UNSUPPORTED", "Cần Android 10 trở lên", null)
            return
        }
        scope.launch {
            try {
                val path = exportAudio(srcPath, displayName, mimeType)
                mainHandler.post { result.success(path) }
            } catch (e: ExportException) {
                mainHandler.post { result.error(e.code, e.message, null) }
            } catch (e: Throwable) {
                Log.w(TAG, "export failed", e)
                mainHandler.post {
                    result.error("WRITE_FAILED", e.message ?: e.javaClass.simpleName, null)
                }
            }
        }
    }

    private class ExportException(val code: String, message: String) : Exception(message)

    /** Trả đường dẫn tuyệt đối (cột DATA) của bản ghi vừa tạo. */
    private fun exportAudio(srcPath: String, displayName: String, mimeType: String): String {
        val src = File(srcPath)
        if (!src.isFile) throw ExportException("SOURCE_MISSING", "Không tìm thấy file nguồn")

        val resolver = context.contentResolver
        val collection = MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        val values = ContentValues().apply {
            put(MediaStore.Audio.Media.DISPLAY_NAME, displayName)
            put(MediaStore.Audio.Media.MIME_TYPE, mimeType)
            put(MediaStore.Audio.Media.RELATIVE_PATH, RELATIVE_PATH)
            put(MediaStore.Audio.Media.IS_PENDING, 1)
        }
        val uri: Uri = resolver.insert(collection, values)
            ?: throw ExportException("WRITE_FAILED", "Không tạo được bản ghi MediaStore")

        try {
            val out = resolver.openOutputStream(uri)
                ?: throw ExportException("WRITE_FAILED", "Không mở được luồng ghi")
            out.use { o -> src.inputStream().use { it.copyTo(o) } }

            val done = ContentValues().apply { put(MediaStore.Audio.Media.IS_PENDING, 0) }
            resolver.update(uri, done, null, null)

            resolver.query(uri, arrayOf(MediaStore.Audio.Media.DATA), null, null, null)?.use { c ->
                if (c.moveToFirst()) {
                    val data = c.getString(0)
                    if (!data.isNullOrEmpty()) return data
                }
            }
            throw ExportException("WRITE_FAILED", "Không đọc được đường dẫn file mới")
        } catch (e: Throwable) {
            // Xoá bản ghi dở để không để lại file rỗng/pending trong thư mục Music.
            try {
                resolver.delete(uri, null, null)
            } catch (d: Throwable) {
                Log.w(TAG, "cleanup failed", d)
            }
            throw e
        }
    }
}
