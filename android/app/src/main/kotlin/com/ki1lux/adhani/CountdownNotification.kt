package com.ki1lux.adhani

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.text.SpannableString
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import android.util.Log
import androidx.core.app.NotificationCompat

/**
 * The ongoing "time to the next prayer" notification — without a service.
 *
 * PERSONAL BUILD (main only): [refresh] hands the drawing to
 * [PrayerCountdownService], the old per-second foreground service, and only
 * posts the chronometer version below when Android won't start it. The
 * release branch reverts that and keeps this file's service-free behaviour.
 *
 * It used to be `PrayerCountdownService`, a `specialUse` foreground service
 * that rebuilt the notification once a second. Android can tick a countdown
 * itself: a notification with [NotificationCompat.Builder.setUsesChronometer]
 * and [NotificationCompat.Builder.setChronometerCountDown] (API 24, = minSdk)
 * shows a live timer to [NotificationCompat.Builder.setWhen] that SystemUI
 * advances on its own. So the app only has to re-post at the moments the
 * *content* changes — an Adhan, the end of an Iqamah window, the switch to
 * tomorrow — and one alarm per change does that, exactly as
 * [PrayerWidgetProvider] already does for the widget. No foreground service,
 * no Play declaration, no per-second work.
 *
 * What it shows comes from [PrayerWidgetProvider.compute] / [WidgetState], so
 * the notification, the widget and the app all follow the same rules: count
 * down to the next Adhan; count *up* from it during the Iqamah window (30 min,
 * 15 after Maghrib), with the caption in red; tomorrow's day from Isha + 35 min.
 *
 * What changed for the user:
 *  - The ticking timer is drawn by Android in the notification's header row,
 *    in the system's digits, instead of in the text line.
 *  - On Android 14+ a non-service ongoing notification can be swiped away on
 *    an unlocked phone. It comes back at the next change (the next Adhan);
 *    the switch in Settings is how to turn it off for good.
 *  - If the change alarm is late (no exact-alarm permission), the header timer
 *    runs past zero until the re-post lands.
 *
 * The day rollover — writer #3 of the prayer schedule in CLAUDE.md, which the
 * service used to perform on its tick — happens in [onBoundary]: the change
 * alarm at Isha + 35 min recomputes the new day and re-arms everything.
 */
object CountdownNotification {

    private const val TAG = "CountdownNotification"
    private const val PREFS_NAME = "FlutterSharedPreferences"

    /** Kept from the service, so an existing channel and its user settings carry over. */
    const val CHANNEL_ID = "prayer_countdown_channel"
    const val NOTIFICATION_ID = 2001

    /** Written by the Dart settings screen. Absent = on. */
    private const val KEY_ENABLED = "flutter.countdown_notification_enabled"

    const val ACTION_BOUNDARY = "com.ki1lux.adhani.ACTION_COUNTDOWN_BOUNDARY"

    /**
     * PERSONAL BUILD: the user swiped the notification away. It is posted
     * straight back, so it behaves as pinned — as the old per-second service
     * did on Android 14+, where even an ongoing notification can be swiped.
     * The Settings switch is still how to turn it off.
     */
    const val ACTION_DISMISSED = "com.ki1lux.adhani.ACTION_COUNTDOWN_DISMISSED"
    private const val DISMISSED_REQUEST_CODE = 7401

    /** Clear of AlarmSchedulerHelper (1..5, 101..105), AdhkarReminder (201, 202) and the widget (7300). */
    private const val BOUNDARY_REQUEST_CODE = 7400

    const val CAPTION_TO_ADHAN = "المتبقي على الأذان"
    const val CAPTION_SINCE_ADHAN = "مضى على الأذان"
    const val TITLE_NO_DATA = "أذاني"
    const val TEXT_NO_DATA = "افتح التطبيق لحساب المواقيت"

    /** What one post of the notification says. Plain data, so it is unit-testable. */
    data class Content(
        val title: String,
        val text: String,
        /** City and Hijri date, or "" for none. */
        val subText: String,
        /** Epoch millis the header timer counts to (or up from); null for no timer. */
        val chronometerBase: Long?,
        val countDown: Boolean,
        /** Inside an Iqamah window: the caption is drawn in the danger red. */
        val urgent: Boolean,
        /** When to re-post; null when nothing is scheduled to change. */
        val nextChangeMillis: Long?,
    )

    /**
     * The notification for [snapshot], or the "open the app" placeholder when
     * there are no times yet. [timeText] formats an epoch instant as HH:mm.
     */
    fun content(
        snapshot: WidgetState.Snapshot?,
        names: Array<String>,
        footer: String,
        timeText: (Long) -> String,
    ): Content {
        if (snapshot == null) {
            return Content(TITLE_NO_DATA, TEXT_NO_DATA, footer, null, false, false, null)
        }
        val name = names[snapshot.prayerId]
        val time = timeText(snapshot.adhanMillis)
        return when (snapshot.phase) {
            WidgetState.Phase.TO_ADHAN -> Content(
                title = "$name $time",
                text = CAPTION_TO_ADHAN,
                subText = footer,
                chronometerBase = snapshot.adhanMillis,
                countDown = true,
                urgent = false,
                nextChangeMillis = snapshot.nextChangeMillis,
            )
            WidgetState.Phase.SINCE_ADHAN -> Content(
                title = "حان وقت صلاة $name $time",
                text = CAPTION_SINCE_ADHAN,
                subText = footer,
                chronometerBase = snapshot.adhanMillis,
                countDown = false,
                urgent = true,
                nextChangeMillis = snapshot.nextChangeMillis,
            )
        }
    }

