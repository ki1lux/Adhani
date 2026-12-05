package com.ki1lux.adhani

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.util.Log
import androidx.core.app.NotificationCompat
import java.util.Calendar

/**
 * The morning and evening adhkar reminders: a quiet notification
 * [DELAY_MINUTES] after Fajr and after Asr, for whichever the user switched
 * on in Settings → الأذكار.
 *
 * Armed from [AlarmSchedulerHelper.rescheduleAllFromPrefs], which every
 * writer of prayer data already ends with — so the reminders follow a change
 * of city, method or the user's own minute offsets, and come back after a
 * reboot, without any path of their own. Each firing arms the next day's.
 *
 * Shared-storage keys (CLAUDE.md): `flutter.adhkar_reminder_morning` /
 * `flutter.adhkar_reminder_evening` (bool, written by `AdhkarSettings` in
 * Dart; absent = off).
 */
object AdhkarReminder {
    private const val TAG = "AdhkarReminder"

    const val CHANNEL_ID = "adhkar_reminders"
    const val EXTRA_KIND = "com.ki1lux.adhani.EXTRA_ADHKAR_REMINDER"

    /** Read by [MainActivity] and handed to Dart (`consumeLaunchAdhkar`). */
    const val EXTRA_OPEN_ADHKAR = "com.ki1lux.adhani.EXTRA_OPEN_ADHKAR"

    /** Long enough after the Adhan for the prayer itself. */
    const val DELAY_MINUTES = 20

    private const val LOOKAHEAD_DAYS = 3

    /**
     * [category] is the id Dart's `AdhkarCategory` uses; [prayerId] the prayer
     * the reminder follows. Request codes 201/202 stay clear of the Adhan
     * alarms (1..5, 999) and the widget refreshes (101..105).
     */
    enum class Kind(
        val category: String,
        val prayerId: Int,
        val prefKey: String,
        val requestCode: Int,
        val title: String,
        val body: String,
    ) {
        MORNING(
            "morning", 1, "flutter.adhkar_reminder_morning", 201,
            "حان وقت أذكار الصباح", "وقتها من الفجر إلى الظهر"
        ),
        EVENING(
            "evening", 3, "flutter.adhkar_reminder_evening", 202,
            "حان وقت أذكار المساء", "وقتها من العصر إلى العشاء"
        ),
    }

