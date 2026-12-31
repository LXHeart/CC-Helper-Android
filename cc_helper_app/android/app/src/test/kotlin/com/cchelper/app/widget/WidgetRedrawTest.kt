package com.cchelper.app.widget

import org.junit.Assert.assertEquals
import org.junit.Test

class WidgetRedrawTest {
    @Test
    fun redrawReadsOneVersionEvenIfMissing() {
        for (exists in listOf(true, false)) {
            var reads = 0
            val versions = mutableListOf<Int?>()
            redrawProviders(
                (1..6).toList(),
                { intArrayOf(it) },
                { reads++; if (exists) reads else null },
            ) { _, _, value -> versions.add(value) }
            assertEquals(1, reads)
            assertEquals(List(6) { if (exists) 1 else null }, versions)
        }
    }

    @Test
    fun noInstancesSkipsDisk() {
        redrawProviders(listOf(1, 2), { intArrayOf() }, { error("unexpected read") }) {
            _, _, _ -> error("unexpected draw")
        }
    }
}
