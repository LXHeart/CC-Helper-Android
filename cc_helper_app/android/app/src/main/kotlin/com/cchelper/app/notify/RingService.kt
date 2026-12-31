package com.cchelper.app.notify

import android.app.*
import android.content.*
import android.graphics.Color
import android.media.*
import android.os.*
import android.provider.Settings
import android.util.TypedValue
import java.lang.ref.WeakReference
import android.view.Gravity
import android.view.WindowManager
import android.widget.*
import com.cchelper.app.R
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** Only a validated reminder may start playback. Snoozes use a separate PendingIntent. */
class RingService : Service() {
    companion object {
        private const val CHANNEL = "cc_ringing_v1"
        fun canShow(c: Context): Boolean {
            val manager = c.getSystemService(NotificationManager::class.java)
            return manager.areNotificationsEnabled() &&
                manager.getNotificationChannel(CHANNEL)?.importance != NotificationManager.IMPORTANCE_NONE
        }
        private const val RING = "ring"
        const val STOP = "stop"
        const val LATER = "later"
        private var active: RingService? = null
        private const val IMMUTABLE = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        private var foreground = WeakReference<Activity>(null)
        fun onAppVisible(activity: Activity) {
            foreground = WeakReference(activity)
            active?.alarms?.values?.lastOrNull()?.let { active?.showAlarm(it) }
        }
        fun onAppHidden(activity: Activity) {
            if (foreground.get() === activity) foreground.clear()
        }
        private fun screenIntent(c: Context, info: Intent) = Intent(c, RingActivity::class.java)
            .putExtras(info).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        private fun screen(c: Context, id: Int, info: Intent) =
            PendingIntent.getActivity(c, id, screenIntent(c, info), IMMUTABLE)
        private fun later(c: Context, id: Int, info: Intent) = PendingIntent.getForegroundService(c,id,
            Intent(c,RingService::class.java).putExtras(info).setAction(RING), IMMUTABLE)
        fun cancel(c: Context, id: Int) {
            val pi = PendingIntent.getForegroundService(c,id,Intent(c,RingService::class.java).setAction(RING),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_NO_CREATE)
            if (pi != null) {
                c.getSystemService(AlarmManager::class.java).cancel(pi)
                pi.cancel()
            }
            active?.finishAlarm(id, false)
        }
        fun start(c: Context,id: Int,title: String,body: String): Boolean = try {
            c.startForegroundService(Intent(c,RingService::class.java).setAction(RING)
                .putExtra("id",id).putExtra("title",title).putExtra("body",body)) != null
        } catch (_: RuntimeException) { false }
        fun control(id: Int, snooze: Boolean) { active?.finishAlarm(id,snooze) }
        internal val changes = RingChanges()
        internal fun current(id: Int): Intent? =
            active?.alarms?.let { it[id] ?: it.values.lastOrNull() }
    }
    private val alarms = linkedMapOf<Int, Intent>()
    private val handler = Handler(Looper.getMainLooper())
    private var player: MediaPlayer? = null
    private val vibrator by lazy { getSystemService(Vibrator::class.java) }
    private val notifications by lazy { getSystemService(NotificationManager::class.java) }
    private val audio = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).build()
    override fun onBind(intent: Intent?) = null
    override fun onStartCommand(intent: Intent, flags: Int, startId: Int): Int {
        val id = intent.getIntExtra("id",0)
        if (intent.action != RING) {
            finishAlarm(id,intent.action == LATER)
            if (alarms.isEmpty()) stopSelf()
            return START_NOT_STICKY
        }
        active = this
        notifications.createNotificationChannel(NotificationChannel(CHANNEL,"闹钟响铃",NotificationManager.IMPORTANCE_HIGH).apply {
            setSound(null,null)
            enableVibration(false)
            lockscreenVisibility = Notification.VISIBILITY_PRIVATE
        })
        alarms[id] = intent
        changes.notifyChanged()
        startForeground(notificationId(id),notification(id,intent))
        showAlarm(intent)
        if (player == null) {
            val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
            try {
                val p = MediaPlayer()
                player = p
                p.also {
                    p.setAudioAttributes(audio)
                    p.setWakeMode(this, PowerManager.PARTIAL_WAKE_LOCK)
                    p.setDataSource(this,uri)
                    p.isLooping = true
                    p.setOnPreparedListener { if (player === it) it.start() }
                    p.setOnErrorListener { m,_,_ -> m.release(); if (player === m) player=null; true }
                    p.prepareAsync()
                }
            } catch (_: Exception) { player?.release(); player=null }
            vibrator.vibrate(VibrationEffect.createWaveform(longArrayOf(0,600,900),0),audio)
        }
        handler.postDelayed({ if (alarms[id] === intent) finishAlarm(id,false) },180_000)
        return START_NOT_STICKY
    }
    // 锁屏和息屏由系统全屏通知唤醒。亮屏时只在应用可见或用户允许跨应用显示时打开。
    private fun showAlarm(info: Intent) {
        if (!getSystemService(PowerManager::class.java).isInteractive ||
            getSystemService(KeyguardManager::class.java).isKeyguardLocked) return
        val host = foreground.get()
        if (host == null && !Settings.canDrawOverlays(this)) return
        try {
            (host ?: this).startActivity(screenIntent(this, info))
        } catch (_: RuntimeException) {
            // 系统拦截弹窗时保留响铃及通知上的关闭与稍后操作。
        }
    }

    private fun notificationId(id:Int) = id or Int.MIN_VALUE
    private fun notification(id:Int, info:Intent):Notification {
        fun action(key:String,label:String) = Notification.Action.Builder(null,label,
            PendingIntent.getService(this,id,Intent(this,RingService::class.java).setAction(key).putExtra("id",id),IMMUTABLE)).build()
        val open=screen(this,id,info)
        return Notification.Builder(this,CHANNEL).setSmallIcon(R.drawable.ic_notification)
            .apply {
                if (Build.VERSION.SDK_INT >= 31) setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
            }
            .setContentTitle(info.getStringExtra("title")).setContentText(info.getStringExtra("body"))
            .setCategory(Notification.CATEGORY_ALARM).setOngoing(true).setOnlyAlertOnce(true)
            .setContentIntent(open).setFullScreenIntent(open,true)
            .addAction(action(LATER,"稍后 10 分钟")).addAction(action(STOP,"关闭闹钟")).build()
    }
    private fun finishAlarm(id:Int,snooze:Boolean) {
        val info=alarms[id] ?: return
        if(snooze) {
            try {
                getSystemService(AlarmManager::class.java).setAlarmClock(
                    AlarmManager.AlarmClockInfo(System.currentTimeMillis()+600_000,null),later(this,id,info))
            } catch (_: SecurityException) {
                Toast.makeText(this,"请先允许闹钟和提醒权限",Toast.LENGTH_LONG).show()
                return
            }
        }
        alarms.remove(id)
        changes.notifyChanged()
        if(alarms.isEmpty()) {
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
        } else {
            val other=alarms.entries.last()
            startForeground(notificationId(other.key),notification(other.key,other.value))
        }
        notifications.cancel(notificationId(id))
    }
    override fun onDestroy() {
        if (active === this) {
            active = null
            changes.notifyChanged()
        }
        handler.removeCallbacksAndMessages(null)
        player?.release()
        vibrator.cancel()
        alarms.keys.forEach { notifications.cancel(notificationId(it)) }
        super.onDestroy()
    }
}

