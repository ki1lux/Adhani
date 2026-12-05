package com.ki1lux.adhani

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Typeface
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.text.SpannableString
import android.text.Spanned
import android.text.style.StyleSpan
import android.util.Log
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews
import java.util.Calendar

/**
 * The home-screen widget: the prayer that matters now, a live countdown (or,
 * inside an Iqamah window, the time since its Adhan), the whole day as five
 * columns, and the city and Hijri date — the app's NextPrayerCard on the
 * home screen.
 *
 * It comes in four layouts (res/layout/widget_prayer_{small,square,medium,
 * large}.xml) that share view ids. Android 12+ is handed all four and shows
 * the one that best fits; on older versions the provider picks by the size
 * the launcher reports.
 *
 * Nothing here trusts stored trigger times: the day is recomputed with
 * [PrayerCalculator] on every update, and what to show comes from
 * [WidgetState], which follows the app's own countdown rules. The widget then
 * arms one alarm for the next moment any of it changes — an Adhan, the end of
 * an Iqamah window, the switch to tomorrow — so it stays right even if the
 * scheduler's per-prayer refreshes are missing.
 */
class PrayerWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        updateWidgets(context, appWidgetManager, appWidgetIds)
    }

    /** Below Android 12 the provider picks the layout, so a resize has to re-pick it. */
    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        updateWidgets(context, appWidgetManager, intArrayOf(appWidgetId))
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == ACTION_PRAYER_UPDATED) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, PrayerWidgetProvider::class.java))
            updateWidgets(context, manager, ids)
        }
    }

    /** The last widget was removed: nothing left to refresh. */
    override fun onDisabled(context: Context) {
        super.onDisabled(context)
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        alarmManager.cancel(boundaryIntent(context))
    }

    companion object {
        private const val TAG = "PrayerWidgetProvider"
        private const val PREFS_NAME = "FlutterSharedPreferences"

        /**
         * Sent by AlarmSchedulerHelper, PrayerUpdateWorker and this widget's own
         * boundary alarm, always component-addressed (see the manifest).
         */
        const val ACTION_PRAYER_UPDATED = "com.ki1lux.adhani.ACTION_PRAYER_UPDATED"

        /** Request code for the widget's own next-change alarm. Clear of
         *  AlarmSchedulerHelper's per-prayer codes (1..5, 101..105). */
        private const val BOUNDARY_REQUEST_CODE = 7300

        private const val DAY_MS = 24 * 60 * 60 * 1000L

        /** Names to show before the app has written its own. */
        private val DEFAULT_NAMES = arrayOf("", "الفجر", "الظهر", "العصر", "المغرب", "العشاء")

        private const val CAPTION_TO_ADHAN = "المتبقي على الأذان"
        private const val CAPTION_SINCE_ADHAN = "مضى على الأذان"
        private const val CAPTION_NO_DATA = "افتح التطبيق لحساب المواقيت"
        private const val TITLE_NO_DATA = "أذاني"

        /**
         * Row view ids, indexed by prayer id (1..5); index 0 is unused so the
         * arrays line up with the ids used everywhere else in the app. Direct
         * R references rather than getIdentifier(), which R8 can't see.
         */
        private val NAME_VIEW_IDS = intArrayOf(
            0,
            R.id.text_name_1, R.id.text_name_2, R.id.text_name_3,
            R.id.text_name_4, R.id.text_name_5
        )
        private val TIME_VIEW_IDS = intArrayOf(
            0,
            R.id.text_time_1, R.id.text_time_2, R.id.text_time_3,
            R.id.text_time_4, R.id.text_time_5
        )

        /**
         * Smallest size, in dp, each layout needs. Android 12+ shows the one
         * closest to the widget's size among those that fit; older versions use
         * the same thresholds in [layoutFor]. Measured on a Pixel launcher,
         * where one row is ~105dp once the launcher's padding is taken off: the
         * medium layout has to fit inside that for a 4x1 to show the day.
         */
        private val SMALL_MIN = SizeF(110f, 40f)
        private val SQUARE_MIN = SizeF(110f, 130f)
        private val MEDIUM_MIN = SizeF(220f, 88f)
        private val LARGE_MIN = SizeF(220f, 165f)

        /// Shown in the footer once times read from storage are old enough to
        /// have visibly drifted. Only possible without stored coordinates —
        /// with them, the day is recomputed every time.
        private const val STALE_MARKER = "غير محدّث"
        private const val STALE_AFTER_MS = 3 * DAY_MS

        /**
         * Everything the widget shows, computed once per update. Also what the
         * countdown notification shows ([CountdownNotification]), so the two can
         * never disagree.
         */
        internal class Day(
            val names: Array<String>,
            /** Adhan instants for the day the strip shows, 1..5; null when none are known. */
            val shown: LongArray?,
            val snapshot: WidgetState.Snapshot?,
            val footer: String,
        )

        private fun updateWidgets(context: Context, manager: AppWidgetManager, ids: IntArray) {
            if (ids.isEmpty()) return
            val day = compute(context)
            for (id in ids) {
                try {
                    manager.updateAppWidget(id, viewsFor(context, manager, id, day))
                } catch (e: Exception) {
                    // One bad update must not take the others, or the next
                    // refresh alarm, down with it.
                    Log.e(TAG, "Widget $id update failed: ${e.message}")
                }
            }
            day.snapshot?.let { scheduleBoundaryRefresh(context, it.nextChangeMillis) }
        }

        internal fun compute(context: Context): Day {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val now = System.currentTimeMillis()
            val names = Array(6) { id ->
                if (id == 0) "" else prefs.getString("flutter.prayer_${id}_name", null) ?: DEFAULT_NAMES[id]
            }

            // Computed rather than read back, so the widget is right on a
            // device that has never had a connection, and can never drift from
            // what the app and the notification show.
            val coordinates = PrayerSchedule.coordinates(prefs)
            val method = PrayerSchedule.method(prefs)
            val offsets = PrayerSchedule.userOffsets(prefs)
            fun dayAt(offset: Int): LongArray? {
                val at = coordinates ?: return null
                val date = Calendar.getInstance().apply { add(Calendar.DAY_OF_YEAR, offset) }
                val times = PrayerCalculator.compute(at.latitude, at.longitude, date, method, offsets)
                    ?: return null
                return LongArray(6) { id -> if (id == 0) 0L else times.millisForId(id) }
            }

            var today = dayAt(0)
            val computed = today != null
            var yesterday = if (computed) dayAt(-1) else null
            var tomorrow = if (computed) dayAt(1) else null

            // No coordinates yet (or a polar day the library can't resolve):
            // fall back to the HH:mm the app last stored.
            if (today == null) {
                today = storedToday(prefs)
            }
            if (today != null) {
                yesterday = yesterday ?: shifted(today, -DAY_MS)
                tomorrow = tomorrow ?: shifted(today, DAY_MS)
            }

            val snapshot = if (today != null && yesterday != null && tomorrow != null) {
                WidgetState.at(now, yesterday, today, tomorrow)
            } else {
                null
            }
            val shown = when {
                snapshot == null -> null
                snapshot.dayOffset == 1 -> tomorrow
                else -> today
            }

            return Day(names, shown, snapshot, footerText(prefs, coordinates, method, !computed))
        }

        /** City and Hijri date, joined with " • " — the countdown notification shows the same line. */
        private fun footerText(
            prefs: SharedPreferences,
            coordinates: PrayerSchedule.Coordinates?,
            method: Int,
            fromStorage: Boolean,
        ): String {
            val city = prefs.getString("flutter.city_name", null).orEmpty()
            // Maghrib-aware: the Islamic day begins at sunset, so after Maghrib
            // this is already the next Gregorian day's Hijri date.
            val hijri = coordinates?.let {
                PrayerCalculator.hijriNow(it.latitude, it.longitude, method)
            } ?: prefs.getString("flutter.cached_hijri_date", null).orEmpty()

            val parts = mutableListOf<String>()
            if (city.isNotEmpty()) parts += city
            if (hijri.isNotEmpty()) parts += hijri
            if (fromStorage && isStale(prefs)) parts += STALE_MARKER
            return parts.joinToString(" • ")
        }

        private fun viewsFor(context: Context, manager: AppWidgetManager, id: Int, day: Day): RemoteViews {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                return RemoteViews(
                    mapOf(
                        SMALL_MIN to bound(context, R.layout.widget_prayer_small, day),
                        SQUARE_MIN to bound(context, R.layout.widget_prayer_square, day),
                        MEDIUM_MIN to bound(context, R.layout.widget_prayer_medium, day),
                        LARGE_MIN to bound(context, R.layout.widget_prayer_large, day),
                    )
                )
            }
            return bound(context, layoutFor(manager.getAppWidgetOptions(id)), day)
        }

        /** Pre-Android-12 layout choice, from the size the launcher reports (portrait). */
        private fun layoutFor(options: Bundle): Int {
            val width = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0)
            val height = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 0)
            // No size reported yet: the large layout is the default 4x2.
            if (width == 0 || height == 0) return R.layout.widget_prayer_large
            return when {
                width < MEDIUM_MIN.width ->
                    if (height >= SQUARE_MIN.height) R.layout.widget_prayer_square
                    else R.layout.widget_prayer_small
                height >= LARGE_MIN.height -> R.layout.widget_prayer_large
                height >= MEDIUM_MIN.height -> R.layout.widget_prayer_medium
                else -> R.layout.widget_prayer_small
            }
        }

        /** One layout, filled in. Ids a layout doesn't have are simply skipped by RemoteViews. */
        private fun bound(context: Context, layout: Int, day: Day): RemoteViews {
            val views = RemoteViews(context.packageName, layout)
            views.setOnClickPendingIntent(android.R.id.background, openAppIntent(context))

            val accent = context.getColor(R.color.brand_accent)
            val body = context.getColor(R.color.brand_body)
            val label = context.getColor(R.color.brand_label)

            val snapshot = day.snapshot
            val shown = day.shown
            if (snapshot == null || shown == null) {
                views.setTextViewText(R.id.widget_next_name, TITLE_NO_DATA)
                views.setTextViewText(R.id.widget_caption, CAPTION_NO_DATA)
                views.setViewVisibility(R.id.widget_countdown, View.GONE)
                views.setTextViewText(R.id.widget_next_time, "")
                for (id in 1..5) {
                    views.setTextViewText(NAME_VIEW_IDS[id], day.names[id])
                    views.setTextViewText(TIME_VIEW_IDS[id], "--:--")
                }
                bindFooter(views, day.footer)
                views.setContentDescription(android.R.id.background, CAPTION_NO_DATA)
                return views
            }

            val focus = snapshot.prayerId
            val focusName = day.names[focus]
            val focusTime = PrayerCalculator.formatLocal(snapshot.adhanMillis)

            // Heading.
            views.setTextViewText(R.id.widget_next_name, focusName)
            views.setTextViewText(R.id.widget_next_time, focusTime)
            views.setViewVisibility(R.id.widget_countdown, View.VISIBLE)

            // Countdown. Chronometer counts against elapsedRealtime, so the
            // wall-clock instant is converted through the current offset.
            val nowWall = System.currentTimeMillis()
            val nowElapsed = SystemClock.elapsedRealtime()
            when (snapshot.phase) {
                WidgetState.Phase.TO_ADHAN -> {
                    views.setTextViewText(R.id.widget_caption, CAPTION_TO_ADHAN)
                    views.setChronometerCountDown(R.id.widget_countdown, true)
                    views.setChronometer(
                        R.id.widget_countdown, nowElapsed + (snapshot.adhanMillis - nowWall), "%s", true
                    )
                    views.setTextColor(R.id.widget_countdown, context.getColor(R.color.brand_heading))
                }
                WidgetState.Phase.SINCE_ADHAN -> {
                    // Inside the Iqamah window: time since the Adhan, in the
                    // countdown/urgency red, as the app's card shows it.
                    views.setTextViewText(R.id.widget_caption, CAPTION_SINCE_ADHAN)
                    views.setChronometerCountDown(R.id.widget_countdown, false)
                    views.setChronometer(
                        R.id.widget_countdown, nowElapsed - (nowWall - snapshot.adhanMillis), "%s", true
                    )
                    views.setTextColor(R.id.widget_countdown, context.getColor(R.color.brand_danger))
                }
            }

            // The day: the prayer in focus in accent and bold, the ones already
            // past in the dimmer label tier, the rest in body — NextPrayerCard's
            // three states.
            for (id in 1..5) {
                val name = day.names[id]
                val time = PrayerCalculator.formatLocal(shown[id])
                val color = when {
                    id == focus -> accent
                    snapshot.passed[id] -> label
                    else -> body
                }
                views.setTextViewText(NAME_VIEW_IDS[id], if (id == focus) bold(name) else name)
                views.setTextViewText(TIME_VIEW_IDS[id], if (id == focus) bold(time) else time)
                views.setTextColor(NAME_VIEW_IDS[id], color)
                views.setTextColor(TIME_VIEW_IDS[id], color)
            }

            bindFooter(views, day.footer)

            // One spoken sentence for the whole widget, since the countdown
            // itself changes every second.
            val spoken = when (snapshot.phase) {
                WidgetState.Phase.TO_ADHAN -> "الصلاة القادمة: $focusName، الساعة $focusTime"
                WidgetState.Phase.SINCE_ADHAN -> "حان وقت صلاة $focusName، الساعة $focusTime"
            }
            views.setContentDescription(android.R.id.background, spoken)
            return views
        }

        private fun bindFooter(views: RemoteViews, footer: String) {
            views.setTextViewText(R.id.widget_footer, footer)
            views.setViewVisibility(R.id.widget_footer, if (footer.isEmpty()) View.GONE else View.VISIBLE)
        }

        private fun bold(text: String): CharSequence =
            SpannableString(text).apply {
                setSpan(StyleSpan(Typeface.BOLD), 0, length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            }

        private fun openAppIntent(context: Context): PendingIntent =
            PendingIntent.getActivity(
                context,
                0,
                Intent(context, MainActivity::class.java),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )

        private fun boundaryIntent(context: Context): PendingIntent =
            PendingIntent.getBroadcast(
                context,
                BOUNDARY_REQUEST_CODE,
                Intent(context, PrayerWidgetProvider::class.java).setAction(ACTION_PRAYER_UPDATED),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )

        /**
         * Redraws the widget at the next moment it changes. A second past the
         * boundary, so the redraw lands on the new state rather than a hair
         * before it. Exact when the app may; a widget a few minutes late is
         * still better than none, so otherwise inexact.
         */
        private fun scheduleBoundaryRefresh(context: Context, atMillis: Long) {
            val at = atMillis + 1_000L
            if (at <= System.currentTimeMillis()) return
            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val intent = boundaryIntent(context)
            try {
                if (AlarmSchedulerHelper.canScheduleExact(context)) {
                    alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, intent)
                } else {
                    alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, intent)
                }
            } catch (e: Exception) {
                Log.w(TAG, "Could not arm the widget's next refresh: ${e.message}")
            }
        }

        /** Today's Adhans from the stored "HH:mm" strings, or null if any is missing. */
        private fun storedToday(prefs: SharedPreferences): LongArray? {
            val out = LongArray(6)
            for (id in 1..5) {
                val time = prefs.getString("flutter.prayer_${id}_time", null) ?: return null
                out[id] = todayMillisFor(time) ?: return null
            }
            return out
        }

        private fun shifted(times: LongArray, by: Long): LongArray =
            LongArray(times.size) { i -> if (i == 0) 0L else times[i] + by }

        /** Parses an "HH:mm" prayer time into today's epoch millis. */
        private fun todayMillisFor(time: String): Long? {
            val parts = time.split(":")
            if (parts.size != 2) return null
            return try {
                Calendar.getInstance().apply {
                    set(Calendar.HOUR_OF_DAY, parts[0].trim().toInt())
                    set(Calendar.MINUTE, parts[1].trim().toInt())
                    set(Calendar.SECOND, 0)
                    set(Calendar.MILLISECOND, 0)
                }.timeInMillis
            } catch (e: Exception) {
                null
            }
        }

        /** True when the stored prayer data is old enough to have drifted visibly. */
        private fun isStale(prefs: SharedPreferences): Boolean {
            val raw = prefs.getString("flutter.last_prayer_update", null) ?: return false
            return try {
                val parsed = java.text.SimpleDateFormat(
                    "yyyy-MM-dd'T'HH:mm:ss.SSS", java.util.Locale.US
                ).parse(raw) ?: return false
                System.currentTimeMillis() - parsed.time > STALE_AFTER_MS
            } catch (e: Exception) {
                false
            }
        }
    }
}
