package com.cchelper.app.health

import android.app.Activity
import android.app.AlertDialog
import android.os.Bundle

/** 从 Health Connect 的隐私政策入口打开，不启动 Flutter 或触发数据读取。 */
class HealthPermissionsActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        AlertDialog.Builder(this, android.R.style.Theme_Material_Light_Dialog_Alert)
            .setTitle("CC 如何使用健康数据")
            .setMessage(
                "你可以分别授权 CC 读取近 7 天的步数和睡眠。CC 只从 Health Connect 读取数据。\n\n" +
                    "步数用于展示每日步数和总数。睡眠会同步到本机的睡眠记录，用于查看时段和趋势。导出备份时会包含已导入的睡眠记录。\n\n" +
                    "你可以随时在系统健康数据共享设置中撤销授权。已导入的记录会保留，可在 CC 的睡眠页删除。"
            )
            .setPositiveButton(android.R.string.ok, null)
            .setOnDismissListener { finish() }
            .show()
    }
}
