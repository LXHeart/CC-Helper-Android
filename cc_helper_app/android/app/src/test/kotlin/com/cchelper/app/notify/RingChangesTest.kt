package com.cchelper.app.notify

import org.junit.Assert.assertEquals
import org.junit.Test

class RingChangesTest {
    @Test fun visibleOnlyAndResumesWithLatestState() {
        val changes = RingChanges()
        var active: Int? = 1
        val seen = mutableListOf<Int?>()
        val refresh: () -> Unit = { seen.add(active) }
        changes.start(refresh)
        changes.start(refresh)
        changes.stop(refresh)
        active = 2
        changes.notifyChanged()
        assertEquals(listOf(1), seen)
        changes.start(refresh)
        active = null
        changes.notifyChanged()
        changes.stop(refresh)
        changes.notifyChanged()
        assertEquals(listOf(1, 2, null), seen)
    }
}
