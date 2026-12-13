package com.aiproject.appupdater

import android.content.Context
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import androidx.core.content.pm.PackageInfoCompat
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import java.io.File

class AppUpdaterPlugin : FlutterPlugin, MethodCallHandler {
    private lateinit var channel: MethodChannel
    private lateinit var applicationContext: Context

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        applicationContext = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, CHANNEL_NAME)
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
    }

    override fun onMethodCall(call: MethodCall, result: Result) {
        when (call.method) {
            "getAppInfo" -> handleGetAppInfo(result)
            "canInstallPackages" -> result.success(canInstallPackages())
            "openInstallPermissionSettings" -> result.success(openInstallPermissionSettings())
            "installApk" -> {
                val filePath = call.argument<String>("filePath")
                result.success(installApk(filePath))
            }
            else -> result.notImplemented()
        }
    }

    private fun handleGetAppInfo(result: Result) {
        try {
            val packageInfo = getPackageInfoCompat(applicationContext)
            val versionCode = PackageInfoCompat.getLongVersionCode(packageInfo).toInt()
            val info = mapOf(
                "packageName" to applicationContext.packageName,
                "versionName" to (packageInfo.versionName ?: ""),
                "versionCode" to versionCode,
                "cacheDir" to applicationContext.cacheDir.absolutePath,
                "filesDir" to applicationContext.filesDir.absolutePath,
                "supportedAbis" to Build.SUPPORTED_ABIS.toList(),
            )
            result.success(info)
        } catch (e: Exception) {
            result.error("APP_INFO_ERROR", e.message, null)
        }
    }

    private fun getPackageInfoCompat(context: Context): PackageInfo {
        val packageManager = context.packageManager
        val packageName = context.packageName
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.getPackageInfo(
                packageName,
                PackageManager.PackageInfoFlags.of(0),
            )
        } else {
            @Suppress("DEPRECATION")
            packageManager.getPackageInfo(packageName, 0)
        }
    }

    private fun canInstallPackages(): Boolean {
        return Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            applicationContext.packageManager.canRequestPackageInstalls()
    }

    private fun openInstallPermissionSettings(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return true
        }
        return try {
            val intent = Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:${applicationContext.packageName}"),
            ).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            applicationContext.startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun installApk(filePath: String?): Boolean {
        if (filePath.isNullOrBlank()) {
            return false
        }
        return try {
            val updatesDir = File(applicationContext.cacheDir, "app_updater")
            val updatesDirCanonical = updatesDir.canonicalPath
            val expectedPrefix = if (updatesDirCanonical.endsWith(File.separator)) {
                updatesDirCanonical
            } else {
                updatesDirCanonical + File.separator
            }

            val apkFile = File(filePath)
            if (!apkFile.exists() || !apkFile.isFile) {
                return false
            }

            val apkCanonical = apkFile.canonicalPath
            if (!apkCanonical.startsWith(expectedPrefix)) {
                return false
            }

            val authority = "${applicationContext.packageName}.app_updater.fileprovider"
            val contentUri = FileProvider.getUriForFile(applicationContext, authority, apkFile)

            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(contentUri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            applicationContext.startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    companion object {
        private const val CHANNEL_NAME = "com.aiproject.appupdater/methods"
    }
}
