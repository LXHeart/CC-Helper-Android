package com.cchelper.app

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import com.cchelper.app.notify.TodoAlarmNative
import com.cchelper.app.widget.CcWidgetProvider
import com.cchelper.app.widget.WidgetProjectionNative
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.nio.charset.StandardCharsets

/**
 * 主 Activity。
 *
 * ⚠️ **批 5 增补 · 唯一职责**：承接 Dart 侧的「去系统设置开启麦克风」跳转
 *   （CHAT-AC-27：拒绝 RECORD_AUDIO 后**就地引导**前往系统设置开启）。
 *
 * ⚠️ **批 7 增补 · 第二个职责**：承接 Dart 侧的「SAF 文件保存」通道
 *   （AF-5 三通道之三；导出备份落到用户自选文件）。
 *
 * 【通道一：系统设置跳转】（与 Dart 侧 `lib/chat/voice_permission.dart` **同名同方法**）
 *   · 通道名：`cc_helper/app_settings`
 *   · 方法名：`open`（无参）→ 返回 `true` = 已发起跳转 / `false` = **跳不动**
 *     （Dart 侧据此显示**手动路径**文案，不谎报已跳转）。
 *   · 目标页：`Settings.ACTION_APPLICATION_DETAILS_SETTINGS` + `package:` URI
 *     （本应用详情页 → 用户可在其中开麦克风权限）。
 *
 * 【通道二：SAF 文档保存】（与 Dart 侧 `lib/storage/backup.dart` **同名同方法**）
 *   · 通道名：`cc_helper/saf_document`
 *   · 方法名：`createDocument` → 入参 `{fileName: String, content: String}`
 *     → 返回 `true` = **已写进用户选的文件** / `false` = **没写成**
 *     （用户取消 / 系统文件 UI 不可用 / 写失败 → 一律 `false`，**不谎报成功**）。
 *   · 机制：`Intent.ACTION_CREATE_DOCUMENT`（系统文件 UI）→ 拿回 `Uri` →
 *     用 `ContentResolver` 写入 UTF-8 字节 → `true`。
 *   · ⚠️ **零新增依赖**（不引 SAF 插件包；pubspec 依赖表零变更）。
 *   · ⚠️ **不需要权限**：`ACTION_CREATE_DOCUMENT` 自带授权，写的是用户自己选的文件。
 *
 * 【边界】
 *   · **只加这两个最小 handler**：不动 Manifest（SAF 无需权限）、不动其他
 *     Kotlin / Gradle 配置、不改 minSdk/target；
 *   · 跳不动（如设备无该设置页）→ 如实返回 `false`，**不崩**；
 *   · SAF 走不通 → 如实返回 `false`，**不崩、不谎报**。
 */
class MainActivity : FlutterActivity() {

    /** 待写入的文档内容（发起 SAF 时暂存；结果回来后写进用户选的文件）。 */
    private var pendingDocumentContent: String? = null

