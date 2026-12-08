package com.cchelper.app

import android.content.Context
import android.media.AudioAttributes
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Small on-demand touch pulses. Off never calls the vibrator. */
object VoiceHapticsNative {
    fun attach(context: Context, messenger: BinaryMessenger) {
        MethodChannel(messenger, "cc_helper/voice_haptics").setMethodCallHandler { call, result ->
            if (call.method != "vibrate") {
                result.notImplemented()
            } else {
                result.success(vibrate(context, call.argument<String>("strength")))
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun vibrate(context: Context, strength: String?): String {
        val pulse = when (strength) {
            "light" -> Pair(18L, 70)
            "medium" -> Pair(32L, 150)
            "strong" -> Pair(48L, 240)
            "off" -> return "off"
            else -> return "unavailable"
        }
        return try {
            if (Settings.System.getInt(context.contentResolver,
                    Settings.System.HAPTIC_FEEDBACK_ENABLED, 1) == 0) return "systemDisabled"
            val vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                context.getSystemService(VibratorManager::class.java)?.defaultVibrator
            } else context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
            if (vibrator == null || !vibrator.hasVibrator()) return "unavailable"
            val amplitude = if (vibrator.hasAmplitudeControl()) pulse.second
                else VibrationEffect.DEFAULT_AMPLITUDE
            val attributes = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()
            vibrator.vibrate(VibrationEffect.createOneShot(pulse.first, amplitude), attributes)
            "requested"
        } catch (_: Exception) {
            "unavailable"
        }
    }
}
