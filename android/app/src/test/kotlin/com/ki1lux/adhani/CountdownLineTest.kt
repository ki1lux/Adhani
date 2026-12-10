package com.ki1lux.adhani

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * PERSONAL BUILD (main only): what PrayerCountdownService writes on each
 * tick, in the old service's format. The state is WidgetState's (tested in
 * WidgetStateTest); this checks the wording and the seconds.
 */
class CountdownLineTest {

    private val names = arrayOf("", "الفجر", "الظهر", "العصر", "المغرب", "العشاء")
    private val footer = "باتنة • 18 جمادى الآخرة 1448"
    private val adhan = 1_796_083_200_000L
    private val time: (Long) -> String = { "15:05" }

    private fun snapshot(phase: WidgetState.Phase) =
        WidgetState.Snapshot(3, phase, adhan, 0, BooleanArray(6), adhan + 30 * 60_000L)

    @Test
    fun `counts down with hours, minutes and seconds`() {
        val now = adhan - (2 * 3600 + 15 * 60 + 30) * 1_000L
        val line = CountdownLine.of(snapshot(WidgetState.Phase.TO_ADHAN), names, footer, now, time)
        assertEquals(footer, line.title)
        assertEquals("02:15:30 — العصر 15:05", line.text)
        assertFalse(line.urgent)
    }

    @Test
    fun `drops the hours under an hour and never shows zero early`() {
        val line = CountdownLine.of(snapshot(WidgetState.Phase.TO_ADHAN), names, footer, adhan - 400L, time)
        assertEquals("00:01 — العصر 15:05", line.text)
    }

    @Test
    fun `counts up in red inside the Iqamah window`() {
        val now = adhan + (5 * 60 + 12) * 1_000L + 700L
        val line = CountdownLine.of(snapshot(WidgetState.Phase.SINCE_ADHAN), names, footer, now, time)
        assertEquals("05:12+ — العصر 15:05", line.text)
        assertTrue(line.urgent)
    }

    @Test
    fun `falls back when there is no city, date or schedule`() {
        val noFooter = CountdownLine.of(snapshot(WidgetState.Phase.TO_ADHAN), names, "", adhan - 60_000L, time)
        assertEquals(CountdownLine.TITLE_FALLBACK, noFooter.title)

        val noData = CountdownLine.of(null, names, "", adhan, time)
        assertEquals(CountdownNotification.TITLE_NO_DATA, noData.title)
        assertEquals(CountdownNotification.TEXT_NO_DATA, noData.text)
    }
}