    /** 待回复的 Dart 调用（发起 SAF 时暂存；结果回来后回 `true` / `false`）。 */
    private var pendingDocumentResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // ⚠️ **批 9 S4 · 第三个职责**：todo 提醒的自建 alarm 桥（schedule/cancel/
        //   configure/canScheduleExactAlarms）。headless 引擎侧由
        //   `TodoAlarmNative.startHeadless` 另行挂同一处理器（DND 顺延路径）。
        TodoAlarmNative.attachAlarmChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        // ⚠️ **批 9 S6 · 第四个职责**：桌面小组件投影通道（commit/configureHeadless/
        //   consumeLaunchTarget/openModule）。冷启动 intent 里带的 widget 深链
        //   目标在此暂存（Dart 引擎就绪后经 consumeLaunchTarget 取走）。
        WidgetProjectionNative.attachMainChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        consumeWidgetTargetFromIntent(intent)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL_APP_SETTINGS)
            .setMethodCallHandler { call, result ->
                if (call.method != METHOD_OPEN) {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                result.success(openAppDetailsSettings())
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL_SAF_DOCUMENT)
            .setMethodCallHandler { call, result ->
                if (call.method != METHOD_CREATE_DOCUMENT) {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                handleCreateDocument(call, result)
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

    /**
     * SAF 文档保存（发起系统文件 UI）。
     *
     * ⚠️ **不排队**：已有一次未完成的保存 → 这次**如实回 false**（不覆盖上一次）。
     */
    private fun handleCreateDocument(call: MethodCall, result: MethodChannel.Result) {
        val content = call.argument<String>("content")
        if (content == null) {
            // 没有内容 → **如实失败**（不写空文件）。
            result.success(false)
            return
        }
        val fileName = call.argument<String>("fileName")
            ?.takeIf { it.isNotBlank() }
            ?: DEFAULT_DOCUMENT_NAME
        if (pendingDocumentResult != null) {
            // 已有一次未完成的保存 → 本次不排队（如实失败）。
            result.success(false)
            return
        }
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = MIME_JSON
            putExtra(Intent.EXTRA_TITLE, fileName)
            addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
        }
        pendingDocumentContent = content
        pendingDocumentResult = result
        try {
            startActivityForResult(intent, REQUEST_CREATE_DOCUMENT)
        } catch (error: Exception) {
            // 系统文件 UI 起不来 → **如实失败**（不留悬空的待回复调用）。
            pendingDocumentContent = null
            pendingDocumentResult = null
            result.success(false)
        }
    }

    /**
     * 系统文件 UI 的结果回调。
     *
     * ⚠️ **必须先 `super`**（Flutter 插件的结果分发走父类）。
     */
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQUEST_CREATE_DOCUMENT) return
        val result = pendingDocumentResult
        val content = pendingDocumentContent
        pendingDocumentResult = null
        pendingDocumentContent = null
        if (result == null) return
        if (resultCode != Activity.RESULT_OK) {
            // 用户取消 → **如实失败**。
            result.success(false)
            return
        }
        val uri = data?.data
        if (uri == null) {
            result.success(false)
            return
        }
        // ⚠️ **批 7 · F10：写盘挪到后台线程**。
        //   备份 JSON 可达数 MB（长 JSON 场景 · AF-5）→ 在主线程同步写
        //   → **掉帧 / ANR 风险**（系统文件 UI 回来这一帧最容易卡）。
        //   → 后台线程写 → **回主线程**回结果（MethodChannel 的结果必须在主线程回）。
        val payload = content ?: ""
        Thread({
            val ok = writeDocument(uri, payload)
            runOnUiThread { result.success(ok) }
        }, "cc-helper-saf-write").start()
    }

    /**
     * 把内容写进用户选的文件。
     *
     * ⚠️ **在后台线程调用**（批 7 · F10）——长 JSON 同步写会卡主线程。
     *
     * @return `true` = 写成功；`false` = **没写成**（取不到流 / 写失败）。
     */
    private fun writeDocument(uri: Uri, content: String): Boolean {
        return try {
            val stream = contentResolver.openOutputStream(uri) ?: return false
            stream.use {
                it.write(content.toByteArray(StandardCharsets.UTF_8))
                it.flush()
            }
            true
        } catch (error: Exception) {
            false
        }
    }

    /**
     * Activity 销毁 → **把悬空的待回复调用结掉**（不让 Dart 侧一直等）。
     */
    override fun onDestroy() {
        val pending = pendingDocumentResult
        pendingDocumentResult = null
        pendingDocumentContent = null
        if (pending != null) {
            try {
                pending.success(false)
            } catch (error: Exception) {
                // 引擎已断开 → 忽略（**不崩**）。
            }
        }
        WidgetProjectionNative.mainChannelSink = null
        super.onDestroy()
    }

    /**
     * 运行中收到 widget 深链（singleTop → onNewIntent）。
     *
     * ⚠️ **批 9 S6**：转发给投影引擎（WDG-AC-08「点击进入应用对应页面」）——
     *   Dart 通道已挂（`openModule` 推送）；通道未就绪 → 暂存
     *   （冷启动路径由 `consumeLaunchTarget` 取走）。
     */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        consumeWidgetTargetFromIntent(intent)
    }

    /** 从 intent 取 widget 深链目标并转发（无目标 → no-op）。 */
    private fun consumeWidgetTargetFromIntent(intent: Intent?) {
        val target = intent?.getStringExtra(CcWidgetProvider.EXTRA_WIDGET_TARGET) ?: return
        if (target.isEmpty()) return
        val sink = WidgetProjectionNative.mainChannelSink
        if (sink != null) {
            try {
                sink.invokeMethod("openModule", mapOf("target" to target))
                return
            } catch (error: Exception) {
                // 通道推不进（引擎刚起/已断）→ 落到暂存（Dart 就绪后取走）。
            }
        }
        WidgetProjectionNative.pendingLaunchTarget = target
    }

    private companion object {
        /** 通道名（与 Dart 侧 `kAppSettingsChannel` 一致）。 */
        const val CHANNEL_APP_SETTINGS = "cc_helper/app_settings"

        /** 方法名（与 Dart 侧调用一致）。 */
        const val METHOD_OPEN = "open"

        /** 通道名（与 Dart 侧 `kSafDocumentChannel` 一致）。 */
        const val CHANNEL_SAF_DOCUMENT = "cc_helper/saf_document"

        /** 方法名（与 Dart 侧 `kSafCreateDocumentMethod` 一致）。 */
        const val METHOD_CREATE_DOCUMENT = "createDocument"

        /** SAF 请求码（**避开插件请求码区间**：Flutter 插件从 0 递增）。 */
        const val REQUEST_CREATE_DOCUMENT = 0x5AF1

        /** 保存文件的 MIME 类型。 */
        const val MIME_JSON = "application/json"

        /** 文件名缺省值（Dart 侧一般会传带时刻的名字）。 */
        const val DEFAULT_DOCUMENT_NAME = "cc_helper_backup.json"
    }
}
