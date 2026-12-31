package com.cchelper.app.health

import android.app.Activity
import android.os.Build
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.PermissionController
import androidx.health.connect.client.permission.HealthPermission
import androidx.health.connect.client.records.metadata.Device
import androidx.health.connect.client.records.metadata.DataOrigin
import androidx.health.connect.client.records.SleepSessionRecord
import androidx.health.connect.client.records.StepsRecord
import androidx.health.connect.client.request.AggregateGroupByPeriodRequest
import androidx.health.connect.client.request.ReadRecordsRequest
import androidx.health.connect.client.time.TimeRangeFilter
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import java.time.Instant
import java.time.LocalDate
import java.time.Period
import java.time.ZoneId

/** Health Connect 原生桥：只读取睡眠和步数，不写入健康数据。 */
class HealthConnectNative(private val activity: Activity) {
    companion object {
        const val CHANNEL = "cc_helper/health_connect"
        private const val REQUEST_HEALTH_PERMISSIONS = 0x5AF9

        private val sleepPermission = HealthPermission.getReadPermission(SleepSessionRecord::class)
        private val stepsPermission = HealthPermission.getReadPermission(StepsRecord::class)
    }

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val permissionContract = PermissionController.createRequestPermissionResultContract()
    private var pendingPermissionResult: MethodChannel.Result? = null

