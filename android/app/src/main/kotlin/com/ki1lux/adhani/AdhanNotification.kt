package com.ki1lux.adhani

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Build
import android.os.SystemClock
import android.text.SpannableString
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import android.util.Log
import android.view.View
import android.widget.RemoteViews
import androidx.core.app.NotificationCompat
import java.util.Calendar
import java.util.TimeZone

/**
 * The notification [AdhanAlarmService] runs in the foreground with while the
 * Adhan plays.
 *
 * It is the home-screen widget's sibling, drawn in the app's colours rather
 * than the phone's: the brand navy (the notification is colorized, which
 * Android allows for a foreground service's notification), the prayer in the
 * accent, the time since the Adhan counting up in the red the app uses for
 * the Iqamah window, and a Stop button styled as the app's primary button.
 *
 * Every way of stopping the Adhan is on it, or named on it:
 *  - the Stop button, in the collapsed view as well as the expanded one, so
 *    it is in reach from a heads-up or the lock screen without expanding
 *    anything;
 *  - swiping the notification away. Android 14+ lets the user dismiss even
 *    an ongoing notification, and before this that took the Stop button away
 *    while the Adhan played on;
 *  - the volume and power buttons ([AdhanAlarmService]), which the expanded
 *    view mentions, as few people would guess them.
 */
object AdhanNotification {

    private const val TAG = "AdhanNotification"

    /** Unchanged from the previous design, so a user's settings for it carry over. */
    const val CHANNEL_ID = "adhan_playback_channel_v2"

    private const val CAPTION = "حان وقت الصلاة"
    private const val SEPARATOR = " • "

    /**
     * Past this, the alarm was so late that counting from the Adhan's time
     * would mislead; the count starts from when it actually sounded instead.
     */
    private const val MAX_ELAPSED_MS = 60 * 60 * 1000L

    private val TIME_PATTERN = Regex("""(\d{1,2}):(\d{2})""")

    fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            "الأذان",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "يظهر أثناء رفع الأذان، مع زر لإيقافه"
            // Silent: the Adhan itself plays through AdhanPlayer, on the
            // alarm stream.
            setSound(null, null)
            enableVibration(true)
            enableLights(true)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }
        // Re-creating an existing channel only updates its name and
        // description, which is how installs that had the old English
        // "Adhan Playback" pick up the Arabic one.
        context.getSystemService(NotificationManager::class.java)
            ?.createNotificationChannel(channel)
    }

    fun build(
        context: Context,
        prayerName: String,
        prayerTime: String,
        now: Long = System.currentTimeMillis(),
    ): Notification {
        val (city, hijri) = place(PrayerSchedule.prefs(context))
        val time = displayTime(prayerTime)
        val title = title(prayerName)
        val subtitle = join(time, city)
        val footer = join(city, hijri)
        val stop = stopIntent(context)

        val collapsed = RemoteViews(context.packageName, R.layout.adhan_notification_compact).apply {
            setTextViewText(R.id.adhan_title, withAccentName(context, title, prayerName))
            setOnClickPendingIntent(R.id.adhan_stop, stop)
        }

        // A Chronometer counts up from an elapsedRealtime() base, so shift
        // the base back by however long ago the Adhan was due.
        val sinceAdhan = now - adhanInstant(prayerTime, now)
        val expanded = RemoteViews(context.packageName, R.layout.adhan_notification_big).apply {
            setTextViewText(R.id.adhan_name, prayerName)
            setTextViewText(R.id.adhan_caption, join(CAPTION, time))
            setChronometer(R.id.adhan_elapsed, SystemClock.elapsedRealtime() - sinceAdhan, null, true)
            setTextViewText(R.id.adhan_footer, footer)
            setViewVisibility(R.id.adhan_footer, visibleIf(footer.isNotEmpty()))
            setOnClickPendingIntent(R.id.adhan_stop, stop)
        }

        return NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_adhan)
            // The plain-text version, for wherever the custom views aren't
            // drawn: screen readers, notification history, watches.
            .setContentTitle(title)
            .setContentText(subtitle)
            .setStyle(NotificationCompat.DecoratedCustomViewStyle())
            .setCustomContentView(collapsed)
            .setCustomBigContentView(expanded)
            // The brand navy for the whole notification, not just the cards
            // in the layouts. Android honours this only for a foreground
            // service's notification — which this is.
            .setColor(context.getColor(R.color.brand_surface))
            .setColorized(true)
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setOngoing(true)
            // The count-up says when; a "now" in the header would only repeat it.
            .setShowWhen(false)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .setContentIntent(openAppIntent(context))
            .setDeleteIntent(stop)
            .setSound(null)
            .build()
    }

    /** "حان وقت صلاة الفجر". */
    fun title(prayerName: String): String = "حان وقت صلاة $prayerName"

    /**
     * [prayerTime] if it is an "HH:mm" time, else "". Callers without a
     * time pass a placeholder sentence instead.
     */
    fun displayTime(prayerTime: String): String {
        val trimmed = prayerTime.trim()
        return if (TIME_PATTERN.matches(trimmed)) trimmed else ""
    }

    /** The non-blank [parts], joined by " • ". */
    fun join(vararg parts: String): String =
        parts.map { it.trim() }.filter { it.isNotEmpty() }.joinToString(SEPARATOR)

    /**
     * When the Adhan now playing was due — [prayerTime] ("HH:mm") on the day
     * that puts it at or before [now] — for the count-up. An alarm fires at
     * its time or a little after, never before, so a time still ahead today
     * belongs to yesterday: an Isha at 23:58 whose alarm fired at 00:00:05.
     *
     * Falls back to [now] — counting from when it actually sounded — if
     * [prayerTime] isn't a time, or is more than [MAX_ELAPSED_MS] back.
     */
    fun adhanInstant(
        prayerTime: String,
        now: Long,
        zone: TimeZone = TimeZone.getDefault(),
    ): Long {
        val match = TIME_PATTERN.matchEntire(prayerTime.trim()) ?: return now
        val hour = match.groupValues[1].toInt()
        val minute = match.groupValues[2].toInt()
        if (hour > 23 || minute > 59) return now

        val due = Calendar.getInstance(zone).apply {
            timeInMillis = now
            set(Calendar.HOUR_OF_DAY, hour)
            set(Calendar.MINUTE, minute)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        if (due.timeInMillis > now) due.add(Calendar.DAY_OF_YEAR, -1)
        return if (now - due.timeInMillis <= MAX_ELAPSED_MS) due.timeInMillis else now
    }

    /**
     * The city and the Hijri date, as the widget's footer and the countdown
     * notification show them. Either may be blank. Never throws: building
     * this notification is what the Adhan waits on, and a bad preference
     * must cost the footer, not the Adhan.
     */
    private fun place(prefs: SharedPreferences): Pair<String, String> = try {
        val city = prefs.getString("flutter.city_name", null).orEmpty()
        val coordinates = PrayerSchedule.coordinates(prefs)
        val hijri = if (coordinates != null) {
            PrayerCalculator.hijriNow(
                coordinates.latitude, coordinates.longitude, PrayerSchedule.method(prefs)
            )
        } else {
            prefs.getString("flutter.cached_hijri_date", null).orEmpty()
        }
        city to hijri
    } catch (e: Exception) {
        Log.w(TAG, "No city or date for the notification: ${e.message}")
        "" to ""
    }

    /** [title] with the prayer's name in the accent, as the app shows the next prayer. */
    private fun withAccentName(context: Context, title: String, prayerName: String): CharSequence {
        val start = title.lastIndexOf(prayerName)
        if (prayerName.isEmpty() || start < 0) return title
        return SpannableString(title).apply {
            setSpan(
                ForegroundColorSpan(context.getColor(R.color.brand_accent)),
                start,
                start + prayerName.length,
                Spanned.SPAN_EXCLUSIVE_EXCLUSIVE,
            )
        }
    }

    private fun visibleIf(condition: Boolean) = if (condition) View.VISIBLE else View.GONE

    private fun stopIntent(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context,
        0,
        Intent(AdhanAlarmService.ACTION_STOP_ADHAN).setPackage(context.packageName),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    private fun openAppIntent(context: Context): PendingIntent = PendingIntent.getActivity(
        context,
        0,
        Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )
}
