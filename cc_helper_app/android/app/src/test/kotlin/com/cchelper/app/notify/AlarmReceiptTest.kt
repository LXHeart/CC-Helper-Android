package com.cchelper.app.notify

import org.junit.Assert.assertEquals
import org.junit.Test

class AlarmReceiptTest {
    @Test fun exactAndPermissionRace() {
        val calls = mutableListOf<String>()
        val fallback = { calls.add("ordinary"); Unit }
        assertEquals(AlarmReceipt.exact, registerAlarm(true, false, { calls.add("exact") }, fallback))
        assertEquals(AlarmReceipt.approximate, registerAlarm(true, false, { throw SecurityException() }, fallback))
        assertEquals(AlarmReceipt.approximate, registerAlarm(false, false, { error("unexpected") }, fallback))
        assertEquals(listOf("exact", "ordinary", "ordinary"), calls)
    }

    @Test fun rejectionAndRingingNeverPretendSuccess() {
        var fallback = false
        assertEquals(AlarmReceipt.failed, registerAlarm(true, true, { throw SecurityException() }, { fallback = true }))
        assertEquals(AlarmReceipt.failed, registerAlarm(true, false, { error("rejected") }, { fallback = true }))
        assertEquals(AlarmReceipt.failed, registerAlarm(false, false, {}, { error("rejected") }))
        assertEquals(false, fallback)
    }
}
