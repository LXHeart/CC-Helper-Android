package com.cchelper.app

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import androidx.core.content.pm.PackageInfoCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest
import kotlin.concurrent.thread

/** 只向 Android 安装器授权通过校验的本应用升级包。 */
internal object AppUpdateNative {
    fun attach(activity: Activity, messenger: BinaryMessenger) {
        var verified: File? = null
        MethodChannel(messenger, "cc_helper/app_update").setMethodCallHandler { call, result ->
            when (call.method) {
                "version" -> {
                    val info = activity.packageManager.getPackageInfo(activity.packageName, 0)
                    result.success(version(info))
                }
                "verify" -> {
                    verified = null
                    thread(name = "cc-apk-check") {
                        val apk = runCatching { verify(activity, call) }.getOrNull()
                        activity.runOnUiThread {
                            verified = apk
                            result.success(apk != null)
                        }
                    }
                }
                "install" -> {
                    val apk = verified
                    verified = null
                    if (apk == null || apk.nameWithoutExtension != call.arguments || !apk.isFile) {
                        result.error("invalid", "安装包需要重新校验", null)
                    } else {
                        try {
                            result.success(openInstaller(activity, apk))
                        } catch (_: Exception) {
                            result.error("installer", "无法打开系统安装器", null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun version(info: PackageInfo) =
        "${info.versionName}+${PackageInfoCompat.getLongVersionCode(info)}"

    @Suppress("DEPRECATION")
    private fun verify(activity: Activity, call: MethodCall): File? {
        val hash = call.argument<String>("sha256") ?: return null
        if (!hash.matches(Regex("[a-f0-9]{64}"))) return null
        val apk = File(activity.cacheDir, "updates/$hash.apk")
        val digest = MessageDigest.getInstance("SHA-256")
        apk.inputStream().use { input ->
            val buffer = ByteArray(64 * 1024)
            while (true) {
                val count = input.read(buffer)
                if (count == -1) break
                digest.update(buffer, 0, count)
            }
        }
        if (digest.digest().joinToString("") { "%02x".format(it) } != hash) return null

        val pm = activity.packageManager
        val flags = if (Build.VERSION.SDK_INT >= 28) PackageManager.GET_SIGNING_CERTIFICATES
                    else PackageManager.GET_SIGNATURES
        val current = pm.getPackageInfo(activity.packageName, flags)
        val next = pm.getPackageArchiveInfo(apk.path, flags) ?: return null
        if (next.packageName != current.packageName || next.versionName != call.argument<String>("version")) return null
        val nextCode = PackageInfoCompat.getLongVersionCode(next)
        if (nextCode != call.argument<Number>("versionCode")?.toLong() ||
            nextCode <= PackageInfoCompat.getLongVersionCode(current)) return null
        fun signers(info: PackageInfo) = if (Build.VERSION.SDK_INT >= 28) {
            info.signingInfo?.apkContentsSigners?.toSet()
        } else {
            info.signatures?.toSet()
        }
        val installed = signers(current)
        return apk.takeIf { !installed.isNullOrEmpty() && installed == signers(next) }
    }

    private fun openInstaller(activity: Activity, apk: File): String {
        if (!activity.packageManager.canRequestPackageInstalls()) {
            val uri = Uri.fromParts("package", activity.packageName, null)
            activity.startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, uri))
            return "permission"
        }
        val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.fileprovider", apk)
        activity.startActivity(Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        })
        return "installer"
    }
}
