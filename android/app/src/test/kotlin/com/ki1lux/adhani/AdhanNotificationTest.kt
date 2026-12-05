package com.ki1lux.adhani

import org.junit.Assert.assertEquals
import org.junit.Test
import java.util.Calendar
import java.util.TimeZone

/**
 * What the Adhan notification says, and where its count-up starts from.
 */
class AdhanNotificationTest {

    private val algiers = TimeZone.getTimeZone("Africa/Algiers")

    private fun at(day: Int, hour: Int, minute: Int, second: Int = 0): Long =
        Calendar.getInstance(algiers).apply {
            clear()
            set(2026, Calendar.DECEMBER, day, hour, minute, second)
        }.timeInMillis

    @Test
    fun `the title names the prayer`() {
        assertEquals("حان وقت صلاة الفجر", AdhanNotification.title("الفجر"))
    }

    @Test
    fun `only an HH-mm time is shown as one`() {
        assertEquals("06:12", AdhanNotification.displayTime("06:12"))
        assertEquals("06:12", AdhanNotification.displayTime(" 06:12 "))
        // MainActivity and the service pass this sentence when they have no time.
        assertEquals("", AdhanNotification.displayTime("حان وقت الصلاة"))
        assertEquals("", AdhanNotification.displayTime(""))
    }

    @Test
    fun `parts are joined with a dot and blanks are dropped`() {
        assertEquals("06:12 • الجزائر", AdhanNotification.join("06:12", "الجزائر"))
        assertEquals("الجزائر", AdhanNotification.join("", "الجزائر"))
        assertEquals("06:12", AdhanNotification.join("06:12", "  "))
        assertEquals("", AdhanNotification.join("", ""))
    }

    @Test
    fun `the count-up starts at the Adhan's time, not when the alarm ran`() {
        val now = at(2, 6, 12, 5)
        assertEquals(at(2, 6, 12), AdhanNotification.adhanInstant("06:12", now, algiers))
    }

    @Test
    fun `a late alarm still counts from the Adhan`() {
        // The inexact fallback alarm can be held back by Doze.
        val now = at(2, 12, 51)
        assertEquals(at(2, 12, 38), AdhanNotification.adhanInstant("12:38", now, algiers))
    }

    @Test
    fun `an Isha just before midnight belongs to the day before`() {
        val now = at(3, 0, 0, 5)
        assertEquals(at(2, 23, 58), AdhanNotification.adhanInstant("23:58", now, algiers))
    }

    @Test
    fun `without a usable time it counts from now`() {
        val now = at(2, 6, 12, 5)
        assertEquals(now, AdhanNotification.adhanInstant("حان وقت الصلاة", now, algiers))
        assertEquals(now, AdhanNotification.adhanInstant("25:00", now, algiers))
        assertEquals(now, AdhanNotification.adhanInstant("06:75", now, algiers))
        // Over an hour back: not this Adhan's time, whatever it is.
        assertEquals(now, AdhanNotification.adhanInstant("04:00", now, algiers))
    }
}