// All changes and lifecycle callbacks run on the main looper.
internal class RingChanges {
    private val observers = mutableSetOf<() -> Unit>()
    fun start(observer: () -> Unit) {
        if (observers.add(observer)) observer()
    }
    fun stop(observer: () -> Unit) { observers.remove(observer) }
    fun notifyChanged() { observers.toList().forEach { it() } }
}

class RingActivity : Activity() {
    private var renderedAlarm: Intent? = null
    private val refresh = {
        val next = RingService.current(intent.getIntExtra("id", 0))
        if (!isFinishing) {
            if (next == null) finish()
            else if (next !== renderedAlarm) {
                setIntent(next)
                render()
                renderedAlarm = next
            }
        }
    }
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if(Build.VERSION.SDK_INT>=27) { setShowWhenLocked(true); setTurnScreenOn(true) }
        else window.addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON or WindowManager.LayoutParams.FLAG_SECURE)
    }
    override fun onStart() {
        super.onStart()
        RingService.changes.start(refresh)
    }
    override fun onStop() {
        RingService.changes.stop(refresh)
        super.onStop()
    }
    override fun onNewIntent(next:Intent) { super.onNewIntent(next); setIntent(next); refresh() }
    private fun render() {
        val id = intent.getIntExtra("id", 0)
        fun dp(value: Int) = TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP, value.toFloat(), resources.displayMetrics
        ).toInt()
        val layout = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(dp(24), dp(24), dp(24), dp(24))
        }
        fun caption(value: String?, size: Float) {
            if (value.isNullOrBlank()) return
            layout.addView(TextView(this).apply {
                text = value
                textSize = size
                gravity = Gravity.CENTER
                setTextColor(Color.WHITE)
                setPadding(0, dp(4), 0, dp(12))
            })
        }
        caption("CC Helper  ·  闹钟",16f)
        caption(SimpleDateFormat("HH:mm",Locale.getDefault()).format(Date()),56f)
        caption(intent.getStringExtra("title"),25f)
        caption(intent.getStringExtra("body"),16f)
        for (snooze in listOf(true, false)) {
            layout.addView(Button(this).apply {
                text = if (snooze) "稍后 10 分钟" else "关闭闹钟"
                minHeight = dp(48)
                setOnClickListener { RingService.control(id, snooze) }
            }, LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT)
        }
        setContentView(ScrollView(this).apply {
            isFillViewport = true
            setBackgroundColor(Color.rgb(18, 24, 31))
            addView(layout)
        })
    }
}
