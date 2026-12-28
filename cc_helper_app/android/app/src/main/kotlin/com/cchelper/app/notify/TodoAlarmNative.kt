package com.cchelper.app.notify

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Build
import android.os.Handler
import android.os.Looper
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
import java.util.concurrent.atomic.AtomicBoolean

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
 *   · 失败不抛出通道外：schedule 失败回 false（Dart 侧如实降级）；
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
    fun attachAlarmChannel(context: Context, messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL_ALARM).setMethodCallHandler { call, result ->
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
                    result.success(false)
                    return
                }
                val timedTodo = call.argument<Boolean>("timedTodo") == true
                val ok = scheduleAlarm(context, id, at, exact, timedTodo, payload)
                Log.i(TAG, "schedule: id=$id at=$at requestedExact=$exact ok=$ok")
                result.success(ok)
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
    ): Boolean {
        return try {
            val pi = pendingIntent(context, id, payloadJson)
            val am = alarmManager(context)
            if (org.json.JSONObject(payloadJson).optBoolean("ringing")) {
                if (!canScheduleExact(context)) {
                    am.cancel(pi)
                    return false
                }
                am.setAlarmClock(AlarmManager.AlarmClockInfo(at,null),pi)
                return true
            }
            if (exact && canScheduleExact(context)) {
                // 真我 Android 17 即使已允许后台运行，也会扩大普通精确闹钟的时间窗。
                if (timedTodo && Build.BRAND.equals("realme", ignoreCase = true) &&
                    Build.VERSION.SDK_INT >= 37
                ) {
                    try {
                        am.setAlarmClock(AlarmManager.AlarmClockInfo(at, showTodos(context)), pi)
                        Log.i(TAG, "setAlarmClock: id=$id at=$at")
                        return true
                    } catch (error: RuntimeException) {
                        Log.w(TAG, "setAlarmClock failed, retry exact: $error")
                    }
                }
                try {
                    am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
                    return true
                } catch (error: SecurityException) {
                    // 检查权限和提交之间可能被撤权，按原时刻退回普通提醒。
                    Log.w(TAG, "exact alarm denied, retry inexact: $error")
                }
            }
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
            true
        } catch (error: Exception) {
            Log.w(TAG, "schedule failed: $error")
            false
        }
    }

    /**
     * 启动 headless 引擎并把载荷送进 Dart（receiver 路径）。
     *
     * @return false = 没能启动（未登记回调句柄 / 引擎起不来）→ 调用方立即
     *   finish（Q4 兜底：周期扫描的 todo 对账段稍后再评估）。
     */
    fun startHeadless(context: Context, payloadJson: String, onDone: () -> Unit): Boolean {
        val appContext = context.applicationContext
        val handle = callbackHandle(appContext)
        Log.i(TAG, "startHeadless")
        if (handle == 0L) {
            Log.w(TAG, "no callback handle; skip headless dispatch (scan will reconcile)")
            onDone()
            return false
        }
        val mainHandler = Handler(Looper.getMainLooper())
        val loader: FlutterLoader = FlutterInjector.instance().flutterLoader()
        if (!loader.initialized()) {
            loader.startInitialization(appContext)
        }
        try {
            loader.ensureInitializationCompleteAsync(appContext, null, mainHandler) {
                var engine: FlutterEngine? = null
                try {
                    engine = FlutterEngine(appContext)
                    // headless 引擎也要能排顺延 alarm（门 6 的 deferred 路径）。
                    attachAlarmChannel(appContext, engine.dartExecutor.binaryMessenger)
                    val info = FlutterCallbackInformation.lookupCallbackInformation(handle)
                    if (info == null) {
                        Log.w(TAG, "callback info not found for handle $handle")
                        engine.destroy()
                        onDone()
                        return@ensureInitializationCompleteAsync
                    }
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
                    // Q4 超时守卫：9 秒还没跑完 → 主动收尾（兜底扫描稍后再对账）。
                    mainHandler.postDelayed(finishOnce, HEADLESS_TIMEOUT_MS)
                    val bgChannel = MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL_BG)
                    bgChannel.setMethodCallHandler { call, result ->
                        if (call.method != "ready") {
                            result.notImplemented()
                            return@setMethodCallHandler
                        }
                        result.success(true)
                        // 处理器已就位（Dart 侧先登记后发 ready，无竞态）→ 送载荷。
                        bgChannel.invokeMethod(
                            "run",
                            mapOf("payload" to payloadJson),
                            object : MethodChannel.Result {
                                override fun success(p0: Any?) {
                                    finishOnce.run()
                                }
                                override fun error(p0: String, p1: String?, p2: Any?) =
                                    finishOnce.run()
                                override fun notImplemented() = finishOnce.run()
                            },
                        )
                    }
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
            return true
        } catch (error: Exception) {
            Log.w(TAG, "headless init failed: $error")
            onDone()
            return false
        }
    }
}
