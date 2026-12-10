package com.ki1lux.adhani

import android.app.Notification
import android.app.NotificationManager
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.graphics.Typeface
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import android.text.style.StyleSpan
import android.util.Log
import androidx.core.app.NotificationCompat
import java.util.Locale

/**
 * PERSONAL BUILD (main only): the countdown notification as it used to be —
 * a foreground service that draws the countdown itself, with seconds, in the
 * text line: "02:15:30 — العصر 15:05", and "05:12+" in red during the Iqamah
 * window. The release branch removes this file and keeps the service-free
 * [CountdownNotification]; this type needs a `specialUse` declaration on Play.
 *
 * What it shows follows today's rules, not the old service's own: the state
 * is [PrayerWidgetProvider.compute] / [WidgetState], the same one the widget
 * and [CountdownNotification] use, so they can't disagree. That state is only
 * recomputed when it says something changes (or every
 * [MAX_STATE_AGE_MS]); a tick just formats the time to or since the Adhan.
 *
 * Started and stopped through [CountdownNotification.refresh] / `hide`, so
 * every caller (boot, time change, the worker, the Adhan alarm, Settings) is
 * unchanged. Its change alarm still does the day rollover (writer #3).
 *
 * Battery: it redraws once a second while the screen is on and once a minute
 * while it is off, and snaps back to seconds the moment the screen comes on.
 */
class PrayerCountdownService : Service() {

