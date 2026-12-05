package com.ki1lux.adhani

import android.content.Context
import android.content.SharedPreferences
import android.util.Log
import java.util.Calendar

/**
 * The single place the native side turns "where and when" into the
 * `flutter.prayer_{id}_*` preferences.
 *
 * Those keys used to be a *cache* — the only copy of data fetched over the
 * network, which is why a stale one meant silent adhan and a frozen widget.
 * They are now a **derived scratchpad**: AlarmManager needs concrete epoch
 * instants to arm against, and RemoteViews needs strings to draw, but both are
 * recomputed from [PrayerCalculator] on demand. Nothing is authoritative any
 * more, so nothing can go stale in a way that matters.
 *
 * Every writer goes through [write] so the five prayers, the Hijri date and
 * the update timestamp can never be written half-updated or in different
 * shapes by different callers.
 */
object PrayerSchedule {

    private const val TAG = "PrayerSchedule"
    private const val PREFS_NAME = "FlutterSharedPreferences"

    /** Arabic names, indexed by the app's 1..5 prayer ids. */
    val PRAYER_NAMES = mapOf(
        1 to "الفجر",
        2 to "الظهر",
        3 to "العصر",
        4 to "المغرب",
        5 to "العشاء"
    )

    fun prefs(context: Context): SharedPreferences =
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    data class Coordinates(val latitude: Double, val longitude: Double)

    /** The last position Dart stored, or null if the app has never located. */
    fun coordinates(prefs: SharedPreferences): Coordinates? {
        val lat = getDouble(prefs, "flutter.last_latitude") ?: return null
        val lng = getDouble(prefs, "flutter.last_longitude") ?: return null
        return Coordinates(lat, lng)
    }

    fun method(prefs: SharedPreferences): Int =
        getInt(prefs, "flutter.calculation_method") ?: PrayerCalculator.DEFAULT_METHOD

    /**
     * The user's own correction to each prayer, in minutes, indexed by prayer
     * id 1..5 (index 0 unused) — set in Settings → "تعديل المواقيت" to match
     * their mosque. Written by `PrayerOffsets` on the Dart side as
     * `prayer_offset_{id}`. Clamped, so a corrupt value can't move a prayer
     * by hours.
     */
    fun userOffsets(prefs: SharedPreferences): IntArray {
        val all = prefs.all // one copy, not five: the countdown asks every second
        return IntArray(6) { id ->
            if (id == 0) 0
            else (asInt(all["flutter.prayer_offset_$id"]) ?: 0)
                .coerceIn(-PrayerCalculator.MAX_USER_OFFSET, PrayerCalculator.MAX_USER_OFFSET)
        }
    }

    /**
     * An int the Dart side stored with `setInt`.
     *
     * The plugin writes those with `putLong`, so `prefs.getInt` on them throws
     * ClassCastException — which is what `method()` used to do the moment a
     * user picked a calculation method in Settings, taking down every native
     * reader of it (the countdown service, the widget, the daily worker).
     */
    fun getInt(prefs: SharedPreferences, key: String): Int? = asInt(prefs.all[key])

    private fun asInt(value: Any?): Int? = when (value) {
        is Long -> value.toInt()
        is Int -> value
        is String -> value.toIntOrNull()
        else -> null
    }

    /**
     * Computes [targetDay]'s times and writes them to the derived keys.
     *
     * Trigger instants are rolled forward until they are in the future: an
     * alarm in the past is silently dropped by AlarmManager, so a device that
     * has been asleep for days must not arm one.
     *
     * @return true if the schedule was written.
     */
    fun write(
        context: Context,
        targetDay: Calendar = Calendar.getInstance()
    ): Boolean {
        val prefs = prefs(context)
        val coordinates = coordinates(prefs)
        if (coordinates == null) {
            Log.w(TAG, "No stored location — cannot compute a schedule yet")
            return false
        }

        val method = method(prefs)
        val times = PrayerCalculator.compute(
            coordinates.latitude, coordinates.longitude, targetDay, method, userOffsets(prefs)
        )
        if (times == null) {
            // Polar day/night. adhan2 has no PolarCircleResolution, so there
            // is genuinely nothing to write; leaving the previous values in
            // place beats overwriting them with nonsense.
            Log.w(TAG, "Prayer times are undefined at this latitude and date")
            return false
        }

        val now = System.currentTimeMillis()
        val editor = prefs.edit()

        for (id in 1..5) {
            val instant = times.millisForId(id)

            // Roll forward a whole day at a time until the trigger is in the
            // future. A `while`, not an `if`: on a device several days stale a
            // single +24h can still land in the past.
            val calendar = Calendar.getInstance().apply { timeInMillis = instant }
            while (calendar.timeInMillis <= now) {
                calendar.add(Calendar.DAY_OF_YEAR, 1)
            }

            editor.putString("flutter.prayer_${id}_name", PRAYER_NAMES[id])
            // The displayed time is the *computed* one, not the rolled-forward
            // one — they differ by a day, never by a wall-clock minute.
            editor.putString("flutter.prayer_${id}_time", PrayerCalculator.formatLocal(instant))
            editor.putLong("flutter.prayer_${id}_trigger_millis", calendar.timeInMillis)
        }

        editor.putString(
            "flutter.cached_hijri_date",
            PrayerCalculator.hijriNow(coordinates.latitude, coordinates.longitude, method)
        )
        editor.putString(
            "flutter.last_prayer_update",
            java.text.SimpleDateFormat(
                "yyyy-MM-dd'T'HH:mm:ss.SSS", java.util.Locale.US
            ).format(java.util.Date())
        )

        editor.apply()
        return true
    }

    /**
     * The day whose schedule should be shown: today, or tomorrow once Isha and
     * its 35-minute window have passed, because from then on the next prayer
     * is tomorrow's Fajr.
     *
     * Computed rather than read from `prayer_5_time`, which used to be both
     * the input to this decision and the output of it.
     */
    fun reportingDay(prefs: SharedPreferences): Calendar {
        val now = Calendar.getInstance()
        val coordinates = coordinates(prefs) ?: return now

        val times = PrayerCalculator.compute(
            coordinates.latitude, coordinates.longitude, now, method(prefs), userOffsets(prefs)
        ) ?: return now

        if (now.timeInMillis > times.isha + 35 * 60 * 1000L) {
            now.add(Calendar.DAY_OF_YEAR, 1)
        }
        return now
    }

    /**
     * Flutter's SharedPreferences stores doubles as Strings with a specific
     * prefix in newer versions (2.4.15+), or as raw long bits in older ones.
     *
     * Previously duplicated verbatim in PrayerUpdateWorker and
     * the old countdown service.
     */
    fun getDouble(prefs: SharedPreferences, key: String): Double? {
        if (!prefs.contains(key)) return null

        try {
            val strVal = prefs.getString(key, null)
            if (strVal != null &&
                strVal.startsWith("VGhpcyBpcyB0aGUgcHJlZml4IGZvciBEb3VibGUu")
            ) {
                return strVal
                    .removePrefix("VGhpcyBpcyB0aGUgcHJlZml4IGZvciBEb3VibGUu")
                    .toDoubleOrNull()
            }
        } catch (e: ClassCastException) {
            // Not a String — fall through to the old Long format.
        }

        return try {
            val raw = prefs.getLong(key, 0L)
            if (raw == 0L) null else java.lang.Double.longBitsToDouble(raw)
        } catch (e: Exception) {
            try {
                prefs.getFloat(key, Float.MIN_VALUE).toDouble()
                    .takeIf { it != Float.MIN_VALUE.toDouble() }
            } catch (e2: Exception) {
                null
            }
        }
    }
}
