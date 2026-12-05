package com.ki1lux.adhani

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** When the morning/evening adhkar reminder fires next (`AdhkarReminder`). */
class AdhkarReminderTest {

    private val minute = 60_000L
    private val day = 24 * 60 * minute

    /** A prayer at 05:58 every day, counted from an arbitrary midnight. */
    private val fajr = 5 * 60 * minute + 58 * minute
    private fun daily(offset: Int): Long = offset * day + fajr

    @Test
    fun `fires twenty minutes after today's prayer when that is still ahead`() {
        assertEquals(fajr + 20 * minute, AdhkarReminder.nextTrigger(fajr - 1, ::daily))
    }

    @Test
    fun `still fires today when switched on between the prayer and the reminder`() {
        assertEquals(fajr + 20 * minute, AdhkarReminder.nextTrigger(fajr + 5 * minute, ::daily))
    }

    @Test
    fun `moves to tomorrow once today's reminder time has passed`() {
        assertEquals(day + fajr + 20 * minute, AdhkarReminder.nextTrigger(fajr + 20 * minute, ::daily))
    }

    @Test
    fun `skips a day the prayer is undefined, and gives up after a few`() {
        assertEquals(
            2 * day + fajr + 20 * minute,
            AdhkarReminder.nextTrigger(fajr + 30 * minute) { if (it == 1) null else daily(it) }
        )
        assertNull(AdhkarReminder.nextTrigger(0) { null })
    }
}
