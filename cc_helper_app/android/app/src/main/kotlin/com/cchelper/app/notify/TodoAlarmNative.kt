package com.cchelper.app.notify

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import com.cchelper.app.MainActivity
import com.cchelper.app.widget.CcWidgetProvider
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.embedding.engine.loader.FlutterLoader
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.FlutterCallbackInformation
import java.util.concurrent.ScheduledThreadPoolExecutor
import java.util.concurrent.TimeUnit

/**
 * todo 提醒的自建原生 alarm 桥（批 9 S4 · 工程设计 §3.2）。
 *
 * 【职责】
 *   · `cc_helper/alarm` 通道：schedule / cancel / canScheduleExactAlarms /
 *     configure（登记 headless 回调句柄）；
 *   · headless 启动：receiver 收到触发后按回调句柄起一个后台 Flutter 引擎，
 *     把最小载荷送进 Dart（发布门 / 恢复对账在 Dart 侧跑——原生 receiver
 *     **不做任何业务裁决**，可行性 §4.5「不能仅用 Dart 排程前检查」的反面：
 *     也不在原生补第二套门）。
 *
 * 【Q4 · receiver ~10 秒边界】
 *   onReceive 里 goAsync() 保活进程；headless 引擎跑完（或 9 秒超时）才
 *   finish。超时 = 本轮放弃（不假报已处理）；挂起/漏掉的状态由周期扫描的
 *   todo 对账段兜底再评估（`runTodoReconcileSegment`）。
 *
 * 【纪律】
 *   · 全部主线程操作（FlutterEngine / MethodChannel 都是 @UiThread）；
 *   · 失败不抛出通道外：schedule 返回实际提交方式，失败回 failed（Dart 侧如实降级）；
 *   · alarm id = Dart 传入的稳定 id（FNV-1a of "todo-alarm|<todoId>"），
 *     与 flutter_local_notifications 的通知 id 命名空间隔离。
 */
object TodoAlarmNative {
    const val CHANNEL_ALARM = "cc_helper/alarm"
    const val CHANNEL_BG = "cc_helper/alarm_bg"
    const val ACTION_ALARM_FIRE = "com.cchelper.app.TODO_ALARM_FIRE"
    const val EXTRA_PAYLOAD = "payload"

    private const val TAG = "TodoAlarmNative"
    private const val PREFS = "cc_helper_todo_alarm"
    private const val KEY_CALLBACK_HANDLE = "callbackHandle"

    /** headless 引擎的总预算（Q4：onReceive ~10 秒边界内留 1 秒余量）。 */
    private const val HEADLESS_TIMEOUT_MS = 9_000L

    private fun prefs(context: Context): SharedPreferences =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    /** 把 Dart 传来的 headless 回调句柄落盘（receiver 稍后按它启动 isolate）。 */
    fun storeCallbackHandle(context: Context, handle: Long) {
        prefs(context).edit().putLong(KEY_CALLBACK_HANDLE, handle).apply()
    }

    fun callbackHandle(context: Context): Long =
        prefs(context).getLong(KEY_CALLBACK_HANDLE, 0L)

    /**
     * 在指定引擎上挂 `cc_helper/alarm` 处理器。
     *
     * ⚠️ 前台（MainActivity）与 headless 引擎都要挂——发布门的 DND 顺延
     *   （门 6）在 headless isolate 里也要能排顺延 alarm。
     */
    fun attachAlarmChannel(
        context: Context,
        messenger: BinaryMessenger,
        active: () -> Boolean = { true },
    ) {
        MethodChannel(messenger, CHANNEL_ALARM).setMethodCallHandler { call, result ->
            // 超时后销毁引擎要等主线程，已排队的后台响铃或重排请求也必须失效。
            if (!active()) {
                result.error("expired", null, null)
                return@setMethodCallHandler
            }
            handleAlarmCall(context.applicationContext, call, result)
        }
    }

