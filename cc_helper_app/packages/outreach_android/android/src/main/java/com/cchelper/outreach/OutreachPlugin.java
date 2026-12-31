package com.cchelper.outreach;

import android.app.NotificationManager;
import android.app.KeyguardManager;
import android.content.Context;
import android.net.ConnectivityManager;
import android.net.NetworkCapabilities;
import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodChannel;

/** Available to both the UI and WorkManager engines. Never requests policy access. */
public final class OutreachPlugin implements FlutterPlugin {
    /** Implemented by the host application, available even when no Activity exists. */
    public interface Reviewer {
        Runnable review(String prompt, int limit, MethodChannel.Result result);
    }
    private Runnable cancel;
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
            } else if (call.method.equals("online")) {
                ConnectivityManager manager = context.getSystemService(ConnectivityManager.class);
                NetworkCapabilities caps = manager.getNetworkCapabilities(manager.getActiveNetwork());
                result.success(caps != null && caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED));
            } else if (call.method.equals("localReview")) {
                Object prompt = call.argument("prompt");
                Object limit = call.argument("limit");
                if (!(context instanceof Reviewer) || !(prompt instanceof String) || !(limit instanceof Integer)) {
                    result.error("unavailable", null, null);
                    return;
                }
                if (cancel != null) cancel.run();
                cancel = ((Reviewer) context).review((String) prompt, (Integer) limit, result);
            } else result.notImplemented();
        });
    }
    @Override public void onDetachedFromEngine(FlutterPluginBinding binding) {
        if (cancel != null) cancel.run();
        cancel = null;
        channel.setMethodCallHandler(null);
        channel = null;
    }
}
