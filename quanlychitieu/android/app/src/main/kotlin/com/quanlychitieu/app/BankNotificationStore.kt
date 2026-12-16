package com.quanlychitieu.app

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.abs

data class BankNotificationEvent(
    val eventId: String,
    val packageName: String,
    val title: String,
    val body: String,
    val receivedAtMs: Long,
) {
    fun toJson(): JSONObject = JSONObject().apply {
        put("eventId", eventId)
        put("packageName", packageName)
        put("title", title)
        put("body", body)
        put("receivedAtMs", receivedAtMs)
    }

    fun toMap(): Map<String, Any> = mapOf(
        "eventId" to eventId,
        "packageName" to packageName,
        "title" to title,
        "body" to body,
        "receivedAtMs" to receivedAtMs,
    )

    companion object {
        fun fromJson(obj: JSONObject): BankNotificationEvent? {
            val eventId = obj.optString("eventId", "").trim()
            val packageName = obj.optString("packageName", "").trim()
            val body = obj.optString("body", "")
            if (eventId.isEmpty() || packageName.isEmpty() || body.isBlank()) {
                return null
            }
            return BankNotificationEvent(
                eventId = eventId,
                packageName = packageName,
                title = obj.optString("title", ""),
                body = body,
                receivedAtMs = obj.optLong("receivedAtMs", 0L),
            )
        }
    }
}

/**
 * Lưu cấu hình và hàng đợi thông báo ngân hàng trong SharedPreferences riêng.
 * Đồng bộ bằng [lock] để Service, BroadcastReceiver và MainActivity truy cập an toàn.
 */
object BankNotificationStore {
    private const val PREFS_NAME = "bank_capture_prefs"
    private const val KEY_ENABLED = "enabled"
    private const val KEY_ALLOWED_PACKAGES = "allowed_packages"
    private const val KEY_PENDING_QUEUE = "pending_queue"
    private const val MAX_QUEUE_SIZE = 100
    private const val DEDUPE_WINDOW_MS = 10_000L

    private val lock = Any()

    private fun prefs(context: Context) =
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    fun isEnabled(context: Context): Boolean = synchronized(lock) {
        prefs(context).getBoolean(KEY_ENABLED, false)
    }

    fun setEnabled(context: Context, enabled: Boolean) {
        synchronized(lock) {
            prefs(context).edit().putBoolean(KEY_ENABLED, enabled).commit()
        }
    }

    fun getAllowedPackages(context: Context): Set<String> = synchronized(lock) {
        val stored = prefs(context).getStringSet(KEY_ALLOWED_PACKAGES, null)
        stored?.toSet() ?: emptySet()
    }

    fun setAllowedPackages(context: Context, packages: Set<String>) {
        synchronized(lock) {
            prefs(context).edit().putStringSet(KEY_ALLOWED_PACKAGES, packages.toSet()).commit()
        }
    }

    /**
     * Thêm sự kiện vào cuối hàng đợi (tối đa 100 mục mới nhất).
     * Bỏ qua nếu đã có thông báo giống hệt (`packageName + title + body`) trong vòng 10 giây.
     */
    fun enqueue(context: Context, event: BankNotificationEvent): Boolean {
        synchronized(lock) {
            val list = readQueueLocked(context).toMutableList()
            val isDuplicate = list.any { existing ->
                existing.packageName == event.packageName &&
                    existing.title == event.title &&
                    existing.body == event.body &&
                    abs(event.receivedAtMs - existing.receivedAtMs) <= DEDUPE_WINDOW_MS
            }
            if (isDuplicate) return false

            list.add(event)
            val trimmed = if (list.size > MAX_QUEUE_SIZE) {
                list.subList(list.size - MAX_QUEUE_SIZE, list.size)
            } else {
                list
            }
            writeQueueLocked(context, trimmed)
            return true
        }
    }

    fun removeById(context: Context, eventId: String) {
        if (eventId.isEmpty()) return
        synchronized(lock) {
            val list = readQueueLocked(context)
            val filtered = list.filterNot { it.eventId == eventId }
            if (filtered.size != list.size) {
                writeQueueLocked(context, filtered)
            }
        }
    }

    fun drainAll(context: Context): List<Map<String, Any>> {
        synchronized(lock) {
            val list = readQueueLocked(context)
            if (list.isNotEmpty()) {
                prefs(context).edit().remove(KEY_PENDING_QUEUE).commit()
            }
            return list.map { it.toMap() }
        }
    }

    private fun readQueueLocked(context: Context): List<BankNotificationEvent> {
        val raw = prefs(context).getString(KEY_PENDING_QUEUE, null) ?: return emptyList()
        if (raw.isBlank()) return emptyList()
        return try {
            val array = JSONArray(raw)
            val result = ArrayList<BankNotificationEvent>(array.length())
            for (i in 0 until array.length()) {
                val obj = array.optJSONObject(i) ?: continue
                BankNotificationEvent.fromJson(obj)?.let { result.add(it) }
            }
            result
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun writeQueueLocked(context: Context, items: List<BankNotificationEvent>) {
        val array = JSONArray()
        for (item in items) {
            array.put(item.toJson())
        }
        prefs(context).edit().putString(KEY_PENDING_QUEUE, array.toString()).commit()
    }
}