    fun isEnabled(context: Context): Boolean =
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE).getBoolean(KEY_ENABLED, true)

    /**
     * Posts the notification for now and arms the next change — or, if the
     * user has switched it off, removes both. Safe to call from anywhere and
     * as often as wanted: it is a calculation and one `notify`.
     */
    fun refresh(context: Context) {
        if (!isEnabled(context)) {
            hide(context)
            return
        }
        try {
            val day = PrayerWidgetProvider.compute(context)
            val content = content(day.snapshot, day.names, day.footer, PrayerCalculator::formatLocal)
            // PERSONAL BUILD: the service draws it; this is the fallback.
            if (!PrayerCountdownService.start(context)) post(context, content)
            // Still armed with the service running: it is the day rollover
            // (onBoundary) and it restarts a service the system has killed.
            content.nextChangeMillis?.let { armBoundary(context, it) }
        } catch (e: Exception) {
            Log.e(TAG, "Could not refresh the countdown notification: ${e.message}")
        }
    }

    /**
     * Posts the chronometer notification without trying the service — for
     * [PrayerCountdownService] when it can't go foreground.
     */
    internal fun postPlain(context: Context) {
        try {
            val day = PrayerWidgetProvider.compute(context)
            post(context, content(day.snapshot, day.names, day.footer, PrayerCalculator::formatLocal))
        } catch (e: Exception) {
            Log.e(TAG, "Could not post the countdown notification: ${e.message}")
        }
    }

    /** Removes the notification and its pending change alarm. */
    fun hide(context: Context) {
        PrayerCountdownService.stop(context)
        context.getSystemService(NotificationManager::class.java)?.cancel(NOTIFICATION_ID)
        context.getSystemService(AlarmManager::class.java)?.cancel(boundaryIntent(context))
    }

    /**
     * The change alarm fired. If it is the switch to tomorrow (Isha + 35 min),
     * recompute the new day's schedule first, as the countdown service used
     * to, so alarms and the stored times don't wait for the 00:05 worker.
     */
    fun onBoundary(context: Context) {
        try {
            val day = PrayerWidgetProvider.compute(context)
            if (day.snapshot?.dayOffset == 1) {
                val prefs = PrayerSchedule.prefs(context)
                if (PrayerSchedule.write(context, PrayerSchedule.reportingDay(prefs))) {
                    AlarmSchedulerHelper.rescheduleAllFromPrefs(context)
                }
            }
        } catch (e: Exception) {
            Log.e(TAG, "Day rollover failed: ${e.message}")
        }
        refresh(context)
    }

    private fun post(context: Context, content: Content) {
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        ensureChannel(manager)

        val text: CharSequence = if (content.urgent) {
            SpannableString(content.text).apply {
                setSpan(
                    ForegroundColorSpan(context.getColor(R.color.brand_danger)),
                    0, length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE
                )
            }
        } else {
            content.text
        }

        val builder = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_adhan)
            .setContentTitle(content.title)
            .setContentText(text)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setCategory(NotificationCompat.CATEGORY_STATUS)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setContentIntent(openAppIntent(context))
            .setDeleteIntent(dismissedIntent(context))
        if (content.subText.isNotEmpty()) builder.setSubText(content.subText)

        val base = content.chronometerBase
        if (base != null) {
            builder.setWhen(base)
                .setShowWhen(true)
                .setUsesChronometer(true)
                .setChronometerCountDown(content.countDown)
        } else {
            builder.setShowWhen(false)
        }

        try {
            manager.notify(NOTIFICATION_ID, builder.build())
        } catch (e: SecurityException) {
            // POST_NOTIFICATIONS denied: nothing to show, nothing to do.
            Log.w(TAG, "Notification not posted: ${e.message}")
        }
    }

    internal fun ensureChannel(context: Context) {
        context.getSystemService(NotificationManager::class.java)?.let { ensureChannel(it) }
    }

    private fun ensureChannel(manager: NotificationManager) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            "عداد الصلاة",
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            description = "يعرض الوقت المتبقي للصلاة القادمة"
            setSound(null, null)
            enableVibration(false)
            setShowBadge(false)
            lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
        }
        manager.createNotificationChannel(channel)
    }

    internal fun openAppIntent(context: Context): PendingIntent =
        PendingIntent.getActivity(
            context,
            0,
            Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

    internal fun dismissedIntent(context: Context): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            DISMISSED_REQUEST_CODE,
            Intent(context, CountdownNotificationReceiver::class.java).setAction(ACTION_DISMISSED),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

    private fun boundaryIntent(context: Context): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            BOUNDARY_REQUEST_CODE,
            Intent(context, CountdownNotificationReceiver::class.java).setAction(ACTION_BOUNDARY),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

    /**
     * A second past the change, so the re-post lands on the new state. Exact
     * when the app may; otherwise inexact, and the header timer runs past
     * zero until it arrives.
     */
    private fun armBoundary(context: Context, atMillis: Long) {
        val at = atMillis + 1_000L
        if (at <= System.currentTimeMillis()) return
        val alarmManager = context.getSystemService(AlarmManager::class.java) ?: return
        val intent = boundaryIntent(context)
        try {
            if (AlarmSchedulerHelper.canScheduleExact(context)) {
                alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, intent)
            } else {
                alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, intent)
            }
        } catch (e: Exception) {
            Log.w(TAG, "Could not arm the countdown's next change: ${e.message}")
        }
    }
}

/** Fired by [CountdownNotification]'s change alarm. Only this app sends to it. */
class CountdownNotificationReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            CountdownNotification.ACTION_BOUNDARY -> CountdownNotification.onBoundary(context)
            // Swiped away: put it back (refresh() does nothing if it's switched off).
            CountdownNotification.ACTION_DISMISSED -> CountdownNotification.refresh(context)
        }
    }
}
