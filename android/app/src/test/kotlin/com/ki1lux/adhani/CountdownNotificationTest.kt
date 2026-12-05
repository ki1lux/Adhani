package com.ki1lux.adhani

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * What the countdown notification says in each state, and when it re-posts.
 * The state itself is WidgetState's (tested in WidgetStateTest); this checks
 * that the notification turns it into the right timer and wording — the job
 * the per-second foreground service used to do by hand.
 */
class CountdownNotificationTest {

    private val minute = 60_000L
    private val day = 24 * 60 * minute
    private val midnight = 1_796_083_200_000L

    private fun at(hour: Int, min: Int, dayOffset: Int = 0): Long =
        midnight + dayOffset * day + (hour * 60 + min) * minute

    /** Algiers, 1 December: 06:11, 12:38, 15:15, 17:36, 19:01. */
    private fun dayOf(offset: Int) = longArrayOf(
        0L, at(6, 11, offset), at(12, 38, offset), at(15, 15, offset), at(17, 36, offset), at(19, 1, offset),
    )

    private val names = arrayOf("", "الفجر", "الظهر", "العصر", "المغرب", "العشاء")
    private val footer = "الجزائر • 10 جمادى الآخرة 1448"

    /** A fake HH:mm so the test doesn't depend on the JVM's timezone. */
    private fun hhmm(millis: Long): String {
        val mins = ((millis - midnight) % day) / minute
        return "%02d:%02d".format(mins / 60, mins % 60)
    }

    private fun contentAt(now: Long): CountdownNotification.Content =
        CountdownNotification.content(
            WidgetState.at(now, dayOf(-1), dayOf(0), dayOf(1)), names, footer, ::hhmm
        )

    @Test
    fun `before an Adhan the header timer counts down to it`() {
        val c = contentAt(at(11, 0))
        assertEquals("الظهر 12:38", c.title)
        assertEquals(CountdownNotification.CAPTION_TO_ADHAN, c.text)
        assertEquals(at(12, 38), c.chronometerBase)
        assertTrue(c.countDown)
        assertFalse(c.urgent)
        assertEquals(footer, c.subText)
        // Re-posts when the Adhan arrives, not before.
        assertEquals(at(12, 38), c.nextChangeMillis)
    }

    @Test
    fun `inside the Iqamah window it counts up from the Adhan, in red`() {
        val c = contentAt(at(12, 50))
        assertEquals("حان وقت صلاة الظهر 12:38", c.title)
        assertEquals(CountdownNotification.CAPTION_SINCE_ADHAN, c.text)
        assertEquals(at(12, 38), c.chronometerBase)
        assertFalse(c.countDown)
        assertTrue(c.urgent)
        // 30 minutes after the Adhan it goes back to counting down.
        assertEquals(at(13, 8), c.nextChangeMillis)
    }

    @Test
    fun `Maghrib's Iqamah window is 15 minutes`() {
        val c = contentAt(at(17, 40))
        assertTrue(c.urgent)
        assertEquals(at(17, 51), c.nextChangeMillis)
    }

    @Test
    fun `after Isha's window it re-posts at the switch to tomorrow`() {
        // 19:01 + 30 = 19:31 ends the window; the rollover is 19:01 + 35.
        val c = contentAt(at(19, 32))
        assertEquals("الفجر 06:11", c.title)
        assertEquals(at(6, 11, 1), c.chronometerBase)
        assertEquals(at(19, 36), c.nextChangeMillis)
    }

    @Test
    fun `after the rollover it counts down to tomorrow's Fajr`() {
        val c = contentAt(at(21, 0))
        assertEquals(at(6, 11, 1), c.chronometerBase)
        assertTrue(c.countDown)
        assertEquals(at(6, 11, 1), c.nextChangeMillis)
    }

    @Test
    fun `without times it asks the user to open the app and schedules nothing`() {
        val c = CountdownNotification.content(null, names, "", ::hhmm)
        assertEquals(CountdownNotification.TITLE_NO_DATA, c.title)
        assertEquals(CountdownNotification.TEXT_NO_DATA, c.text)
        assertNull(c.chronometerBase)
        assertNull(c.nextChangeMillis)
    }
}
