package com.cchelper.outreach;

import android.app.NotificationManager;
import android.app.KeyguardManager;
import android.content.Context;
import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodChannel;

/** Available to both the UI and WorkManager engines. Never requests policy access. */
public final class OutreachPlugin implements FlutterPlugin {
    private MethodChannel channel;
    @Override public void onAttachedToEngine(FlutterPluginBinding binding) {
        Context context = binding.getApplicationContext();
        channel = new MethodChannel(binding.getBinaryMessenger(), "cc_helper/outreach");
        channel.setMethodCallHandler((call, result) -> {
            if (call.method.equals("unlocked")) {
                result.success(!context.getSystemService(KeyguardManager.class).isDeviceLocked());
            } else if (call.method.equals("available")) {
                NotificationManager manager = context.getSystemService(NotificationManager.class);
                result.success(manager.areNotificationsEnabled() && manager.getCurrentInterruptionFilter()
                    == NotificationManager.INTERRUPTION_FILTER_ALL);
            } else result.notImplemented();
        });
    }
    @Override public void onDetachedFromEngine(FlutterPluginBinding binding) {
        channel.setMethodCallHandler(null);
        channel = null;
    }
}
