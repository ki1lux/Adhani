package com.ki1lux.adhani

import org.junit.Assert.assertEquals
import org.junit.Test
import java.util.Calendar
import java.util.TimeZone

/**
 * The user's per-prayer corrections, applied by the native calculator exactly
 * as `PrayerCalculator.compute` does on the Dart side
 * (test/prayer_offsets_test.dart) — every native writer, the alarms and the
 * widget go through here.
 */
class PrayerUserOffsetsTest {

    private val minute = 60_000L

    /** Batna, 2 December 2026. */
    private fun compute(offsets: IntArray?) = PrayerCalculator.compute(
        35.5559,
        6.1741,
        Calendar.getInstance(TimeZone.getTimeZone("Africa/Algiers")).apply {
            clear()
            set(2026, Calendar.DECEMBER, 2, 12, 0)
        },
        PrayerCalculator.DEFAULT_METHOD,
        offsets,
    )!!

    @Test
    fun `each prayer moves by exactly its own correction, sunrise never`() {
        val base = compute(null)
        val moved = compute(intArrayOf(0, 2, 0, 1, -3, -1))
        assertEquals(2 * minute, moved.fajr - base.fajr)
        assertEquals(0L, moved.dhuhr - base.dhuhr)
        assertEquals(1 * minute, moved.asr - base.asr)
        assertEquals(-3 * minute, moved.maghrib - base.maghrib)
        assertEquals(-1 * minute, moved.isha - base.isha)
        assertEquals(base.sunrise, moved.sunrise)
    }

    @Test
    fun `a correction is capped at 30 minutes either way`() {
        val base = compute(null)
        val moved = compute(intArrayOf(0, 500, 0, 0, 0, -500))
        assertEquals(30 * minute, moved.fajr - base.fajr)
        assertEquals(-30 * minute, moved.isha - base.isha)
    }
}