    companion object {
        private const val TAG = "PrayerCountdownService"
        private const val TICK_AWAKE_MS = 1_000L
        private const val TICK_ASLEEP_MS = 60_000L

        /** Upper bound on how stale the cached state may get, as a safety net. */
        private const val MAX_STATE_AGE_MS = 15 * 60_000L

        /**
         * Starts the service, or makes a running one recompute now. False if
         * Android refused (Android 12+ from the background without an
         * exemption) — the caller then shows the chronometer notification.
         */
        fun start(context: Context): Boolean = try {
            context.startForegroundService(Intent(context, PrayerCountdownService::class.java))
            true
        } catch (e: Exception) {
            Log.w(TAG, "Countdown service not started: ${e.message}")
            false
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, PrayerCountdownService::class.java))
        }
    }

    private val handler = Handler(Looper.getMainLooper())
    private var builder: NotificationCompat.Builder? = null

    private var day: PrayerWidgetProvider.Companion.Day? = null
    private var dayComputedAt = 0L

    @Volatile
    private var screenOn = true

    private val tick = object : Runnable {
        override fun run() {
            update()
            val interval = if (screenOn) TICK_AWAKE_MS else TICK_ASLEEP_MS
            // Aligned to the next whole second, so the digits change in step
            // with the clock rather than drifting against it.
            val delay = interval - System.currentTimeMillis() % 1_000L
            handler.postAtTime(this, SystemClock.uptimeMillis() + delay)
        }
    }

    /** Screen on/off can only be seen from a receiver registered at runtime. */
    private val screenReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            val nowOn = intent.action == Intent.ACTION_SCREEN_ON
            if (nowOn == screenOn) return
            screenOn = nowOn
            // Waking the phone shows the right second immediately.
            handler.removeCallbacks(tick)
            handler.post(tick)
        }
    }

    override fun onCreate() {
        super.onCreate()
        screenOn = getSystemService(PowerManager::class.java)?.isInteractive ?: true
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_ON)
            addAction(Intent.ACTION_SCREEN_OFF)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(screenReceiver, filter, RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            registerReceiver(screenReceiver, filter)
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (!CountdownNotification.isEnabled(this)) {
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
            return START_NOT_STICKY
        }

        // Every start is a request to recompute (a new city, a time change, a
        // re-post after a swipe), so drop the cached state.
        day = null
        try {
            val notification = build(System.currentTimeMillis())
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                startForeground(
                    CountdownNotification.NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
                )
            } else {
                startForeground(CountdownNotification.NOTIFICATION_ID, notification)
            }
        } catch (e: Exception) {
            Log.w(TAG, "Could not go foreground, using the plain notification: ${e.message}")
            stopSelf()
            CountdownNotification.postPlain(this)
            return START_NOT_STICKY
        }

        handler.removeCallbacks(tick)
        handler.post(tick)
        return START_STICKY
    }

    override fun onDestroy() {
        handler.removeCallbacks(tick)
        try {
            unregisterReceiver(screenReceiver)
        } catch (e: Exception) {
            // Never registered, or already gone.
        }
        super.onDestroy()
    }

    /** Swiped out of recents: make sure the countdown carries on. */
    override fun onTaskRemoved(rootIntent: Intent?) {
        CountdownNotification.refresh(this)
        super.onTaskRemoved(rootIntent)
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun update() {
        try {
            val notification = build(System.currentTimeMillis())
            getSystemService(NotificationManager::class.java)
                ?.notify(CountdownNotification.NOTIFICATION_ID, notification)
        } catch (e: Exception) {
            Log.w(TAG, "Countdown tick failed: ${e.message}")
        }
    }

    private fun currentDay(now: Long): PrayerWidgetProvider.Companion.Day {
        val cached = day
        val changeAt = cached?.snapshot?.nextChangeMillis
        if (cached != null &&
            (changeAt == null || now < changeAt) &&
            now - dayComputedAt < MAX_STATE_AGE_MS
        ) {
            return cached
        }
        return PrayerWidgetProvider.compute(this).also {
            day = it
            dayComputedAt = now
        }
    }

    private fun build(now: Long): Notification {
        val d = currentDay(now)
        val line = CountdownLine.of(d.snapshot, d.names, d.footer, now, PrayerCalculator::formatLocal)

        val text: CharSequence = if (line.urgent) {
            SpannableStringBuilder(line.text).apply {
                val end = line.text.indexOf(" — ").takeIf { it > 0 } ?: line.text.length
                setSpan(ForegroundColorSpan(getColor(R.color.brand_danger)), 0, end, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                setSpan(StyleSpan(Typeface.BOLD), 0, end, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            }
        } else {
            line.text
        }

        val b = builder ?: NotificationCompat.Builder(this, CountdownNotification.CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_adhan)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setCategory(NotificationCompat.CATEGORY_STATUS)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setShowWhen(false)
            .setContentIntent(CountdownNotification.openAppIntent(this))
            .setDeleteIntent(CountdownNotification.dismissedIntent(this))
            .also {
                CountdownNotification.ensureChannel(this)
                builder = it
            }

        return b.setContentTitle(line.title).setContentText(text).build()
    }
}

/**
 * What [PrayerCountdownService] writes on each tick. Pure, so it is
 * unit-tested without a device (`CountdownLineTest`).
 */
object CountdownLine {

    data class Line(val title: String, val text: String, val urgent: Boolean)

    const val TITLE_FALLBACK = "أوقات الصلاة"

    fun of(
        snapshot: WidgetState.Snapshot?,
        names: Array<String>,
        footer: String,
        now: Long,
        timeText: (Long) -> String,
    ): Line {
        if (snapshot == null) {
            return Line(
                footer.ifEmpty { CountdownNotification.TITLE_NO_DATA },
                CountdownNotification.TEXT_NO_DATA,
                false,
            )
        }
        val title = footer.ifEmpty { TITLE_FALLBACK }
        val prayer = "${names[snapshot.prayerId]} ${timeText(snapshot.adhanMillis)}"
        return when (snapshot.phase) {
            WidgetState.Phase.TO_ADHAN ->
                // Rounded up, so it reads 00:01 until the Adhan, never 00:00 early.
                Line(title, "${clock(snapshot.adhanMillis - now + 999L)} — $prayer", false)
            WidgetState.Phase.SINCE_ADHAN ->
                Line(title, "${clock(now - snapshot.adhanMillis)}+ — $prayer", true)
        }
    }

    /** HH:MM:SS, or MM:SS under an hour; whole seconds, rounded down. */
    fun clock(millis: Long): String {
        val total = millis.coerceAtLeast(0L) / 1_000L
        val h = total / 3600
        val m = (total % 3600) / 60
        val s = total % 60
        return if (h > 0) {
            String.format(Locale.US, "%02d:%02d:%02d", h, m, s)
        } else {
            String.format(Locale.US, "%02d:%02d", m, s)
        }
    }
}
