package com.cchelper.app.widget

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.SharedPreferences
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.embedding.engine.loader.FlutterLoader
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.FlutterCallbackInformation
import org.json.JSONObject
import java.io.File
import java.util.concurrent.atomic.AtomicBoolean

/**
 * 桌面小组件投影的原生侧（批 9 S6 · 工程设计 §5.1/§5.3/§9 Q8）。
 *
 * 【职责】
 *   · `cc_helper/widget` 前台通道：commit（原子写投影文件 + updateAppWidget
 *     所有已添加 id）/ configureHeadless（登记重算回调句柄）/
 *     consumeLaunchTarget（取走冷启动深链目标）/ openModule（运行中深链推回 Dart）；
 *   · `cc_helper/widget_bg` 后台通道：headless 重算 isolate 的 commit + ready 约定；
 *   · 投影文件读写：应用私有目录（Q8 推荐载体），**temp+rename 原子写**——
 *     全 app 只有一个写入者（原生本文件），前台 / headless 的 JSON 都经通道送来。
 *
 * 【30 分钟单一周期】
 *   六 provider 的 `updatePeriodMillis=1800000`（系统下限即 30 分钟）——系统周期
 *   只做「诚实重画」（重读投影文件重渲染，computedAt 不变，陈旧快照明示标注）；
 *   真重算由业务写入（changeSignal）/ 启动/回前台 / 日期时区 boot receiver 的
 *   headless 承担。不引 WorkManager（设计 §5.1 第 4 条：不为 widget 引入第二个
 *   后台任务框架；系统周期与 Dart 重算解耦已覆盖预算语义，§5.3 刷新预算）。
 *
 * 【纪律】
 *   · 全部主线程操作（MethodChannel @UiThread）；
 *   · 文件 IO 在后台线程（长 JSON 不卡主线程；同 MainActivity SAF 先例）；
 *   · 失败如实回 false（不谎报已受理；Dart 侧保留上次投影）；
 *   · headless ~10 秒边界（Q4 同款）：9 秒超时主动收尾，本轮放弃。
 */
object WidgetProjectionNative {
    const val CHANNEL_MAIN = "cc_helper/widget"
    const val CHANNEL_BG = "cc_helper/widget_bg"

    /** 投影文件名（context.filesDir 下；应用私有，卸载/清数据随之消失）。 */
    const val PROJECTION_FILE = "widget_projection.json"

    private const val TAG = "WidgetProjectionNative"
    private const val PREFS = "cc_helper_widget"
    private const val KEY_CALLBACK_HANDLE = "callbackHandle"
    private const val HEADLESS_TIMEOUT_MS = 9_000L

    /** 冷启动 / 运行中的 widget 深链目标暂存（MainActivity 写，Dart 取走即清）。 */
    @Volatile
    var pendingLaunchTarget: String? = null

    /** 运行中的前台通道回调（MainActivity onNewIntent 推深链用；可空）。 */
    @Volatile
    var mainChannelSink: MethodChannel? = null

    private fun prefs(context: Context): SharedPreferences =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    /** 投影文件路径（应用私有目录）。 */
    fun projectionFile(context: Context): File =
        File(context.filesDir, PROJECTION_FILE)

    fun storeCallbackHandle(context: Context, handle: Long) {
        prefs(context).edit().putLong(KEY_CALLBACK_HANDLE, handle).apply()
    }

    fun callbackHandle(context: Context): Long =
        prefs(context).getLong(KEY_CALLBACK_HANDLE, 0L)

    // ------------------------------------------------------------------
    // 前台通道
    // ------------------------------------------------------------------

    /** 在前台引擎上挂 `cc_helper/widget` 处理器（MainActivity.configureFlutterEngine 调）。 */
    fun attachMainChannel(context: Context, messenger: BinaryMessenger) {
        val appContext = context.applicationContext
        MethodChannel(messenger, CHANNEL_MAIN).setMethodCallHandler { call, result ->
            handleMainCall(appContext, call, result)
        }
        // 供 MainActivity.onNewIntent 推「运行中深链」。
        mainChannelSink = MethodChannel(messenger, CHANNEL_MAIN)
    }