    /** Arms each enabled reminder for its next occurrence; cancels the rest. */
    fun schedule(context: Context, prefs: SharedPreferences = PrayerSchedule.prefs(context)) {
        val now = System.currentTimeMillis()
        for (kind in Kind.values()) {
            val pending = alarmIntent(context, kind)
            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            if (!prefs.getBoolean(kind.prefKey, false)) {
                alarmManager.cancel(pending)
                continue
            }
            val trigger = nextTrigger(now) { dayOffset -> prayerOn(prefs, kind.prayerId, dayOffset) }
            if (trigger == null) {
                Log.w(TAG, "No upcoming ${kind.category} reminder could be resolved")
                alarmManager.cancel(pending)
                continue
            }
            try {
                // A reminder a few minutes late is harmless, so this never
                // needs the exact-alarm permission — but uses it when held.
                if (AlarmSchedulerHelper.canScheduleExact(context)) {
                    alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, trigger, pending)
                } else {
                    alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, trigger, pending)
                }
                Log.d(TAG, "${kind.category} reminder armed for $trigger")
            } catch (e: Exception) {
                Log.e(TAG, "Could not arm the ${kind.category} reminder: ${e.message}")
            }
        }
    }

    /**
     * The first `prayer + DELAY_MINUTES` still ahead of [now], looking a few
     * days on (a prayer may be undefined at an extreme latitude). Pure, for
     * `AdhkarReminderTest`.
     */
    fun nextTrigger(now: Long, prayerOn: (dayOffset: Int) -> Long?): Long? {
        for (dayOffset in 0..LOOKAHEAD_DAYS) {
            val prayer = prayerOn(dayOffset) ?: continue
            val trigger = prayer + DELAY_MINUTES * 60_000L
            if (trigger > now) return trigger
        }
        return null
    }

    /**
     * Prayer [prayerId] on today + [dayOffset], computed the way the Adhan
     * alarms are (same method, same user offsets); from the stored `HH:mm`
     * when the app has never had coordinates.
     */
    private fun prayerOn(prefs: SharedPreferences, prayerId: Int, dayOffset: Int): Long? {
        val day = Calendar.getInstance().apply { add(Calendar.DAY_OF_YEAR, dayOffset) }
        val coordinates = PrayerSchedule.coordinates(prefs)
        if (coordinates != null) {
            return PrayerCalculator.compute(
                coordinates.latitude,
                coordinates.longitude,
                day,
                PrayerSchedule.method(prefs),
                PrayerSchedule.userOffsets(prefs)
            )?.millisForId(prayerId)
        }
        val parts = prefs.getString("flutter.prayer_${prayerId}_time", null)
            ?.split(" ")?.firstOrNull()?.split(":") ?: return null
        if (parts.size != 2) return null
        val hour = parts[0].toIntOrNull() ?: return null
        val minute = parts[1].toIntOrNull() ?: return null
        return day.apply {
            set(Calendar.HOUR_OF_DAY, hour)
            set(Calendar.MINUTE, minute)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }.timeInMillis
    }

    private fun alarmIntent(context: Context, kind: Kind): PendingIntent = PendingIntent.getBroadcast(
        context,
        kind.requestCode,
        Intent(context, AdhkarReminderReceiver::class.java).putExtra(EXTRA_KIND, kind.name),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    )

    /**
     * Low importance on purpose: no sound, no pop-over — it sits in the shade
     * and the status bar until it's wanted. The Adhan is the app's one loud
     * moment.
     */
    private fun ensureChannel(context: Context) {
        val channel = NotificationChannel(
            CHANNEL_ID,
            "تذكير الأذكار",
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            description = "تذكير هادئ بأذكار الصباح والمساء، إن فعّلته من الإعدادات"
            setShowBadge(true)
        }
        context.getSystemService(NotificationManager::class.java)
            ?.createNotificationChannel(channel)
    }

    fun show(context: Context, kind: Kind) {
        ensureChannel(context)
        val open = PendingIntent.getActivity(
            context,
            kind.requestCode,
            Intent(context, MainActivity::class.java)
                .putExtra(EXTRA_OPEN_ADHKAR, kind.category)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val notification = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_adhan)
            .setColor(context.getColor(R.color.brand_accent))
            .setContentTitle(kind.title)
            .setContentText(kind.body)
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setContentIntent(open)
            .addAction(0, "ابدأ الآن", open)
            .setAutoCancel(true)
            // Gone by the time the window closes; a reminder for a window
            // that has passed is noise.
            .setTimeoutAfter(4 * 60 * 60_000L)
            .build()
        try {
            context.getSystemService(NotificationManager::class.java)
                ?.notify(kind.requestCode, notification)
        } catch (e: SecurityException) {
            // POST_NOTIFICATIONS denied: nothing to show, nothing to do.
            Log.w(TAG, "Notifications not permitted: ${e.message}")
        }
    }
}

/** Fired by the reminder alarm; shows it and arms tomorrow's. */
class AdhkarReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val kind = intent.getStringExtra(AdhkarReminder.EXTRA_KIND)
            ?.let { name -> AdhkarReminder.Kind.values().firstOrNull { it.name == name } }
        val prefs = PrayerSchedule.prefs(context)
        // Switched off after it was armed: say nothing.
        if (kind != null && prefs.getBoolean(kind.prefKey, false)) {
            AdhkarReminder.show(context, kind)
        }
        AdhkarReminder.schedule(context, prefs)
    }
}
