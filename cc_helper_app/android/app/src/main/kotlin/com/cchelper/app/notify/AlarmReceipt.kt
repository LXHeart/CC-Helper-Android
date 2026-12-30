package com.cchelper.app.notify

internal enum class AlarmReceipt { exact, approximate, failed }

/** 权限检查与系统提交之间可能撤权。响铃必须精确，普通通知才允许降级。 */
internal fun registerAlarm(
    exact: Boolean,
    ringing: Boolean,
    submitExact: () -> Unit,
    submitApproximate: () -> Unit,
): AlarmReceipt {
    try {
        if (exact) {
            try {
                submitExact()
                return AlarmReceipt.exact
            } catch (_: SecurityException) {
                // 仅权限变化可以退回普通排程。
            }
        }
        if (ringing) return AlarmReceipt.failed
        submitApproximate()
        return AlarmReceipt.approximate
    } catch (_: RuntimeException) {
        return AlarmReceipt.failed
    }
}
