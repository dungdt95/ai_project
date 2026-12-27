package com.quanlychitieu.app

import android.content.ComponentName
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.Settings
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private var methodChannel: MethodChannel? = null
    private var pendingRoute: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIntent(intent)
    }

    override fun onResume() {
        super.onResume()
        BankNotificationListenerService.isAppInForeground = true
    }

    override fun onPause() {
        BankNotificationListenerService.isAppInForeground = false
        super.onPause()
    }

    override fun onDestroy() {
        BankNotificationListenerService.eventSink = null
        BankNotificationListenerService.isAppInForeground = false
        methodChannel?.setMethodCallHandler(null)
        methodChannel = null
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            METHOD_CHANNEL,
        )
        methodChannel = channel

        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "isSupported" -> result.success(true)
                "isPermissionGranted" -> result.success(isNotificationListenerGranted())
                "openPermissionSettings" -> {
                    openSettingsIntent(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                    result.success(null)
                }
                "openAppDetailsSettings" -> {
                    val intent = Intent(
                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.parse("package:$packageName"),
                    )
                    openSettingsIntent(intent)
                    result.success(null)
                }
                "syncConfig" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    val packages = call.argument<List<String>>("packages")?.toSet() ?: emptySet()
                    BankNotificationStore.setEnabled(applicationContext, enabled)
                    BankNotificationStore.setAllowedPackages(applicationContext, packages)
                    result.success(null)
                }
                "drainQueue" -> result.success(BankNotificationStore.drainAll(applicationContext))
                "consumePendingRoute" -> {
                    val route = pendingRoute
                    pendingRoute = null
                    result.success(route)
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            EVENT_CHANNEL,
        ).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                BankNotificationListenerService.eventSink = events
            }

            override fun onCancel(arguments: Any?) {
                BankNotificationListenerService.eventSink = null
            }
        })
    }

    private fun handleIntent(intent: Intent?) {
        val route = intent?.getStringExtra(BankNotificationListenerService.EXTRA_OPEN_ROUTE)
        if (route == BankNotificationListenerService.ROUTE_PENDING_BANK_TX) {
            intent.removeExtra(BankNotificationListenerService.EXTRA_OPEN_ROUTE)
            val channel = methodChannel
            if (channel != null) {
                pendingRoute = null
                channel.invokeMethod("openRoute", route)
            } else {
                pendingRoute = route
            }
        }
    }

    private fun isNotificationListenerGranted(): Boolean {
        val flat = Settings.Secure.getString(
            contentResolver,
            "enabled_notification_listeners",
        ) ?: return false
        if (flat.isBlank()) return false
        return flat.split(":").any { item ->
            val component = ComponentName.unflattenFromString(item)
            component?.packageName == packageName
        } || flat.contains(packageName)
    }

    private fun openSettingsIntent(intent: Intent) {
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            startActivity(intent)
        } catch (_: Exception) {
            // Một số ROM có thể thiếu màn hình cài đặt chi tiết; bỏ qua an toàn.
        }
    }

    companion object {
        private const val METHOD_CHANNEL = "com.quanlychitieu.app/bank_capture"
        private const val EVENT_CHANNEL = "com.quanlychitieu.app/bank_capture_events"
    }
}
