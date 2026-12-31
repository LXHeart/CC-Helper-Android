package com.cchelper.app.widget

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.SharedPreferences
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.util.AtomicFile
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
 *   · headless ~10 秒边界（Q4 同款）：9 秒超时主动结束等待；不据此推断在途写操作未执行。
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
            "hasInstances" -> result.success(hasInstances(context))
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
     * @return false = 没能启动（未登记句柄 / 引擎起不来）；onDone 始终恰好一次，调用方不可另行 finish
     *   （周期重画的陈旧标注兜底，下次前台触发再补真算；
     *   异步超时只结束等待，不声称已回滚可能落盘的写动作）。
     */
    fun startHeadless(
        context: Context,
        action: String? = null,
        id: String? = null,
        onDone: () -> Unit,
    ): Boolean {
        val mainHandler = Handler(Looper.getMainLooper())
        val finished = AtomicBoolean(false)
        var engine: FlutterEngine? = null
        lateinit var finishOnce: Runnable
        finishOnce = Runnable {
            if (finished.compareAndSet(false, true)) {
                mainHandler.removeCallbacks(finishOnce)
                try {
                    engine?.destroy()
                } catch (error: Exception) {
                    Log.w(TAG, "engine destroy failed: $error")
                } finally {
                    onDone()
                }
            }
        }
        // 初始化等待也计入广播预算；所有失败及正常回包共用同一个完成门。
        mainHandler.postDelayed(finishOnce, HEADLESS_TIMEOUT_MS)
        return try {
            val appContext = context.applicationContext
            val handle = callbackHandle(appContext)
            if (handle == 0L) {
                Log.w(TAG, "no callback handle; skip headless recompute")
                finishOnce.run()
                return false
            }
            val loader: FlutterLoader = FlutterInjector.instance().flutterLoader()
            if (!loader.initialized()) loader.startInitialization(appContext)
            loader.ensureInitializationCompleteAsync(appContext, null, mainHandler) {
                // 初始化回调可能晚于超时，不能重新创建已经完成的广播任务。
                if (finished.get()) return@ensureInitializationCompleteAsync
                try {
                    val activeEngine = FlutterEngine(appContext)
                    engine = activeEngine
                    attachBackgroundChannel(
                        appContext,
                        activeEngine.dartExecutor.binaryMessenger,
                        action,
                        id,
                        onRunReplied = finishOnce::run,
                    )
                    val info = FlutterCallbackInformation.lookupCallbackInformation(handle)
                    if (info == null) {
                        Log.w(TAG, "callback info not found for handle $handle")
                        finishOnce.run()
                        return@ensureInitializationCompleteAsync
                    }
                    activeEngine.dartExecutor.executeDartCallback(
                        DartExecutor.DartCallback(
                            appContext.assets,
                            loader.findAppBundlePath(),
                            info,
                        ),
                    )
                } catch (error: Exception) {
                    Log.w(TAG, "headless start failed: $error")
                    finishOnce.run()
                }
            }
            true
        } catch (error: Exception) {
            Log.w(TAG, "headless init failed: $error")
            finishOnce.run()
            false
        }
    }

    // ------------------------------------------------------------------
    // 投影文件（Q8：应用私有文件；temp+rename 原子写；后台线程调用）
    // ------------------------------------------------------------------

    /**
     * 同进程前后台提交共用对象锁及 AtomicFile，读取/失效也遵守同一把锁。
     * 提交前异常调用 failWrite 保留旧投影；提交后回读失败只报告未确认成功，
     * 不声称已回滚已完成的提交。这里只写派生投影，不写业务信封。
     */
    @Synchronized
    fun writeProjectionAtomic(context: Context, json: String): Boolean {
        val atomic = AtomicFile(projectionFile(context))
        var output: java.io.FileOutputStream? = null
        var committed = false
        return try {
            // 校验在开始覆盖前完成，非法载荷不得替换上一份可读投影。
            JSONObject(json)
            val bytes = json.toByteArray(Charsets.UTF_8)
            output = atomic.startWrite()
            output.write(bytes)
            output.flush()
            check(output.channel.position() == bytes.size.toLong())
            atomic.finishWrite(output)
            committed = true
            // AtomicFile 部分底层失败只记日志，实际读回相同才报告接受。
            atomic.readFully().contentEquals(bytes)
        } catch (error: Exception) {
            Log.w(TAG, "writeProjectionAtomic failed: $error")
            if (!committed) {
                try {
                    atomic.failWrite(output)
                } catch (inner: Exception) {
                    Log.w(TAG, "projection rollback failed: $inner")
                }
            }
            false
        }
    }

    /** 必须经 AtomicFile 读，以兼容中断写入后的备份恢复。 */
    @Synchronized
    fun readProjection(context: Context): JSONObject? {
        return try {
            val json = AtomicFile(projectionFile(context)).openRead()
                .bufferedReader(Charsets.UTF_8).use { it.readText() }
            JSONObject(json)
        } catch (_: java.io.FileNotFoundException) {
            null
        } catch (error: Exception) {
            Log.w(TAG, "readProjection failed: $error")
            null
        }
    }

    /** 只失效派生投影，同时清理 AtomicFile 自己管理的中间文件。 */
    @Synchronized
    fun invalidate(context: Context) {
        try {
            AtomicFile(projectionFile(context)).delete()
        } catch (error: Exception) {
            Log.w(TAG, "invalidate failed: $error")
        }
    }

    // ------------------------------------------------------------------
    // widget 重画（六个 provider 全量 update；只在有已添加实例时实际发生）
    // ------------------------------------------------------------------

    /** 更新全部已添加的六类 widget（无实例 → 各 provider 的 ids 为空，自然 no-op）。 */
    fun hasInstances(context: Context): Boolean = runCatching {
        val manager = AppWidgetManager.getInstance(context) ?: return true
        CcWidgetProviders.all.any { provider ->
            manager.getAppWidgetIds(ComponentName(context, provider.javaClass)).isNotEmpty()
        }
    }.getOrDefault(true)

    fun updateAllWidgets(context: Context) {
        val manager = AppWidgetManager.getInstance(context) ?: return
        redrawProviders(
            CcWidgetProviders.all,
            idsFor = { manager.getAppWidgetIds(ComponentName(context, it.javaClass)) },
            read = { readProjection(context) },
        ) { provider, ids, projection ->
            provider.renderAll(context, manager, ids, projection)
        }
    }

    private fun runOnMain(block: () -> Unit) {
        Handler(Looper.getMainLooper()).post(block)
    }
}


// 每轮只读取一次，包括文件缺失的情况。没有实例时完全跳过磁盘访问。
internal fun <P, T> redrawProviders(
    providers: List<P>,
    idsFor: (P) -> IntArray,
    read: () -> T,
    draw: (P, IntArray, T) -> Unit,
) {
    val snapshot by lazy(LazyThreadSafetyMode.NONE, read)
    for (provider in providers) {
        val ids = idsFor(provider)
        if (ids.isNotEmpty()) draw(provider, ids, snapshot)
    }
}
