package com.daotrongdung.music_player

import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import java.io.File
import java.nio.ByteBuffer

/**
 * Cắt file âm thanh (.m4a / MP4-AAC) thành từng đoạn [chunkSeconds] giây
 * bằng MediaExtractor + MediaMuxer native của Android (không cần giải mã/nén lại,
 * chạy xong trong < 0.5 giây và trả mốc offsetMs chính xác từng khung âm thanh).
 */
object AudioChunkerNative {
    /**
     * Cắt đoạn [startMs, endMs) của file AAC/m4a ra [outPath] (không nén lại).
     * Trả `path`, `actualStartMs` (thời điểm sample đầu tiên thật sự được ghi — AAC chỉ
     * cắt được ở ranh giới khung nên có thể lệch nhẹ so với startMs) và `durationMs`;
     * null nếu không phải AAC hoặc không ghi được sample nào (Dart sẽ dùng dự phòng cả file).
     */
    fun cutRange(
        filePath: String,
        startMs: Long,
        endMs: Long,
        outPath: String,
    ): Map<String, Any>? {
        if (endMs <= startMs) return null
        val outFile = File(outPath)
        outFile.parentFile?.mkdirs()
        val extractor = MediaExtractor()
        var ok = false
        try {
            extractor.setDataSource(filePath)
            var audioTrack = -1
            var format: MediaFormat? = null
            for (i in 0 until extractor.trackCount) {
                val f = extractor.getTrackFormat(i)
                val mime = f.getString(MediaFormat.KEY_MIME) ?: ""
                if (mime.startsWith("audio/")) {
                    audioTrack = i
                    format = f
                    break
                }
            }
            if (audioTrack < 0 || format == null) return null
            val mime = format.getString(MediaFormat.KEY_MIME) ?: ""
            if (!mime.contains("mp4a") && !mime.contains("aac")) return null

            extractor.selectTrack(audioTrack)
            val startUs = startMs * 1000L
            val endUs = endMs * 1000L
            val maxBufSize = if (format.containsKey(MediaFormat.KEY_MAX_INPUT_SIZE)) {
                format.getInteger(MediaFormat.KEY_MAX_INPUT_SIZE).coerceAtLeast(256 * 1024)
            } else {
                256 * 1024
            }
            val buffer = ByteBuffer.allocate(maxBufSize)
            val info = MediaCodec.BufferInfo()
            extractor.seekTo(startUs, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)

            val muxer = MediaMuxer(outFile.absolutePath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            var started = false
            var firstPtsUs = -1L
            var lastPtsUs = -1L
            try {
                val muxTrack = muxer.addTrack(format)
                muxer.start()
                started = true
                while (true) {
                    val sampleSize = extractor.readSampleData(buffer, 0)
                    if (sampleSize < 0) break
                    val pts = extractor.sampleTime
                    if (pts >= endUs) break
                    if (firstPtsUs < 0L) firstPtsUs = pts
                    lastPtsUs = pts

                    info.offset = 0
                    info.size = sampleSize
                    info.presentationTimeUs = (pts - firstPtsUs).coerceAtLeast(0L)
                    info.flags = extractor.sampleFlags
                    muxer.writeSampleData(muxTrack, buffer, info)
                    extractor.advance()
                }
            } finally {
                if (started) {
                    try {
                        muxer.stop()
                    } catch (_: Throwable) {
                    }
                }
                muxer.release()
            }

            if (firstPtsUs < 0L || !outFile.exists() || outFile.length() == 0L) return null
            ok = true
            return mapOf(
                "path" to outFile.absolutePath,
                "actualStartMs" to (firstPtsUs / 1000L).toInt(),
                "durationMs" to ((lastPtsUs - firstPtsUs).coerceAtLeast(1_000L) / 1000L).toInt(),
            )
        } finally {
            extractor.release()
            if (!ok) outFile.delete()
        }
    }

    fun splitToChunks(
        filePath: String,
        outputDir: String,
        chunkSeconds: Int = 60,
    ): List<Map<String, Any>> {
        val outDir = File(outputDir).apply { mkdirs() }
        val extractor = MediaExtractor()
        val result = mutableListOf<Map<String, Any>>()

        try {
            extractor.setDataSource(filePath)
            var audioTrack = -1
            var format: MediaFormat? = null
            for (i in 0 until extractor.trackCount) {
                val f = extractor.getTrackFormat(i)
                val mime = f.getString(MediaFormat.KEY_MIME) ?: ""
                if (mime.startsWith("audio/")) {
                    audioTrack = i
                    format = f
                    break
                }
            }
            if (audioTrack < 0 || format == null) return emptyList()

            val mime = format.getString(MediaFormat.KEY_MIME) ?: ""
            // MediaMuxer MPEG_4 hỗ trợ tốt AAC/MP4 (m4a). Các định dạng khác trả rỗng để Dart fallback.
            if (!mime.contains("mp4a") && !mime.contains("aac")) return emptyList()

            val durationUs = if (format.containsKey(MediaFormat.KEY_DURATION)) {
                format.getLong(MediaFormat.KEY_DURATION)
            } else {
                0L
            }
            if (durationUs <= 0L) return emptyList()

            extractor.selectTrack(audioTrack)
            val chunkUs = chunkSeconds * 1_000_000L
            val maxBufSize = if (format.containsKey(MediaFormat.KEY_MAX_INPUT_SIZE)) {
                format.getInteger(MediaFormat.KEY_MAX_INPUT_SIZE).coerceAtLeast(256 * 1024)
            } else {
                256 * 1024
            }
            val buffer = ByteBuffer.allocate(maxBufSize)
            val info = MediaCodec.BufferInfo()

            var chunkIndex = 0
            var startUs = 0L
            while (startUs < durationUs) {
                val endUs = minOf(startUs + chunkUs, durationUs)
                val outFile = File(outDir, "chunk_${chunkIndex}.m4a")
                val muxer = MediaMuxer(outFile.absolutePath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
                var started = false
                var firstPtsUs = -1L
                var lastPtsUs = -1L

                try {
                    val muxTrack = muxer.addTrack(format)
                    muxer.start()
                    started = true

                    extractor.seekTo(startUs, MediaExtractor.SEEK_TO_CLOSEST_SYNC)
                    while (true) {
                        val sampleSize = extractor.readSampleData(buffer, 0)
                        if (sampleSize < 0) break
                        val pts = extractor.sampleTime
                        if (pts >= endUs && firstPtsUs >= 0L) break
                        if (firstPtsUs < 0L) firstPtsUs = pts
                        lastPtsUs = pts

                        info.offset = 0
                        info.size = sampleSize
                        info.presentationTimeUs = (pts - firstPtsUs).coerceAtLeast(0L)
                        info.flags = extractor.sampleFlags
                        muxer.writeSampleData(muxTrack, buffer, info)
                        extractor.advance()
                    }
                } finally {
                    if (started) {
                        try {
                            muxer.stop()
                        } catch (_: Throwable) {
                        }
                    }
                    muxer.release()
                }

                if (firstPtsUs >= 0L && outFile.exists() && outFile.length() > 0L) {
                    val actualDurMs = ((lastPtsUs - firstPtsUs).coerceAtLeast(1_000_000L) / 1000L).toInt()
                    result.add(
                        mapOf(
                            "path" to outFile.absolutePath,
                            "offsetMs" to (firstPtsUs / 1000L).toInt(),
                            "durationMs" to actualDurMs,
                        )
                    )
                } else {
                    outFile.delete()
                }

                startUs = endUs
                chunkIndex++
            }
            return result
        } finally {
            extractor.release()
        }
    }
}
