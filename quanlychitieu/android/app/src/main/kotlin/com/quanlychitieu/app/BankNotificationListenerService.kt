package com.quanlychitieu.app

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.EventChannel
import java.text.Normalizer
import java.util.Locale
import java.util.UUID

/**
 * Lắng nghe thông báo từ các ứng dụng ngân hàng trong whitelist khi người dùng đã bật tính năng.
 */
class BankNotificationListenerService : NotificationListenerService() {

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        if (sbn == null) return
        val appContext = applicationContext
        if (!BankNotificationStore.isEnabled(appContext)) return

        val pkg = sbn.packageName ?: return
        if (pkg == packageName) return

        val allowedPackages = BankNotificationStore.getAllowedPackages(appContext)
        if (!allowedPackages.contains(pkg)) return

        val notification = sbn.notification ?: return
        if ((notification.flags and Notification.FLAG_GROUP_SUMMARY) != 0) return
        if ((notification.flags and Notification.FLAG_ONGOING_EVENT) != 0) return

        val extras = notification.extras ?: return
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim() ?: ""
        val body = (
            extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()
                ?.takeIf { it.isNotBlank() }
                ?: extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()
                    ?.takeIf { it.isNotBlank() }
                ?: extras.getCharSequence(Notification.EXTRA_SUB_TEXT)?.toString()
                    ?.takeIf { it.isNotBlank() }
                ?: ""
            ).trim()
        if (body.isEmpty()) return

        if (isPreliminaryNoise("$title\n$body")) return

        val eventId = UUID.randomUUID().toString()
        val receivedAtMs = sbn.postTime.takeIf { it > 0L } ?: System.currentTimeMillis()
        val event = BankNotificationEvent(
            eventId = eventId,
            packageName = pkg,
            title = title,
            body = body,
            receivedAtMs = receivedAtMs,
        )

        val added = BankNotificationStore.enqueue(appContext, event)
        if (!added) return

        val sink = eventSink
        if (sink != null && isAppInForeground) {
            val eventMap = event.toMap()
            Handler(Looper.getMainLooper()).post {
                eventSink?.success(eventMap)
            }
        } else {
            showPromptNotification(appContext, event)
        }
    }

    private fun isPreliminaryNoise(rawText: String): Boolean {
        val folded = foldBasicVietnamese(rawText)
        return folded.contains("otp") ||
            folded.contains("ma xac thuc") ||
            folded.contains("verification code")
    }

    private fun foldBasicVietnamese(input: String): String {
        val lower = input.lowercase(Locale.ROOT).replace('đ', 'd')
        val normalized = Normalizer.normalize(lower, Normalizer.Form.NFD)
        return COMBINING_MARKS_REGEX.replace(normalized, "")
    }

    private fun showPromptNotification(context: Context, event: BankNotificationEvent) {
        ensureNotificationChannel(context)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.POST_NOTIFICATIONS,
            ) != PackageManager.PERMISSION_GRANTED
        ) {
            return
        }

        val notifId = NOTIF_ID_BASE + (event.eventId.hashCode() and 0xFFFF)

        val openIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_SINGLE_TOP or
                Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(EXTRA_OPEN_ROUTE, ROUTE_PENDING_BANK_TX)
        }
        val contentPendingIntent = PendingIntent.getActivity(
            context,
            notifId,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val dismissIntent = Intent(context, BankNotificationActionReceiver::class.java).apply {
            action = BankNotificationActionReceiver.ACTION_DISMISS_BANK_TX
            putExtra(BankNotificationActionReceiver.EXTRA_EVENT_ID, event.eventId)
            putExtra(BankNotificationActionReceiver.EXTRA_NOTIF_ID, notifId)
        }
        val dismissPendingIntent = PendingIntent.getBroadcast(
            context,
            notifId,
            dismissIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val shortBankName = SHORT_BANK_NAMES[event.packageName]
        val notifTitle = if (shortBankName != null) {
            "Phát hiện thông báo $shortBankName"
        } else {
            "Phát hiện thông báo ngân hàng"
        }

        val builder = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(notifTitle)
            .setContentText("Chạm để kiểm tra và xác nhận thêm chi tiêu")
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setAutoCancel(true)
            .setContentIntent(contentPendingIntent)
            .addAction(0, "Bỏ qua", dismissPendingIntent)

        try {
            NotificationManagerCompat.from(context).notify(notifId, builder.build())
        } catch (_: SecurityException) {
            // Người dùng đã tắt quyền thông báo của ứng dụng.
        }
    }

    private fun ensureNotificationChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            ?: return
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            CHANNEL_NAME,
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "Gợi ý giao dịch chi tiêu từ thông báo ngân hàng"
        }
        manager.createNotificationChannel(channel)
    }

    companion object {
        @Volatile
        var eventSink: EventChannel.EventSink? = null

        @Volatile
        var isAppInForeground: Boolean = false

        const val ROUTE_PENDING_BANK_TX = "/pending-bank-tx"
        const val EXTRA_OPEN_ROUTE = "open_route"

        private const val CHANNEL_ID = "bank_capture_channel"
        private const val CHANNEL_NAME = "Gợi ý giao dịch ngân hàng"
        private const val NOTIF_ID_BASE = 2_000_000
        private val COMBINING_MARKS_REGEX = Regex("\\p{InCombiningDiacriticalMarks}+")

        private val SHORT_BANK_NAMES = mapOf(
            "com.tpb.mb.gprsandroid" to "TPBank",
            "com.mbmobile" to "MB Bank",
            "vn.com.techcombank.bb.app" to "Techcombank",
            "com.VCB" to "Vietcombank",
            "com.vnpay.bidv" to "BIDV",
            "com.vietinbank.ipay" to "VietinBank",
            "mobile.acb.com.vn" to "ACB",
            "com.vnpay.vpbankonline" to "VPBank",
            "com.vib.myvib2" to "VIB",
            "com.sacombank.mbanking" to "Sacombank",
            "com.vnpay.Agribank3g" to "Agribank",
            "vn.shb.mbanking" to "SHB",
            "com.vnpay.hdbank" to "HDBank",
            "com.ocb.omni" to "OCB",
            "com.mservice.momotransfer" to "MoMo",
            "vn.com.vng.zalopay" to "ZaloPay",
        )
    }
}