    private fun handleAlarmCall(context: Context, call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "canShowRing" -> result.success(RingService.canShow(context))
            "ring" -> {
                val id = call.argument<Number>("id")!!.toInt()
                val prefix = if (call.argument<Boolean>("schedule")==true) "schedule:" else "todo:"
                val revision = call.argument<Number>("revision")!!.toLong()
                context.getSharedPreferences(PREFS,0).edit().putLong(prefix+id,revision).apply()
                result.success(RingService.start(context,id,call.argument<String>("title").orEmpty(),call.argument<String>("body").orEmpty()))
            }
            "syncSchedules", "syncTodos" -> {
                val records = call.argument<Map<String,Number>>("records").orEmpty()
                val prefix = if (call.method=="syncSchedules") "schedule:" else "todo:"
                val prefs=context.getSharedPreferences(PREFS,0)
                val edit=prefs.edit()
                for ((key,old) in prefs.all) {
                    if (!key.startsWith(prefix)) continue
                    val name=key.removePrefix(prefix)
                    val id=name.toIntOrNull() ?: continue
                    val current=records[name]?.toLong()
                    if (current==null) {
                        alarmManager(context).cancel(pendingIntent(context,id,""))
                        edit.remove(key)
                    }
                    if (current!=old) RingService.cancel(context,id)
                }
                for ((id,revision) in records) edit.putLong(prefix+id,revision.toLong())
                edit.apply()
                result.success(true)
            }
            "configure" -> {
                val handle = call.argument<Number>("handle")?.toLong()
                // ⚠️ debug（JIT）句柄是**负数**（kernel blob 偏移），release 是正数
                //   → 只拒 0（未登记），不按正负拒绝（workmanager 同款约定）。
                if (handle == null || handle == 0L) {
                    Log.i(TAG, "configure: invalid handle=$handle")
                    result.success(false)
                    return
                }
                storeCallbackHandle(context, handle)
                Log.i(TAG, "configure: callback handle stored ($handle)")
                result.success(true)
            }
            "lastScheduleResult" -> result.success(prefs(context).getString("lastScheduleResult", null))
            "canScheduleExactAlarms" -> {
                result.success(canScheduleExact(context))
            }
            "schedule" -> {
                val id = call.argument<Number>("id")?.toInt()
                val at = call.argument<Number>("at")?.toLong()
                val exact = call.argument<Boolean>("exact") == true
                val payload = call.argument<String>("payload")
                if (id == null || at == null || payload == null) {
                    Log.i(TAG, "schedule: invalid args")
                    result.success(AlarmReceipt.failed.name)
                    return
                }
                val timedTodo = call.argument<Boolean>("timedTodo") == true
                val receipt = scheduleAlarm(context, id, at, exact, timedTodo, payload)
                prefs(context).edit().putString("lastScheduleResult", receipt.name).apply()
                result.success(receipt.name)
            }
            "cancel" -> {
                val id = call.argument<Number>("id")?.toInt()
                if (id == null) {
                    result.success(false)
                    return
                }
                try {
                    alarmManager(context).cancel(pendingIntent(context, id, ""))
                    Log.i(TAG, "cancel: id=$id")
                    result.success(true)
                } catch (error: Exception) {
                    Log.w(TAG, "cancel failed: $error")
                    result.success(false)
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun alarmManager(context: Context): AlarmManager =
        context.getSystemService(Context.ALARM_SERVICE) as AlarmManager

    fun canScheduleExact(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return true
        return try {
            alarmManager(context).canScheduleExactAlarms()
        } catch (error: Exception) {
            false
        }
    }

    private fun pendingIntent(context: Context, id: Int, payloadJson: String): PendingIntent {
        val intent = Intent(context, TodoAlarmReceiver::class.java)
            .setAction(ACTION_ALARM_FIRE)
        if (payloadJson.isNotEmpty()) {
            intent.putExtra(EXTRA_PAYLOAD, payloadJson).putExtra("requestId",id)
        }
        return PendingIntent.getBroadcast(
            context,
            id,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    // 系统的下一次闹钟入口打开待办列表。到点仍由原来的广播走发布校验。
    private fun showTodos(context: Context): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            action = CcWidgetProvider.ACTION_WIDGET_OPEN
            putExtra(CcWidgetProvider.EXTRA_WIDGET_TARGET, "todo")
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        return PendingIntent.getActivity(context, 0, intent, PendingIntent.FLAG_IMMUTABLE)
    }

    // Keep tomorrow scheduled even if engine startup times out. Dart reconciles edits and DND.
    fun renewHabit(context: Context, intent: Intent, payload: String) {
        if (!intent.hasExtra("requestId")) return
        val json=org.json.JSONObject(payload)
        if (!json.has("habitId")) return
        val minute=json.getInt("reminderMinute")
        if (minute !in 0..1439) return
        val next=java.util.Calendar.getInstance().apply {
            add(java.util.Calendar.DAY_OF_MONTH,1)
            set(java.util.Calendar.HOUR_OF_DAY,minute/60)
            set(java.util.Calendar.MINUTE,minute%60)
            set(java.util.Calendar.SECOND,0)
            set(java.util.Calendar.MILLISECOND,0)
        }
        json.put("dateKey",java.text.SimpleDateFormat("yyyy-MM-dd",java.util.Locale.US).format(next.time))
        scheduleAlarm(context,intent.getIntExtra("requestId",0),next.timeInMillis,true,false,json.toString())
    }

    private fun scheduleAlarm(
        context: Context,
        id: Int,
        at: Long,
        exact: Boolean,
        timedTodo: Boolean,
        payloadJson: String,
    ): AlarmReceipt {
        return try {
            val pi = pendingIntent(context, id, payloadJson)
            val am = alarmManager(context)
            val ringing = org.json.JSONObject(payloadJson).optBoolean("ringing")
            val receipt = registerAlarm(
                exact = (exact || ringing) && canScheduleExact(context),
                ringing = ringing,
                submitExact = {
                    if (ringing) {
                        am.setAlarmClock(AlarmManager.AlarmClockInfo(at, null), pi)
                    } else if (timedTodo && Build.BRAND.equals("realme", ignoreCase = true) &&
                        Build.VERSION.SDK_INT >= 37
                    ) {
                        try {
                            am.setAlarmClock(AlarmManager.AlarmClockInfo(at, showTodos(context)), pi)
                        } catch (error: RuntimeException) {
                            am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
                        }
                    } else {
                        am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
                    }
                },
                submitApproximate = { am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi) },
            )
            if (ringing && receipt == AlarmReceipt.failed) am.cancel(pi)
            receipt
        } catch (error: Exception) {
            Log.w(TAG, "schedule failed: $error")
            AlarmReceipt.failed
        }
    }

    private val timeoutExecutor = ScheduledThreadPoolExecutor(1).apply {
        removeOnCancelPolicy = true
    }

    /** 广播结束不依赖主线程空闲。引擎只在主线程创建和销毁，包括构造期间超时的情况。 */
    fun startHeadless(
        appContext: Context,
        receivedAt: Long,
        payloadJson: String,
        beforeInit: () -> Unit = {},
        onDone: () -> Unit,
    ) {
        val main = Handler(Looper.getMainLooper())
        var engine: FlutterEngine? = null
        val dispatch = HeadlessDispatch(
            deadline = receivedAt + HEADLESS_TIMEOUT_MS,
            now = SystemClock::elapsedRealtime,
            schedule = { delay, finish ->
                val timer = timeoutExecutor.schedule({ finish() }, delay, TimeUnit.MILLISECONDS)
                val cancel: () -> Unit = { timer.cancel(false) }
                cancel
            },
            onError = { Log.w(TAG, "headless dispatch failed: ${it.javaClass.simpleName}") },
            onDone = {
                // 即使超时发生在 FlutterEngine 构造内部，也等主线程赋值后再释放。
                main.post {
                    try {
                        engine?.destroy()
                    } catch (error: Exception) {
                        Log.w(TAG, "engine destroy failed: ${error.javaClass.simpleName}")
                    }
                }
                onDone()
            },
        )
        dispatch.start {
            beforeInit()
            if (!dispatch.active()) return@start
            val handle = callbackHandle(appContext)
            if (handle == 0L || !dispatch.active()) {
                dispatch.finish()
                return@start
            }
            val loader: FlutterLoader = FlutterInjector.instance().flutterLoader()
            if (!loader.initialized()) loader.startInitialization(appContext)
            if (!dispatch.active()) return@start
            loader.ensureInitializationCompleteAsync(appContext, null, main) {
                dispatch.guarded {
                    val created = FlutterEngine(appContext)
                    engine = created
                    if (!dispatch.active()) return@guarded
                    val info = FlutterCallbackInformation.lookupCallbackInformation(handle)
                    if (info == null) {
                        dispatch.finish()
                        return@guarded
                    }
                    val executor = created.dartExecutor
                    attachAlarmChannel(appContext, executor.binaryMessenger, dispatch::active)
                    val bgChannel = MethodChannel(executor.binaryMessenger, CHANNEL_BG)
                    var sent = false
                    bgChannel.setMethodCallHandler { call, result ->
                        dispatch.guarded ready@{
                            if (call.method != "ready" || sent) {
                                result.notImplemented()
                                return@ready
                            }
                            sent = true
                            result.success(true)
                            if (!dispatch.active()) return@ready
                            bgChannel.invokeMethod(
                                "run",
                                mapOf("payload" to payloadJson),
                                object : MethodChannel.Result {
                                    override fun success(p0: Any?) = dispatch.finish()
                                    override fun error(p0: String, p1: String?, p2: Any?) = dispatch.finish()
                                    override fun notImplemented() = dispatch.finish()
                                },
                            )
                        }
                    }
                    val callback = DartExecutor.DartCallback(appContext.assets, loader.findAppBundlePath(), info)
                    if (dispatch.active()) executor.executeDartCallback(callback)
                }
            }
        }
    }
}