    private fun handleMainCall(context: Context, call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "commit" -> {
                val json = call.argument<String>("json")
                if (json.isNullOrBlank()) {
                    result.success(false)
                    return
                }
                // 文件 IO 挪后台线程（MethodChannel 的结果必须回主线程）。
                Thread({
                    val ok = writeProjectionAtomic(context, json)
                    if (ok) updateAllWidgets(context)
                    runOnMain { result.success(ok) }
                }, "cc-helper-widget-commit").start()
            }
            "configureHeadless" -> {
                val handle = call.argument<Number>("handle")?.toLong()
                // debug（JIT）句柄可为负数（kernel blob 偏移）→ 只拒 0（workmanager 同约定）。
                if (handle == null || handle == 0L) {
                    result.success(false)
                    return
                }
                storeCallbackHandle(context, handle)
                result.success(true)
            }
            "consumeLaunchTarget" -> {
                val target = pendingLaunchTarget
                pendingLaunchTarget = null
                result.success(target)
            }
            else -> result.notImplemented()
        }
    }

    // ------------------------------------------------------------------
    // 后台通道（headless 重算 isolate + 可选写动作载荷）
    // ------------------------------------------------------------------

    /**
     * 在 headless 引擎上挂 `cc_helper/widget_bg` 处理器（startHeadless 专用）。
     *
     * ⚠️ 方向 C 可操作版（proposal-c §5.2）：Dart 侧登记 `run` 处理器并回
     *   ready 后，原生**把载荷送进来**（`run` {action, id}）——与
     *   TodoAlarmNative 同款「先登记后送载荷」纪律；action=null = 纯重算，
     *   带 action = 小组件写动作。`run` 回包（成功 / 失败 / 未实现）都触发
     *   finishOnce（正常路径不必吃满 9 秒超时）。
     */
    private fun attachBackgroundChannel(
        context: Context,
        messenger: BinaryMessenger,
        action: String?,
        id: String?,
        onRunReplied: () -> Unit,
    ) {
        val appContext = context.applicationContext
        val bgChannel = MethodChannel(messenger, CHANNEL_BG)
        bgChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "ready" -> {
                    result.success(true)
                    // 处理器已就位（Dart 先登记后发 ready，无竞态）→ 送载荷。
                    bgChannel.invokeMethod(
                        "run",
                        mapOf("action" to action, "id" to id),
                        object : MethodChannel.Result {
                            override fun success(p0: Any?) {
                                Log.i(TAG, "headless run finished ($action)")
                                onRunReplied()
                            }

                            override fun error(p0: String, p1: String?, p2: Any?) {
                                Log.w(TAG, "headless run error: $p0")
                                onRunReplied()
                            }

                            override fun notImplemented() {
                                Log.w(TAG, "headless run notImplemented")
                                onRunReplied()
                            }
                        },
                    )
                }
                "commit" -> {
                    val json = call.argument<String>("json")
                    if (json.isNullOrBlank()) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    Thread({
                        val ok = writeProjectionAtomic(appContext, json)
                        if (ok) updateAllWidgets(appContext)
                        runOnMain { result.success(ok) }
                    }, "cc-helper-widget-bg-commit").start()
                }
                else -> result.notImplemented()
            }
        }
    }

    // ------------------------------------------------------------------
    // headless 引擎启动（复用 S4 TodoAlarmNative 的模式与超时纪律）
    // ------------------------------------------------------------------

    /**
     * 启动 headless 引擎跑 Dart 入口（`widgetProjectionHeadlessEntry`）。
     *
     * ⚠️ 方向 C 可操作版（proposal-c §5.2）：[action] / [id] = 小组件写动作
     *   载荷（`todo.complete` / `todo.uncomplete` / `habit.checkin` /
     *   `habit.undoCheckin` + 记录 id；逐字契约与 WidgetActionReceiver 一致），
     *   null = 纯重算（receiver 事件面同链路复用）。
     *
     * @return false = 没能启动（未登记句柄 / 引擎起不来）→ 调用方立即 finish
     *   （周期重画的陈旧标注兜底，下次前台触发再补真算；写动作本轮放弃，
     *   桌面按钮保持原状，如实不刷新）。
     */
    fun startHeadless(
        context: Context,
        action: String? = null,
        id: String? = null,
        onDone: () -> Unit,
    ): Boolean {
        val appContext = context.applicationContext
        val handle = callbackHandle(appContext)
        Log.i(TAG, "startHeadless: handle=$handle action=$action")
        if (handle == 0L) {
            Log.w(TAG, "no callback handle; skip headless recompute")
            onDone()
            return false
        }
        val mainHandler = Handler(Looper.getMainLooper())
        val loader: FlutterLoader = FlutterInjector.instance().flutterLoader()
        if (!loader.initialized()) {
            loader.startInitialization(appContext)
        }
        return try {
            loader.ensureInitializationCompleteAsync(appContext, null, mainHandler) {
                var engine: FlutterEngine? = null
                try {
                    engine = FlutterEngine(appContext)
                    val finished = AtomicBoolean(false)
                    val finishOnce = Runnable {
                        if (finished.compareAndSet(false, true)) {
                            try {
                                engine?.destroy()
                            } catch (error: Exception) {
                                Log.w(TAG, "engine destroy failed: $error")
                            }
                            onDone()
                        }
                    }
                    attachBackgroundChannel(
                        appContext,
                        engine.dartExecutor.binaryMessenger,
                        action,
                        id,
                        // run 回包 = Dart 已跑完（commit 在 run 内部 await 完）→
                        //   提前收尾，正常路径不吃满 9 秒超时（TodoAlarmNative 同款）。
                        onRunReplied = finishOnce::run,
                    )
                    val info = FlutterCallbackInformation.lookupCallbackInformation(handle)
                    if (info == null) {
                        Log.w(TAG, "callback info not found for handle $handle")
                        engine.destroy()
                        onDone()
                        return@ensureInitializationCompleteAsync
                    }
                    // Q4 超时守卫：9 秒还没跑完 → 主动收尾（本轮放弃，如实不刷新）。
                    mainHandler.postDelayed(finishOnce, HEADLESS_TIMEOUT_MS)
                    engine.dartExecutor.executeDartCallback(
                        DartExecutor.DartCallback(
                            appContext.assets,
                            loader.findAppBundlePath(),
                            info,
                        ),
                    )
                } catch (error: Exception) {
                    Log.w(TAG, "headless start failed: $error")
                    try {
                        engine?.destroy()
                    } catch (inner: Exception) {
                        Log.w(TAG, "engine destroy failed: $inner")
                    }
                    onDone()
                }
            }
            true
        } catch (error: Exception) {
            Log.w(TAG, "headless init failed: $error")
            onDone()
            false
        }
    }

    // ------------------------------------------------------------------
    // 投影文件（Q8：应用私有文件；temp+rename 原子写；后台线程调用）
    // ------------------------------------------------------------------

    /**
     * 原子写投影文件（temp+rename；写失败/读回失败 → 删临时文件并如实回 false，
     * 旧文件不动 → 上次投影与 computedAt 原样保留）。
     */
    fun writeProjectionAtomic(context: Context, json: String): Boolean {
        val target = projectionFile(context)
        val tmp = File(target.parentFile, "$PROJECTION_FILE.tmp")
        return try {
            tmp.writeText(json, Charsets.UTF_8)
            // 读回验证（写成功 ≠ 内容落盘；不假报）。
            if (tmp.readText(Charsets.UTF_8) != json) {
                tmp.delete()
                return false
            }
            if (target.exists() && !target.delete()) {
                tmp.delete()
                return false
            }
            val renamed = tmp.renameTo(target)
            if (!renamed) tmp.delete()
            renamed
        } catch (error: Exception) {
            Log.w(TAG, "writeProjectionAtomic failed: $error")
            try {
                tmp.delete()
            } catch (inner: Exception) {
                Log.w(TAG, "tmp cleanup failed: $inner")
            }
            false
        }
    }

    /** 读投影文件（无文件 / 读失败 → null；JSON 非法 → null，调用方按「未生成」渲染）。 */
    fun readProjection(context: Context): JSONObject? {
        return try {
            val file = projectionFile(context)
            if (!file.exists()) return null
            JSONObject(file.readText(Charsets.UTF_8))
        } catch (error: Exception) {
            Log.w(TAG, "readProjection failed: $error")
            null
        }
    }

    /** 投影失效（最后一个 widget 被移除时清文件；恢复备份等场景也可显式调用）。 */
    fun invalidate(context: Context) {
        try {
            projectionFile(context).delete()
        } catch (error: Exception) {
            Log.w(TAG, "invalidate failed: $error")
        }
    }

    // ------------------------------------------------------------------
    // widget 重画（六个 provider 全量 update；只在有已添加实例时实际发生）
    // ------------------------------------------------------------------

    /** 更新全部已添加的六类 widget（无实例 → 各 provider 的 ids 为空，自然 no-op）。 */
    fun updateAllWidgets(context: Context) {
        val manager = AppWidgetManager.getInstance(context) ?: return
        for (provider in CcWidgetProviders.all) {
            val componentName = ComponentName(context, provider.javaClass)
            val ids = manager.getAppWidgetIds(componentName)
            if (ids.isEmpty()) continue
            provider.renderAll(context, manager, ids)
        }
    }

    private fun runOnMain(block: () -> Unit) {
        Handler(Looper.getMainLooper()).post(block)
    }
}
