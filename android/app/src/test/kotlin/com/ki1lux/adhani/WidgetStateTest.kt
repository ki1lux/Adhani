package com.ki1lux.adhani

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * The widget's rules: which prayer it shows, whether it counts down to the
 * Adhan or up from it, whose day the strip shows, and when it must redraw.
 * These mirror CountdownTimer.dart and prayer_times_provider.dart, so the
 * widget can't disagree with the app beside it.
 */
class WidgetStateTest {

    private val minute = 60_000L
    private val day = 24 * 60 * minute

    /** Midnight of an arbitrary day; the rules are pure arithmetic on instants. */
    private val midnight = 1_796_083_200_000L

    private fun at(hour: Int, min: Int, dayOffset: Int = 0): Long =
        midnight + dayOffset * day + (hour * 60 + min) * minute

    /** Algiers, 1 December: 06:11, 12:38, 15:15, 17:36, 19:01. */
    private fun dayOf(offset: Int, isha: Pair<Int, Int> = 19 to 1) = longArrayOf(
        0L,
        at(6, 11, offset), at(12, 38, offset), at(15, 15, offset), at(17, 36, offset),
        at(isha.first, isha.second, offset),
    )

    private val yesterday = dayOf(-1)
    private val today = dayOf(0)
    private val tomorrow = dayOf(1)

    private fun snapshot(now: Long) = WidgetState.at(now, yesterday, today, tomorrow)

    private fun passedIds(s: WidgetState.Snapshot) = (1..5).filter { s.passed[it] }.toIntArray()

    @Test
    fun `before Fajr it counts down to today's Fajr`() {
        val s = snapshot(at(4, 0))
        assertEquals(1, s.prayerId)
        assertEquals(WidgetState.Phase.TO_ADHAN, s.phase)
        assertEquals(today[1], s.adhanMillis)
        assertEquals(0, s.dayOffset)
        assertArrayEquals(intArrayOf(), passedIds(s))
        assertEquals(today[1], s.nextChangeMillis)
    }

    @Test
    fun `between prayers it counts down to the next and dims the ones past`() {
        val s = snapshot(at(14, 0))
        assertEquals(3, s.prayerId)
        assertEquals(WidgetState.Phase.TO_ADHAN, s.phase)
        assertEquals(today[3], s.adhanMillis)
        assertArrayEquals(intArrayOf(1, 2), passedIds(s))
        assertEquals(today[3], s.nextChangeMillis)
    }

    @Test
    fun `for 30 minutes after an Adhan it counts up from it`() {
        val s = snapshot(today[2] + 10 * minute)
        assertEquals(2, s.prayerId)
        assertEquals(WidgetState.Phase.SINCE_ADHAN, s.phase)
        assertEquals(today[2], s.adhanMillis)
        assertEquals(today[2] + 30 * minute, s.nextChangeMillis)
    }

    @Test
    fun `the Adhan instant itself opens the window`() {
        val s = snapshot(today[3])
        assertEquals(3, s.prayerId)
        assertEquals(WidgetState.Phase.SINCE_ADHAN, s.phase)
    }

    @Test
    fun `Maghrib's window is 15 minutes, not 30`() {
        assertEquals(WidgetState.Phase.SINCE_ADHAN, snapshot(today[4] + 14 * minute).phase)
        val after = snapshot(today[4] + 20 * minute)
        assertEquals(WidgetState.Phase.TO_ADHAN, after.phase)
        assertEquals(5, after.prayerId)
    }

    @Test
    fun `after Isha's window it counts to tomorrow's Fajr and wakes at the rollover`() {
        val s = snapshot(today[5] + 32 * minute)
        assertEquals(1, s.prayerId)
        assertEquals(WidgetState.Phase.TO_ADHAN, s.phase)
        assertEquals(tomorrow[1], s.adhanMillis)
        // Still today's strip, all of it past, until Isha + 35.
        assertEquals(0, s.dayOffset)
        assertArrayEquals(intArrayOf(1, 2, 3, 4, 5), passedIds(s))
        assertEquals(today[5] + 35 * minute, s.nextChangeMillis)
    }

    @Test
    fun `from Isha plus 35 minutes the strip shows tomorrow, all of it ahead`() {
        val s = snapshot(today[5] + 40 * minute)
        assertEquals(1, s.dayOffset)
        assertArrayEquals(intArrayOf(), passedIds(s))
        assertEquals(1, s.prayerId)
        assertEquals(tomorrow[1], s.nextChangeMillis)
    }

    @Test
    fun `a late Isha's window carries past midnight`() {
        // High-latitude summer: Isha at 23:50, so its window runs to 00:20.
        val late = longArrayOf(0L, at(3, 0, -1), at(13, 30, -1), at(17, 40, -1), at(22, 15, -1), at(23, 50, -1))
        val s = WidgetState.at(at(0, 10), late, today, tomorrow)
        assertEquals(5, s.prayerId)
        assertEquals(WidgetState.Phase.SINCE_ADHAN, s.phase)
        assertEquals(late[5], s.adhanMillis)
        assertEquals(late[5] + 30 * minute, s.nextChangeMillis)
    }

    @Test
    fun `the next change is always in the future`() {
        var now = at(0, 0)
        while (now < at(23, 59)) {
            val s = snapshot(now)
            assert(s.nextChangeMillis > now) { "next change ${s.nextChangeMillis} not after $now" }
            now += 7 * minute
        }
    }
}
