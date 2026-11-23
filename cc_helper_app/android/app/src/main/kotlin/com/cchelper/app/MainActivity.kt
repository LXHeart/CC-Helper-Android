package com.cchelper.app

import android.content.Intent
import android.net.Uri
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * 主 Activity。
 *
 * ⚠️ **批 5 增补 · 唯一职责**：承接 Dart 侧的「去系统设置开启麦克风」跳转
 *   （CHAT-AC-27：拒绝 RECORD_AUDIO 后**就地引导**前往系统设置开启）。
 *
 * 【通道口径】（与 Dart 侧 `lib/chat/voice_permission.dart` **同名同方法**）
 *   · 通道名：`cc_helper/app_settings`
 *   · 方法名：`open`（无参）→ 返回 `true` = 已发起跳转 / `false` = **跳不动**
 *     （Dart 侧据此显示**手动路径**文案，不谎报已跳转）。
 *   · 目标页：`Settings.ACTION_APPLICATION_DETAILS_SETTINGS` + `package:` URI
 *     （本应用详情页 → 用户可在其中开麦克风权限）。
 *
 * 【边界】
 *   · **只加这一个最小 handler**：不动 Manifest（RECORD_AUDIO 批 0 已声明）、
 *     不动其他 Kotlin / Gradle 配置；
 *   · 跳不动（如设备无该设置页）→ 如实返回 `false`，**不崩**。
 */
class MainActivity : FlutterActivity() {

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL_APP_SETTINGS)
            .setMethodCallHandler { call, result ->
                if (call.method != METHOD_OPEN) {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                result.success(openAppDetailsSettings())
            }
    }

    /**
     * 打开本应用的系统详情设置页。
     *
     * @return `true` = 已发起跳转；`false` = **跳不动**（调用方据此给手动路径）。
     */
    private fun openAppDetailsSettings(): Boolean {
        return try {
            val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                data = Uri.fromParts("package", packageName, null)
            }
            startActivity(intent)
            true
        } catch (error: Exception) {
            // 跳不动就**如实返回 false**（不崩、不谎报）。
            false
        }
    }

    private companion object {
        /** 通道名（与 Dart 侧 `kAppSettingsChannel` 一致）。 */
        const val CHANNEL_APP_SETTINGS = "cc_helper/app_settings"

        /** 方法名（与 Dart 侧调用一致）。 */
        const val METHOD_OPEN = "open"
    }
}