    fun attach(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            handle(call, result)
        }
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "status" -> result.success(mapOf("status" to sdkStatus()))
            "permissions" -> readPermissions(result)
            "requestPermissions" -> requestPermissions(call.argument<String>("type"), result)
            "read" -> readHealthData(result)
            "openSettings" -> result.success(openSettings())
            else -> result.notImplemented()
        }
    }

    private fun sdkStatus(): String {
        return when (HealthConnectClient.getSdkStatus(activity)) {
            HealthConnectClient.SDK_AVAILABLE -> "available"
            HealthConnectClient.SDK_UNAVAILABLE_PROVIDER_UPDATE_REQUIRED ->
                "providerUpdateRequired"
            else -> "unavailable"
        }
    }

    private fun clientOrNull(): HealthConnectClient? {
        if (sdkStatus() != "available") return null
        return HealthConnectClient.getOrCreate(activity)
    }

    private fun permissionState(granted: Set<String>): Map<String, Any> {
        return mapOf(
            "status" to sdkStatus(),
            "sleep" to granted.contains(
                HealthPermission.getReadPermission(SleepSessionRecord::class)
            ),
            "steps" to granted.contains(
                HealthPermission.getReadPermission(StepsRecord::class)
            ),
            "granted" to granted.toList()
        )
    }

    private fun readPermissions(result: MethodChannel.Result) {
        scope.launch {
            try {
                val client = clientOrNull()
                if (client == null) {
                    result.success(permissionState(emptySet()))
                    return@launch
                }
                val granted = client.permissionController.getGrantedPermissions()
                result.success(permissionState(granted))
            } catch (error: Exception) {
                result.error("health_connect_error", error.message, null)
            }
        }
    }

    private fun requestPermissions(type: String?, result: MethodChannel.Result) {
        if (pendingPermissionResult != null) {
            result.error("health_connect_busy", "授权请求正在进行。", null)
            return
        }
        if (sdkStatus() != "available") {
            result.error(
                "health_connect_unavailable",
                "当前手机的 Health Connect 不可用，请先安装或更新系统健康数据服务。",
                null
            )
            return
        }
        pendingPermissionResult = result
        try {
            val permissions = when (type) {
                "sleep" -> setOf(sleepPermission)
                "steps" -> setOf(stepsPermission)
                else -> setOf(sleepPermission, stepsPermission)
            }
            // Android 14 起合约产生的是 Activity Result 内部权限请求，不能直接作为页面启动。
            if (Build.VERSION.SDK_INT >= 34) {
                activity.requestPermissions(permissions.toTypedArray(), REQUEST_HEALTH_PERMISSIONS)
            } else {
                val intent = permissionContract.createIntent(activity, permissions)
                activity.startActivityForResult(intent, REQUEST_HEALTH_PERMISSIONS)
            }
        } catch (error: Exception) {
            pendingPermissionResult = null
            result.error("health_connect_request_failed", error.message, null)
        }
    }

    /** 授权、拒绝和取消都重新查询系统，保留之前已授权的其他类型。 */
    fun onPermissionResult(requestCode: Int): Boolean {
        if (requestCode != REQUEST_HEALTH_PERMISSIONS) return false
        val pending = pendingPermissionResult ?: return true
        pendingPermissionResult = null
        readPermissions(pending)
        return true
    }

    private fun readHealthData(result: MethodChannel.Result) {
        scope.launch {
            try {
                val client = clientOrNull()
                if (client == null) {
                    result.error(
                        "health_connect_unavailable",
                        "当前手机的 Health Connect 不可用。",
                        null
                    )
                    return@launch
                }
                val granted = client.permissionController.getGrantedPermissions()
                if (sleepPermission !in granted && stepsPermission !in granted) {
                    result.success(mapOf("permissionRequired" to true))
                    return@launch
                }

                val now = Instant.now()
                val start = LocalDate.now().minusDays(6)
                    .atStartOfDay(ZoneId.systemDefault())
                    .toInstant()
                val timeRange = TimeRangeFilter.between(start, now)
                val sleepRecords = mutableListOf<SleepSessionRecord>()
                if (sleepPermission in granted) {
                    var pageToken: String? = null
                    do {
                        val response = client.readRecords(
                            ReadRecordsRequest<SleepSessionRecord>(
                                SleepSessionRecord::class,
                                timeRange,
                                emptySet<DataOrigin>(),
                                false,
                                1000,
                                pageToken
                            )
                        )
                        sleepRecords.addAll(response.records)
                        pageToken = response.pageToken
                    } while (pageToken != null && sleepRecords.size < 5000)

                }
                val stepsByDay = if (stepsPermission in granted) client.aggregateGroupByPeriod(
                    AggregateGroupByPeriodRequest(
                        metrics = setOf(StepsRecord.COUNT_TOTAL),
                        timeRangeFilter = TimeRangeFilter.between(
                            start.atZone(ZoneId.systemDefault()).toLocalDateTime(),
                            now.atZone(ZoneId.systemDefault()).toLocalDateTime()
                        ),
                        timeRangeSlicer = Period.ofDays(1),
                        dataOriginFilter = emptySet()
                    )
                ) else emptyList()
                val dailySteps = stepsByDay.map { group ->
                    mapOf(
                        "date" to group.startTime.toLocalDate().toString(),
                        "steps" to (group.result.get(StepsRecord.COUNT_TOTAL) ?: 0L)
                    )
                }
                val steps = dailySteps.sumOf { it["steps"] as Long }
                val sleep = sleepRecords.map { record ->
                    mapOf(
                        "id" to record.metadata.id,
                        "modifiedMs" to record.metadata.lastModifiedTime.toEpochMilli(),
                        "startMs" to record.startTime.toEpochMilli(),
                        "endMs" to record.endTime.toEpochMilli(),
                        "startOffset" to record.startZoneOffset?.totalSeconds,
                        "endOffset" to record.endZoneOffset?.totalSeconds,
                        "startIso" to record.startTime.toString(),
                        "endIso" to record.endTime.toString(),
                        "source" to record.metadata.dataOrigin.packageName,
                        "deviceType" to deviceTypeName(record.metadata.device?.type),
                        "manufacturer" to record.metadata.device?.manufacturer,
                        "model" to record.metadata.device?.model
                    )
                }
                val origins = (
                    stepsByDay.flatMap { it.result.dataOrigins }.map { it.packageName } +
                        sleepRecords.map { it.metadata.dataOrigin.packageName }
                    ).distinct()
                result.success(
                    mapOf(
                        "permissionRequired" to false,
                        "steps" to steps,
                        "dailySteps" to dailySteps,
                        "sleep" to sleep,
                        "origins" to origins,
                        "readAt" to now.toEpochMilli()
                    )
                )
            } catch (error: Exception) {
                result.error("health_connect_read_failed", error.message, null)
            }
        }
    }

    private fun openSettings(): Boolean {
        return try {
            activity.startActivity(HealthConnectClient.getHealthConnectManageDataIntent(activity))
            true
        } catch (error: Exception) {
            false
        }
    }

    private fun deviceTypeName(type: Int?): String = when (type) {
        Device.TYPE_WATCH -> "watch"
        Device.TYPE_PHONE -> "phone"
        Device.TYPE_SCALE -> "scale"
        Device.TYPE_RING -> "ring"
        Device.TYPE_FITNESS_BAND -> "fitnessBand"
        Device.TYPE_CHEST_STRAP -> "chestStrap"
        Device.TYPE_HEAD_MOUNTED -> "headMounted"
        Device.TYPE_SMART_DISPLAY -> "smartDisplay"
        Device.TYPE_UNKNOWN -> "unknown"
        else -> null
    } ?: "unknown"

    fun dispose() {
        val pending = pendingPermissionResult
        pendingPermissionResult = null
        try {
            pending?.error("health_connect_cancelled", "授权请求已中断。", null)
        } catch (_: Exception) {
        }
        scope.cancel()
    }
}
