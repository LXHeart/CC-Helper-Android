package com.cchelper.app

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.PowerManager
import android.provider.AlarmClock
import android.provider.Settings
import com.cchelper.app.notify.TodoAlarmNative
import com.cchelper.app.widget.ScheduleWidgetProvider
import com.cchelper.app.widget.SingleHabitWidgetProvider
import com.cchelper.app.widget.SpendWidgetProvider
import com.cchelper.app.widget.OverviewWidgetProvider
import com.cchelper.app.widget.QuickActionsWidgetProvider
import com.cchelper.app.widget.CcWidgetProvider
import com.cchelper.app.widget.HabitsWidgetProvider
import com.cchelper.app.widget.ItemsWidgetProvider
import com.cchelper.app.widget.LedgerWidgetProvider
import com.cchelper.app.widget.NotesWidgetProvider
import com.cchelper.app.widget.TodoWidgetProvider
import com.cchelper.app.widget.WeightWidgetProvider
import com.cchelper.app.widget.WidgetProjectionNative
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.InputStreamReader
import java.nio.charset.CharacterCodingException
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
 * 【通道二：SAF 文档保存与读取】（与 Dart 侧 `lib/storage/backup.dart` **同名同方法**）
 *   · 通道名：`cc_helper/saf_document`
 *   · 方法名：`createDocument` → 入参 `{fileName: String, content: String}`
 *     → 返回 `true` = **已写进用户选的文件** / `false` = **没写成**
 *     （用户取消 / 系统文件 UI 不可用 / 写失败 → 一律 `false`，**不谎报成功**）。
 *   · 机制：`Intent.ACTION_CREATE_DOCUMENT`（系统文件 UI）→ 拿回 `Uri` →
 *     用 `ContentResolver` 写入 UTF-8 字节 → `true`。
 *   · `openDocument`（无参）→ UTF-8 原文 / `null`（用户取消）/ 平台错误（带原因码）。
 *     只读取用户在 `ACTION_OPEN_DOCUMENT` 中选定的文档，JSON 校验交给恢复流程。
 *   · ⚠️ **零新增依赖**（不引 SAF 插件包；pubspec 依赖表零变更）。
 *   · ⚠️ **无需额外权限**：读写均使用系统文件选择器授予的临时访问权限。
 *
 * 【通道三：系统闹钟拉起】（批 11 S11-4 · AD-036；
 *   与 Dart 侧 `lib/agent/tools/alarm_tools.dart` **同名同方法**）
 *   · 通道名：`cc_helper/alarm_clock`
 *   · 方法名：`set` → 入参 `{hour: Int?, minute: Int?, label: String?, days: List<Int>?}`
 *     → 返回 `true` = 已发起跳转：系统时钟的「新建闹钟」界面，预填字段由时钟 App
 *       呈现，**用户在系统 UI 确认保存才生效**（不用 SKIP_UI 静默建，AD-036）；
 *     `false` = **没打开成**（设备无可处理 ACTION_SET_ALARM 的时钟应用 / 参数非法
 *     —— 一律如实，不崩、不谎报）。
 *   · Intent：`AlarmClock.ACTION_SET_ALARM` + EXTRA_HOUR / EXTRA_MINUTES /
 *     EXTRA_MESSAGE / EXTRA_DAYS（Calendar 常量口径 **1=周日 … 7=周六**；缺省
 *     = 一次性闹钟）+ EXTRA_VIBRATE=true（预填默认开震动，用户可在系统 UI 改）；
 *     `FLAG_ACTIVITY_NEW_TASK`（时钟应用是独立任务栈）。
 *   · manifest：`com.android.alarm.permission.SET_ALARM`（普通权限）+
 *     `<queries>` 的 SET_ALARM intent 声明（Android 11+ 包可见性）。
 *   · 参数校验：Dart 侧**已先校验一道**（hour 0-23 / minute 0-59 / days 1-7），
 *     此处**兜底再校验一道** —— 非法一律 `false`，不猜、不改写。
 *
 * 【通道四：桌面小组件画廊钉选】（方向 C 波次 · 提案 §5.3；
 *   与 Dart 侧 `lib/settings/widget_gallery_channel.dart` **同名同方法**）
 *   · 通道名：`cc_helper/widget_gallery`
 *   · 方法名：`isPinSupported`（无参）→ `true` = 启动器支持一键钉选
 *     （`AppWidgetManager.isRequestPinAppWidgetSupported`）；
 *   · 方法名：`pinWidget` → 入参 `{providerClass: String}` → `true` =
 *     **已发起系统钉选请求**（用户必须在启动器弹出的确认框里确认，**应用
 *     不能静默添加**，AD-021 口径下桌面写入面不变） / `false` =
 *     **不支持或请求失败**（不谎报已添加）；
 *   · 方法名：`addedWidgetCount` → 入参 `{providerClass: String}` → 该
 *     provider 已添加到桌面的小组件个数（`AppWidgetManager.getAppWidgetIds`
 *     长度；0 = 未添加），用于画廊页「已添加态」。
 *   · providerClass 白名单严格 = AndroidManifest 注册的**六个**小组件
 *     （与 `CcWidgetProviders.all` 同一清单，不新增第七类）；未知类名一律
 *     如实回 `false` / `0`，不猜、不改写。
 *   · minSdk = 26（build.gradle.kts）→ `requestPinAppWidget` 在全部支持
 *     机型可调；只剩「启动器是否支持」一个分支，由 `isPinSupported` 如实上报。
 *
 * 【边界】
 *   · **只加这两个最小 handler**：不动 Manifest（SAF 无需权限）、不动其他
 *     Kotlin / Gradle 配置、不改 minSdk/target；
 *   · 跳不动（如设备无该设置页）→ 如实返回 `false`，**不崩**；
 *   · SAF 保存失败回 `false`，读取失败回平台错误，只有取消读取时回 `null`。
 */
