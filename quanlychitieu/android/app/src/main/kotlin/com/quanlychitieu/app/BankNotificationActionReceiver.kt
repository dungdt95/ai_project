package com.quanlychitieu.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.core.app.NotificationManagerCompat

/**
 * Xử lý nút "Bỏ qua" trên thông báo gợi ý giao dịch ngân hàng.
 */
class BankNotificationActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action != ACTION_DISMISS_BANK_TX) return

        val eventId = intent.getStringExtra(EXTRA_EVENT_ID)
        val notifId = intent.getIntExtra(EXTRA_NOTIF_ID, -1)

        if (!eventId.isNullOrEmpty()) {
            BankNotificationStore.removeById(context.applicationContext, eventId)
        }
        if (notifId != -1) {
            NotificationManagerCompat.from(context.applicationContext).cancel(notifId)
        }
    }

    companion object {
        const val ACTION_DISMISS_BANK_TX = "com.quanlychitieu.app.ACTION_DISMISS_BANK_TX"
        const val EXTRA_EVENT_ID = "event_id"
        const val EXTRA_NOTIF_ID = "notif_id"
    }
}