class MainActivity : FlutterActivity() {
    private var brandImageNative: BrandImageNative? = null

    /** 待写入的文档内容（发起 SAF 时暂存；结果回来后写进用户选的文件）。 */
    private var pendingDocumentContent: String? = null

    /** 待回复的 Dart 调用（发起 SAF 时暂存；结果回来后回 `true` / `false`）。 */
    private var pendingDocumentResult: MethodChannel.Result? = null

    /** 读写各自单飞。读取从打开选择器到后台读完都占用此槽，只在主线程存取。 */
    private var pendingOpenDocumentResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // ⚠️ **批 9 S4 · 第三个职责**：todo 提醒的自建 alarm 桥（schedule/cancel/
        //   configure/canScheduleExactAlarms）。headless 引擎侧由
        //   `TodoAlarmNative.startHeadless` 另行挂同一处理器（DND 顺延路径）。
        TodoAlarmNative.attachAlarmChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        // ⚠️ **批 9 S6 · 第四个职责**：桌面小组件投影通道（commit/configureHeadless/
        //   consumeLaunchTarget/openModule）。
        WidgetProjectionNative.attachMainChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        // ⚠️ **批 10 S10-7 · C10-2：冷启动**只暂存、不推送**。
        //   本方法在 `configureFlutterEngine` 里跑，此时 **Dart 还没开始执行**
        //   （FlutterActivity 的 Dart 入口在 onStart 才跑）→ 早期实现在这里
        //   直接 `sink.invokeMethod("openModule", …)`，落在「通道活着但没有
        //   Dart 处理器」的状态上被**静默丢弃**（两参 invokeMethod 对无处理器
        //   不抛异常）→ `pendingLaunchTarget` 的暂存分支实际不可达 → 冷启动
        //   点 widget 的深链**落空**。
        //   → 冷启动一律**只暂存**：Dart 侧 `WidgetProjectionEngine.install()`
        //     会调 `consumeLaunchTarget` 取走（该契约既有，见
        //     `lib/widgets/widget_projection_channel.dart`）。
        stashWidgetTargetFromIntent(intent)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL_APP_SETTINGS)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    METHOD_OPEN -> result.success(openAppDetailsSettings())
                    // ⚠️ **批 P0-3 · 提醒必达**：电池优化白名单读数 / 跳转（读
                    //   `PowerManager.isIgnoringBatteryOptimizations`，无需
                    //   新增权限；跳系统「电池优化」列表页，不直接索权）。
                    METHOD_IS_IGNORING_BATTERY_OPTIMIZATIONS ->
                        result.success(isIgnoringBatteryOptimizations())
                    METHOD_OPEN_BATTERY_OPTIMIZATION_SETTINGS ->
                        result.success(openBatteryOptimizationSettings())
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL_SAF_DOCUMENT)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    METHOD_CREATE_DOCUMENT -> handleCreateDocument(call, result)
                    METHOD_OPEN_DOCUMENT -> handleOpenDocument(result)
                    else -> result.notImplemented()
                }
            }
        // ⚠️ **批 11 S11-4 · 第五个职责**：系统闹钟拉起通道（AD-036）——
        //   构造 ACTION_SET_ALARM intent 拉起系统时钟新建闹钟界面（预填），
        //   保存与否由用户在系统 UI 决定；只发起、不等待结果。
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL_ALARM_CLOCK)
            .setMethodCallHandler { call, result ->
                if (call.method != METHOD_SET_ALARM) {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                result.success(handleSetAlarm(call))
            }
        // ⚠️ **方向 C 波次 · 第六个职责**：桌面小组件画廊钉选通道（提案 §5.3）
        //   —— 一键钉选只是**发起**系统钉选请求，添加与否由用户在启动器确认。
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL_WIDGET_GALLERY)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    METHOD_IS_PIN_SUPPORTED -> result.success(handleIsPinSupported())
                    METHOD_PIN_WIDGET -> result.success(handlePinWidget(call))
                    METHOD_ADDED_WIDGET_COUNT -> result.success(handleAddedWidgetCount(call))
                    else -> result.notImplemented()
                }
            }
        AttachmentNative.attach(this, flutterEngine.dartExecutor.binaryMessenger)
        brandImageNative = BrandImageNative(this, flutterEngine.dartExecutor.binaryMessenger)
        VoiceHapticsNative.attach(this, flutterEngine.dartExecutor.binaryMessenger)
        AppUpdateNative.attach(this, flutterEngine.dartExecutor.binaryMessenger)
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
     * 是否已加入电池优化白名单（批 P0-3 · 提醒必达）。
     *
     * `PowerManager.isIgnoringBatteryOptimizations()` —— **无需新增权限**。
     * @return `true` = 已加入；`false` = 未加入；`null` = 读不出来
     * （Dart 侧按「状态未知」显示，不假装未加入）。
     */
    private fun isIgnoringBatteryOptimizations(): Boolean? {
        return try {
            val powerManager =
                getSystemService(Context.POWER_SERVICE) as? PowerManager
                    ?: return null
            powerManager.isIgnoringBatteryOptimizations(packageName)
        } catch (error: Exception) {
            null
        }
    }

    /**
     * 打开系统「电池优化」列表页（批 P0-3 · 提醒必达）。
     *
     * **不直接索权**（不引入 `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`）——
     * 用户在列表里自行点开本应用改。列表页跳不动时回落到应用详情页。
     * @return `true` = 已发起跳转；`false` = **跳不动**（调用方据此给手动路径）。
     */
    private fun openBatteryOptimizationSettings(): Boolean {
        return try {
            val intent = Intent(
                Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS,
            )
            startActivity(intent)
            true
        } catch (error: Exception) {
            try {
                val fallback =
                    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                        data = Uri.fromParts("package", packageName, null)
                    }
                startActivity(fallback)
                true
            } catch (ignored: Exception) {
                false
            }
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

    private fun handleOpenDocument(result: MethodChannel.Result) {
        if (pendingOpenDocumentResult != null) {
            result.error("busy", "正在读取另一份备份，请稍后重试。", null)
            return
        }
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = MIME_JSON
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        pendingOpenDocumentResult = result
        try {
            startActivityForResult(intent, REQUEST_OPEN_DOCUMENT)
        } catch (error: Exception) {
            pendingOpenDocumentResult = null
            result.error("pickerUnavailable", "无法打开系统文件选择器。", null)
        }
    }

    private fun handleOpenDocumentResult(resultCode: Int, data: Intent?) {
        val result = pendingOpenDocumentResult ?: return
        if (resultCode == Activity.RESULT_CANCELED) {
            pendingOpenDocumentResult = null
            result.success(null)
            return
        }
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null ||
            uri.scheme != ContentResolver.SCHEME_CONTENT
        ) {
            pendingOpenDocumentResult = null
            result.error("invalidDocument", "文件选择器没有返回可读取的备份文件。", null)
            return
        }
        Thread({
            try {
                // 严格解码，避免悄悄用替换字符改写损坏的备份。保留空串及全部换行。
                val stream = contentResolver.openInputStream(uri)
                val text = stream?.let {
                    InputStreamReader(it, StandardCharsets.UTF_8.newDecoder()).use { reader ->
                        reader.readText()
                    }
                }
                finishOpenDocument(result) {
                    if (text == null) {
                        result.error("readFailed", "无法打开备份文件。", null)
                    } else {
                        result.success(text)
                    }
                }
            } catch (error: OutOfMemoryError) {
                finishOpenDocument(result) {
                    result.error("insufficientMemory", "可用内存不足，无法读取这份备份。", null)
                }
            } catch (error: CharacterCodingException) {
                finishOpenDocument(result) {
                    result.error("invalidUtf8", "备份文件不是有效的 UTF-8 文本。", null)
                }
            } catch (error: SecurityException) {
                finishOpenDocument(result) {
                    result.error("permissionDenied", "没有权限读取备份文件，请重新选择。", null)
                }
            } catch (error: Exception) {
                finishOpenDocument(result) {
                    result.error("readFailed", "读取备份文件失败，请重新选择。", null)
                }
            }
        }, "cc-helper-saf-read").start()
    }

    /** Activity 销毁时已结掉的调用，后台读取结束后不再回复。 */
    private fun finishOpenDocument(result: MethodChannel.Result, reply: () -> Unit) {
        runOnUiThread {
            if (pendingOpenDocumentResult !== result) return@runOnUiThread
            pendingOpenDocumentResult = null
            reply()
        }
    }

    /**
     * 系统文件 / 拍照结果回调。
     *
     * 本应用保留的请求码（0x5AF1–0x5AF8）先分发；只有其余插件请求码才交给 `super`，
     * 避免插件监听器误处理本应用的结果。
     */
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (brandImageNative?.onActivityResult(requestCode, resultCode, data) == true) return
        if (AttachmentNative.onActivityResult(requestCode, resultCode, data)) return
        if (requestCode == REQUEST_OPEN_DOCUMENT) {
            handleOpenDocumentResult(resultCode, data)
            return
        }
        if (requestCode != REQUEST_CREATE_DOCUMENT) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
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
     * 系统运行时权限结果回调。
     *
     * ⚠️ **必须先 `super`**（Flutter 插件的结果分发走父类），再转给附件通道
     *   处理相册读取权限申请（`READ_MEDIA_IMAGES` / `READ_EXTERNAL_STORAGE`）。
     */
    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        AttachmentNative.onRequestPermissionsResult(this, requestCode, permissions, grantResults)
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
     * 系统闹钟拉起（发起系统时钟「新建闹钟」界面；批 11 S11-4 · AD-036）。
     *
     * ⚠️ **同步返回**：`startActivity` 只是把界面拉起来（fire-and-forget），
     *   闹钟保存与否由用户在系统 UI 决定，本通道**不等待**那个结果。
     *
     * ⚠️ **兜底校验**（Dart 侧已先校验一道，见 `alarm_tools.dart`）：
     *   · 每个字段**给了就必须合法**：hour/minute 必须是整数（`1.5` 这类
     *     非整数**不取整**，如实拒绝）、hour 0-23 / minute 0-59；minute 单独
     *     出现（缺 hour）不收；label 必须是字符串；days 每项必须是 1-7 的整数
     *     （Calendar 常量：1=周日 … 7=周六），空表视同「一次性闹钟」。
     *   非法（缺类型 / 越界）一律如实回 `false` —— **不静默丢字段、不改写参数**。
     *
     * @return `true` = 已发起跳转；`false` = **没打开成**（参数非法 / 无时钟应用）。
     */
    private fun handleSetAlarm(call: MethodCall): Boolean {
        val hourRaw = call.argument<Any?>("hour")
        val hour = when {
            hourRaw == null -> null
            hourRaw is Number && hourRaw.toDouble() % 1.0 == 0.0 &&
                hourRaw.toInt() in 0..23 -> hourRaw.toInt()
            else -> return false
        }
        val minuteRaw = call.argument<Any?>("minute")
        val minute = when {
            minuteRaw == null -> null
            minuteRaw is Number && minuteRaw.toDouble() % 1.0 == 0.0 &&
                minuteRaw.toInt() in 0..59 -> minuteRaw.toInt()
            else -> return false
        }
        val labelRaw = call.argument<Any?>("label")
        val label = when {
            labelRaw == null -> null
            labelRaw is String -> {
                val trimmed = labelRaw.trim()
                // 长度上限对齐 Dart `kAlarmLabelMaxLength`（=100，alarm_tools.dart）：
                // 超限如实拒绝（不截断）；空白串仍视同未提供。
                if (trimmed.length > 100) return false
                trimmed.takeIf { it.isNotEmpty() }
            }
            else -> return false
        }
        val daysRaw = call.argument<Any?>("days")
        var days: ArrayList<Int>? = null
        if (daysRaw != null) {
            if (daysRaw !is List<*>) return false
            if (daysRaw.isNotEmpty()) {
                val parsed = ArrayList<Int>(daysRaw.size)
                for (item in daysRaw) {
                    val day = if (item is Number && item.toDouble() % 1.0 == 0.0) {
                        item.toInt()
                    } else {
                        return false
                    }
                    if (day !in 1..7) return false
                    parsed.add(day)
                }
                days = parsed
            }
        }
        if (minute != null && hour == null) return false
        val intent = Intent(AlarmClock.ACTION_SET_ALARM).apply {
            // 本应用与时钟应用不在同一任务栈 → NEW_TASK 保证拉得起。
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            // 有哪个字段就预填哪个（AD-036：预填，不 SKIP_UI）。
            if (hour != null) putExtra(AlarmClock.EXTRA_HOUR, hour)
            if (minute != null) putExtra(AlarmClock.EXTRA_MINUTES, minute)
            if (label != null) putExtra(AlarmClock.EXTRA_MESSAGE, label)
            if (days != null) {
                putIntegerArrayListExtra(AlarmClock.EXTRA_DAYS, days)
            }
            // 预填默认开震动（普通提醒口径；用户可在系统 UI 里改）。
            putExtra(AlarmClock.EXTRA_VIBRATE, true)
        }
        return try {
            startActivity(intent)
            true
        } catch (error: Exception) {
            // 设备没有能处理 ACTION_SET_ALARM 的时钟应用（或被禁用）→ 如实回 false。
            false
        }
    }

    /**
     * 启动器是否支持一键钉选（`isRequestPinAppWidgetSupported`）。
     *
     * @return `true` = 支持；`false` = **不支持 / 读不到**（Dart 侧据此给手动路径）。
     */
    private fun handleIsPinSupported(): Boolean {
        return try {
            val manager = AppWidgetManager.getInstance(this) ?: return false
            manager.isRequestPinAppWidgetSupported
        } catch (error: Exception) {
            // 读不到就**如实返回 false**（不崩、不假装支持）。
            false
        }
    }

    /**
     * 发起系统钉选请求（`requestPinAppWidget`；方向 C 波次 · 提案 §5.3）。
     *
     * ⚠️ **同步返回**：`true` 只表示**请求已发起**（启动器随即弹确认框），
     *   添加与否由用户在启动器里决定，本通道**不等待**那个结果——
     *   **应用不能静默添加**。
     *
     * ⚠️ **兜底校验**：providerClass 必须在六类白名单内（[resolveWidgetProvider]）；
     *   未知类名一律如实回 `false` —— 不反射任意类、不改写参数。
     *
     * @return `true` = 已发起请求；`false` = **不支持 / 请求被拒 / 参数非法**。
     */
    private fun handlePinWidget(call: MethodCall): Boolean {
        val providerClass = call.argument<String>("providerClass") ?: return false
        val provider = resolveWidgetProvider(providerClass) ?: return false
        return try {
            val manager = AppWidgetManager.getInstance(this) ?: return false
            if (!manager.isRequestPinAppWidgetSupported) return false
            manager.requestPinAppWidget(ComponentName(this, provider), null, null)
        } catch (error: Exception) {
            // 启动器拒收 / 起不来 → **如实返回 false**（不崩、不谎报已发起）。
            false
        }
    }

    /**
     * 某类小组件已添加到桌面的个数（`getAppWidgetIds` 长度；0 = 未添加）。
     *
     * ⚠️ **兜底校验**同 [handlePinWidget]：未知类名如实回 `0`。
     */
    private fun handleAddedWidgetCount(call: MethodCall): Int {
        val providerClass = call.argument<String>("providerClass") ?: return 0
        val provider = resolveWidgetProvider(providerClass) ?: return 0
        return try {
            val manager = AppWidgetManager.getInstance(this) ?: return 0
            manager.getAppWidgetIds(ComponentName(this, provider)).size
        } catch (error: Exception) {
            // 读不到就**如实回 0**（不崩、不编个数）。
            0
        }
    }

    /**
     * providerClass 全限定名 → provider Class（**白名单**；与 AndroidManifest
     * 注册的六类一一对应，与 `CcWidgetProviders.all` 同一清单）。
     *
     * ⚠️ 不走反射 `Class.forName`：白名单枚举既挡住任意类名，也免了
     *   反射失败分支；未知值 → null（调用方如实回 `false` / `0`）。
     */
    private fun resolveWidgetProvider(providerClass: String): Class<*>? {
        return when (providerClass) {
            PROVIDER_CLASS_TODO -> TodoWidgetProvider::class.java
            PROVIDER_CLASS_ITEMS -> ItemsWidgetProvider::class.java
            PROVIDER_CLASS_NOTES -> NotesWidgetProvider::class.java
            PROVIDER_CLASS_HABITS -> HabitsWidgetProvider::class.java
            PROVIDER_CLASS_LEDGER -> LedgerWidgetProvider::class.java
            PROVIDER_CLASS_WEIGHT -> WeightWidgetProvider::class.java
            "com.cchelper.app.widget.ScheduleWidgetProvider" -> ScheduleWidgetProvider::class.java
            "com.cchelper.app.widget.SingleHabitWidgetProvider" -> SingleHabitWidgetProvider::class.java
            "com.cchelper.app.widget.SpendWidgetProvider" -> SpendWidgetProvider::class.java
            "com.cchelper.app.widget.OverviewWidgetProvider" -> OverviewWidgetProvider::class.java
            "com.cchelper.app.widget.QuickActionsWidgetProvider" -> QuickActionsWidgetProvider::class.java
            else -> null
        }
    }

    /**
     * Activity 销毁 → **把悬空的待回复调用结掉**（不让 Dart 侧一直等）。
     */
    override fun onDestroy() {
        brandImageNative?.dispose()
        brandImageNative = null
        val pendingRead = pendingOpenDocumentResult
        pendingOpenDocumentResult = null
        try {
            pendingRead?.error("activityDestroyed", "备份读取中断，请重新选择文件。", null)
        } catch (error: Exception) {
            // 引擎已断开，仍须清理其他通道。
        }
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
     *   此时 **Dart 早已就绪**（Activity 是活的）→ 直接 `openModule` 推送；
     *   推送失败（引擎断开）才退回暂存。
     */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        consumeWidgetTargetFromIntent(intent)
    }

    /**
     * **冷启动**路径：只把 intent 里的 widget 深链目标暂存，不推送
     * （C10-2：Dart 在 `configureFlutterEngine` 阶段还没跑起来）。
     *
     * 暂存口 = [WidgetProjectionNative.pendingLaunchTarget]，Dart 侧
     * `WidgetProjectionEngine.install()` 经 `consumeLaunchTarget` 取走（取后即清）。
     * 无目标 → no-op。
     *
     * ⚠️ 取走后**把 extra 抹掉**：Activity 可能因配置变化被重建
     *   （`configureFlutterEngine` 重跑、引擎也重建），残留的同一 extra 会
     *   二次暂存一个 Dart 本轮不再取的目标（`consumeLaunchTarget` 只在
     *   install 时读一次）→ 抹掉即幂等。
     */
    private fun stashWidgetTargetFromIntent(intent: Intent?) {
        val target = takeWidgetTarget(intent) ?: return
        // 已有未取走的暂存目标 → 不覆盖（取走语义是「一次一个」）。
        if (WidgetProjectionNative.pendingLaunchTarget == null) {
            WidgetProjectionNative.pendingLaunchTarget = target
        }
    }

    /**
     * **运行中**路径：取 widget 深链目标并推送；推送不进才暂存（无目标 → no-op）。
     *
     * ⚠️ **C10-2 口径**：暂存分支在这里才**可能**走到（`sink == null` = 引擎
     *   刚重建 / 已断；`invokeMethod` 抛 = 通道已失效）。冷启动不走本方法。
     */
    private fun consumeWidgetTargetFromIntent(intent: Intent?) {
        val target = takeWidgetTarget(intent) ?: return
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

    /**
     * 取出 intent 里的 widget 深链目标串，并**抹掉 extra**（无 / 空 → null）。
     *
     * ⚠️ **抹掉是必须的**：Activity 可能因配置变化被重建
     *   （`configureFlutterEngine` 重跑、引擎也重建）→ 残留的同一 extra 会
     *   **二次深链**（冷启动路径二次暂存、运行中路径二次 push）。
     *   取走即清 = 两条路径都幂等。
     *
     * ⚠️ 抽成单一取值口便于单独核对「取哪一段、空串怎么处理」——
     *   `Kotlin` 侧当前**没有 unit test 源集**（`android/app/src/test` 不存在），
     *   故这段的正确性只能靠代码审读 + 模拟器走查（NR 清单）承接。
     */
    private fun takeWidgetTarget(intent: Intent?): String? {
        if (intent == null) return null
        val target = intent.getStringExtra(CcWidgetProvider.EXTRA_WIDGET_TARGET) ?: return null
        intent.removeExtra(CcWidgetProvider.EXTRA_WIDGET_TARGET)
        return if (target.isEmpty()) null else target
    }

    private companion object {
        /** 通道名（与 Dart 侧 `kAppSettingsChannel` 一致）。 */
        const val CHANNEL_APP_SETTINGS = "cc_helper/app_settings"

        /** 方法名（与 Dart 侧调用一致）。 */
        const val METHOD_OPEN = "open"

        /** 方法名（与 Dart 侧 `BatteryOptimization` 调用一致；批 P0-3）。 */
        const val METHOD_IS_IGNORING_BATTERY_OPTIMIZATIONS =
            "isIgnoringBatteryOptimizations"

        /** 方法名（与 Dart 侧 `BatteryOptimization` 调用一致；批 P0-3）。 */
        const val METHOD_OPEN_BATTERY_OPTIMIZATION_SETTINGS =
            "openBatteryOptimizationSettings"

        /** 通道名（与 Dart 侧 `kSafDocumentChannel` 一致）。 */
        const val CHANNEL_SAF_DOCUMENT = "cc_helper/saf_document"

        /** 方法名（与 Dart 侧调用一致）。 */
        const val METHOD_CREATE_DOCUMENT = "createDocument"
        const val METHOD_OPEN_DOCUMENT = "openDocument"

        /** 通道名（与 Dart 侧 `kAlarmClockChannel` 一致；批 11 S11-4）。 */
        const val CHANNEL_ALARM_CLOCK = "cc_helper/alarm_clock"

        /** 方法名（与 Dart 侧 `kAlarmSetMethod` 一致）。 */
        const val METHOD_SET_ALARM = "set"

        /** 通道名（与 Dart 侧 `kWidgetGalleryChannel` 一致；方向 C 波次）。 */
        const val CHANNEL_WIDGET_GALLERY = "cc_helper/widget_gallery"

        /** 方法名（与 Dart 侧 `kWidgetGalleryIsPinSupportedMethod` 一致）。 */
        const val METHOD_IS_PIN_SUPPORTED = "isPinSupported"

        /** 方法名（与 Dart 侧 `kWidgetGalleryPinWidgetMethod` 一致）。 */
        const val METHOD_PIN_WIDGET = "pinWidget"

        /** 方法名（与 Dart 侧 `kWidgetGalleryAddedCountMethod` 一致）。 */
        const val METHOD_ADDED_WIDGET_COUNT = "addedWidgetCount"

        /** 六类小组件白名单（AndroidManifest 注册顺序；与 Dart 侧常量逐字一致）。 */
        const val PROVIDER_CLASS_TODO =
            "com.cchelper.app.widget.TodoWidgetProvider"
        const val PROVIDER_CLASS_ITEMS =
            "com.cchelper.app.widget.ItemsWidgetProvider"
        const val PROVIDER_CLASS_NOTES =
            "com.cchelper.app.widget.NotesWidgetProvider"
        const val PROVIDER_CLASS_HABITS =
            "com.cchelper.app.widget.HabitsWidgetProvider"
        const val PROVIDER_CLASS_LEDGER =
            "com.cchelper.app.widget.LedgerWidgetProvider"
        const val PROVIDER_CLASS_WEIGHT =
            "com.cchelper.app.widget.WeightWidgetProvider"

        /** SAF 请求码（**避开插件请求码区间**：Flutter 插件从 0 递增）。 */
        const val REQUEST_CREATE_DOCUMENT = 0x5AF1
        // 0x5AF2、0x5AF3、0x5AF4、0x5AF6–0x5AF8 已分配给附件和品牌图选择器。
        const val REQUEST_OPEN_DOCUMENT = 0x5AF5

        /** 保存与读取备份文件的 MIME 类型。 */
        const val MIME_JSON = "application/json"

        /** 文件名缺省值（Dart 侧一般会传带时刻的名字）。 */
        const val DEFAULT_DOCUMENT_NAME = "cc_helper_backup.json"
    }
}
