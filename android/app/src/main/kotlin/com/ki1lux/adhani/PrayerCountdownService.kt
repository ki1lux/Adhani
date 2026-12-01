package com.ki1lux.adhani

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import androidx.core.text.HtmlCompat

/**
 * Foreground Service that shows a persistent notification with countdown
 * to the next prayer time.
 *
 * Optimizations applied:
 * 1. Doze-resilient: uses postAtTime(SystemClock.uptimeMillis) instead of postDelayed
 * 2. Cached builder: reuses NotificationCompat.Builder, only updates text
 * 3. Zero-moment state machine: handles prayer transition gracefully
 * 4. 1-second ticks for live countdown and instant midnight detection
 */
class PrayerCountdownService : Service() {

    companion object {
        private const val TAG = "PrayerCountdownService"
        private const val CHANNEL_ID = "prayer_countdown_channel"
        private const val NOTIFICATION_ID = 2001

        /**
         * Update cadence while the screen is on — the countdown is being
         * looked at, so it has to move once a second.
         */
        private const val TICK_INTERVAL_AWAKE_MS = 1_000L

        /**
         * Update cadence while the screen is off.
         *
         * The service used to tick once a second unconditionally, which meant
         * ~86,400 notification rebuilds a day, the overwhelming majority of
         * them rendered to a screen nobody was looking at. Each one wakes the
         * app process, allocates a Notification and round-trips to the system
         * NotificationManager. Dropping to a minute while the screen is off
         * cuts that by ~98% with nothing visible lost: the display is the only
         * consumer of a per-second value, and [screenReceiver] snaps straight
         * back to the awake cadence — with an immediate repaint — the instant
         * the screen comes back on.
         */
        private const val TICK_INTERVAL_ASLEEP_MS = 60_000L

        /** User-facing switch for this notification (written by the Dart settings screen). */
        private const val KEY_COUNTDOWN_ENABLED = "flutter.countdown_notification_enabled"

        /**
         * How long to wait before re-attempting a day rollover that didn't
         * resolve. The tick is 1s, so without this an offline device would
         * hammer the API once a second for the rest of the day.
         */
        private const val ROLLOVER_RETRY_INTERVAL_MS = 5 * 60 * 1000L

        /** Bound on the roll-forward search in [findNextPrayer]. */
        private const val MAX_ROLL_FORWARD_DAYS = 400
        private const val PREFS_NAME = "FlutterSharedPreferences"

        /** Whether the user wants the persistent countdown notification at all. */
        fun isEnabled(context: Context): Boolean =
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .getBoolean(KEY_COUNTDOWN_ENABLED, true)

        /**
         * Static helper to start the countdown service from anywhere.
         * Called by BootReceiver, PrayerAlarmReceiver, and onTaskRemoved.
         *
         * Respects the user's preference: an ongoing foreground service the
         * user has switched off must not come back on the next reboot, prayer
         * alarm or daily worker run.
         */
        fun startIfNeeded(context: Context) {
            if (!isEnabled(context)) {
                Log.d(TAG, "Countdown notification disabled by user — not starting")
                return
            }
            try {
                val intent = Intent(context, PrayerCountdownService::class.java)
                context.startForegroundService(intent)
                Log.d(TAG, "Countdown service (re)started")
            } catch (e: Exception) {
                // ForegroundServiceStartNotAllowedException on Android 12+ when
                // the caller isn't in an exempt state (e.g. a WorkManager job).
                // The next alarm or app launch will start it.
                Log.e(TAG, "Failed to start countdown service: ${e.message}")
            }
        }
    }

    private val handler = Handler(Looper.getMainLooper())
    private lateinit var prefs: SharedPreferences

    // Pro-tip #2: Keep a reference to the builder — don't recreate every tick
    private var cachedBuilder: NotificationCompat.Builder? = null
    private var currentPrayerId: Int? = null // Track which prayer we're counting down to
    private var lastTrackedDate: String = "" // Track date to detect midnight crossing
    private var lastNotificationHour: Int = -1 // Track hour to refresh setWhen() each hour
    
    /** Drives the tick cadence — see [TICK_INTERVAL_ASLEEP_MS]. */
    @Volatile
    private var screenOn = true

    private val updateRunnable = object : Runnable {
        override fun run() {
            updateNotification()
            // Pro-tip #1: Use postAtTime with uptimeMillis for Doze resilience
            val interval = if (screenOn) TICK_INTERVAL_AWAKE_MS else TICK_INTERVAL_ASLEEP_MS
            handler.postAtTime(this, SystemClock.uptimeMillis() + interval)
        }
    }

    /**
     * Keeps [screenOn] honest. Screen on/off can only be observed from a
     * dynamically registered receiver — the system refuses to deliver these to
     * a manifest-declared one.
     */
    private val screenReceiver = object : android.content.BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            val nowOn = intent.action == Intent.ACTION_SCREEN_ON
            if (nowOn == screenOn) return
            screenOn = nowOn
            // Re-anchor the loop so waking the device gives an up-to-date
            // countdown immediately rather than up to a minute later.
            handler.removeCallbacks(updateRunnable)
            handler.post(updateRunnable)
        }
    }

    override fun onCreate() {
        super.onCreate()
        prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        // Initialize as empty so the first tick sets it correctly based on the current time vs Isha
        lastTrackedDate = ""
        createNotificationChannel()

        screenOn = (getSystemService(Context.POWER_SERVICE) as android.os.PowerManager).isInteractive
        val screenFilter = android.content.IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_ON)
            addAction(Intent.ACTION_SCREEN_OFF)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(screenReceiver, screenFilter, RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            registerReceiver(screenReceiver, screenFilter)
        }

        Log.d(TAG, "Service created")
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        Log.d(TAG, "Service started")

        // The user can switch this notification off. Honour that even if
        // something still holds a stale start intent.
        if (!isEnabled(this)) {
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
            return START_NOT_STICKY
        }

        // Build initial notification
        val notification = buildInitialNotification()
        try {
            startForeground(
                NOTIFICATION_ID,
                notification,
                android.content.pm.ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
            )
        } catch (e: Exception) {
            Log.e(TAG, "Failed to start foreground: ${e.message}")
            stopSelf()
            return START_NOT_STICKY
        }

        // Start periodic updates
        handler.removeCallbacks(updateRunnable)
        handler.post(updateRunnable)

        return START_STICKY
    }

    override fun onDestroy() {
        Log.d(TAG, "Service destroyed")
        handler.removeCallbacks(updateRunnable)
        try {
            unregisterReceiver(screenReceiver)
        } catch (e: Exception) {
            // Never registered, or already gone.
        }
        super.onDestroy()
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        // Auto-restart when user swipes app from recents
        Log.d(TAG, "Task removed — restarting countdown service")
        startIfNeeded(this)
        super.onTaskRemoved(rootIntent)
    }

    override fun onBind(intent: Intent?): IBinder? = null

    /**
     * Recompute the schedule when the reporting day rolls over.
     *
     * This used to be an HTTP fetch on a background thread, with a retry
     * ladder and a "couldn't reach the server" failure branch that froze the
     * notification on "حان وقت صلاة الفجر" indefinitely. [PrayerSchedule.write]
     * is a local calculation — it takes microseconds, cannot fail for network
     * reasons, and runs inline on the tick.
     */
    private fun refreshScheduleForNewDay(targetDay: Calendar): Boolean {
        val written = PrayerSchedule.write(this, targetDay)
        if (!written) {
            Log.w(TAG, "Schedule could not be computed for this day")
            return false
        }

        AlarmSchedulerHelper.rescheduleAllFromPrefs(this)
        Log.d(TAG, "Recomputed schedule for the new reporting day")
        return true
    }

    /**
     * Update notification. Ticks every 1 second now.
     */
    private fun updateNotification() {
        val now = System.currentTimeMillis()

        // 1. Which day are we reporting on? After Isha + 35m the next prayer
        // is tomorrow's Fajr, so that is the schedule to show.
        val nowCal = PrayerSchedule.reportingDay(prefs)
        val targetDayStr = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(nowCal.time)

        if (lastTrackedDate.isEmpty()) {
            lastTrackedDate = targetDayStr
        } else if (targetDayStr != lastTrackedDate) {
            Log.d(TAG, "🌙 Shifted to new reporting day: $targetDayStr")

            // Refresh the notification's system timestamp so it doesn't stick.
            cachedBuilder?.setWhen(System.currentTimeMillis())
            cachedBuilder?.setShowWhen(true)

            // Local computation, so unlike the old fetch this either works or
            // the latitude makes it meaningless — there is no transient
            // failure to retry and no rollover to lose.
            if (refreshScheduleForNewDay(nowCal)) {
                lastTrackedDate = targetDayStr
            }
        }

        val nextPrayer = findNextPrayer(now)

        // Line 1: City + Hijri date.
        //
        // Resolved from the cache on every tick rather than read from the
        // stored `cached_hijri_date` string, so the date turns over exactly at
        // Maghrib — when the Islamic day actually begins — instead of whenever
        // something last happened to write that key. The stored value remains
        // the fallback for installs whose cache hasn't been filled yet.
        val city = prefs.getString("flutter.city_name", null) ?: ""
        // Recomputed every tick rather than read from a stored string, so the
        // date turns over exactly at Maghrib — when the Islamic day actually
        // begins — instead of whenever something last happened to write it.
        val coordinates = PrayerSchedule.coordinates(prefs)
        val hijri = if (coordinates != null) {
            PrayerCalculator.hijriNow(
                coordinates.latitude, coordinates.longitude, PrayerSchedule.method(prefs)
            )
        } else {
            prefs.getString("flutter.cached_hijri_date", null) ?: ""
        }
        val title = when {
            city.isNotEmpty() && hijri.isNotEmpty() -> "$city • $hijri"
            city.isNotEmpty() -> city
            hijri.isNotEmpty() -> hijri
            else -> "أوقات الصلاة"
        }

        // Line 2: Prayer name + time + live countdown
        var text: CharSequence

        if (nextPrayer != null) {
            val remainingMs = nextPrayer.triggerMillis - now
            val displayTime = prefs.getString("flutter.prayer_${nextPrayer.id}_time", null) ?: ""

            if (remainingMs <= 0) {
                // Determine how much time has passed since the prayer triggered
                val elapsedSinceTrigger = now - nextPrayer.triggerMillis
                // If it's Maghrib, Iqamah is 15 minutes. Otherwise, 30 minutes.
                val iqamaLimitMs = if (nextPrayer.name == "المغرب") {
                    15 * 60 * 1000L // 15 minutes
                } else {
                    30 * 60 * 1000L // 30 minutes
                }

                if (elapsedSinceTrigger < iqamaLimitMs) {
                    // Count UPwards: How much time has elapsed since the Adhan
                    val totalSeconds = elapsedSinceTrigger / 1000
                    val minutes = totalSeconds / 60
                    val seconds = totalSeconds % 60

                    val formattedMinutes = String.format(Locale.US, "%02d", minutes)
                    val formattedSeconds = String.format(Locale.US, "%02d", seconds)

                    val iqamaCountdownStr = if (minutes > 0) {
                        "$formattedMinutes:$formattedSeconds+" // Changed format to minutes:seconds
                    } else {
                        "$formattedMinutes:$formattedSeconds+"
                    }
                    
                    val htmlText = "<b><font color='#FF5E5E'>$iqamaCountdownStr</font></b> — ${nextPrayer.name} $displayTime"
                    text = HtmlCompat.fromHtml(htmlText, HtmlCompat.FROM_HTML_MODE_LEGACY)
                    currentPrayerId = nextPrayer.id 
                } else {
                    text = "حان وقت صلاة ${nextPrayer.name}"
                    currentPrayerId = null
                }
            } else {
                val totalSeconds = remainingMs / 1_000
                val hours = totalSeconds / 3600
                val minutes = (totalSeconds % 3600) / 60
                val seconds = totalSeconds % 60

                val formattedHours = String.format(Locale.US, "%02d", hours)
                val formattedMinutes = String.format(Locale.US, "%02d", minutes)
                val formattedSeconds = String.format(Locale.US, "%02d", seconds)

                val countdownStr = when {
                    hours > 0 -> "$formattedHours:$formattedMinutes:$formattedSeconds"
                    minutes > 0 -> "$formattedMinutes:$formattedSeconds"
                    else -> "$formattedMinutes:$formattedSeconds"
                }

                text = if (displayTime.isNotEmpty()) {
                    "$countdownStr — ${nextPrayer.name} $displayTime"
                } else {
                    "$countdownStr — ${nextPrayer.name}"
                }
                currentPrayerId = nextPrayer.id
            }
        } else {
            text = "لا توجد صلاة قادمة"
        }

        val builder = getOrCreateBuilder()
        builder.setContentTitle(title)

        // Refresh the notification's displayed timestamp every hour so it never shows "yesterday".
        // We compare the current hour-of-day to detect when the hour rolls over.
        val currentHour = nowCal.get(Calendar.HOUR_OF_DAY)
        if (currentHour != lastNotificationHour) {
            lastNotificationHour = currentHour
            builder.setWhen(System.currentTimeMillis())
        }
        
        builder.setContentText(text)

        val mgr = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        mgr.notify(NOTIFICATION_ID, builder.build())
    }

    private fun getOrCreateBuilder(): NotificationCompat.Builder {
        cachedBuilder?.let { return it }

        val tapIntent = Intent(this, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        }
        val tapPending = PendingIntent.getActivity(
            this, 0, tapIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_adhan)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setCategory(NotificationCompat.CATEGORY_STATUS)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setWhen(System.currentTimeMillis())
            .setShowWhen(true)
            .setContentIntent(tapPending)
            .setSilent(true)

        cachedBuilder = builder
        return builder
    }

    private fun buildInitialNotification(): android.app.Notification {
        val builder = getOrCreateBuilder()
        builder.setContentTitle("أوقات الصلاة")
        builder.setContentText("جاري التحميل...")
        return builder.build()
    }

    private fun findNextPrayer(now: Long): NextPrayer? {
        var closestFuture: NextPrayer? = null
        var activeIqamah: NextPrayer? = null
        var earliestToday: NextPrayer? = null

        for (prayerId in 1..5) {
            val name = prefs.getString("flutter.prayer_${prayerId}_name", null) ?: continue
            val triggerMillis = prefs.getLong("flutter.prayer_${prayerId}_trigger_millis", 0L)

            val isEnabled = prefs.getBoolean("flutter.adhan_enabled_$name", true)
            if (!isEnabled || triggerMillis <= 0) continue

            // Track the earliest prayer of the day (usually Fajr) to use as a fallback
            if (earliestToday == null || triggerMillis < earliestToday.triggerMillis) {
                earliestToday = NextPrayer(prayerId, name, triggerMillis)
            }

            // For Maghrib, Iqama is 15 mins (900,000s), otherwise 30 mins (1,800,000s)
            val iqamaLimitMs = if (name == "المغرب") {
                15 * 60 * 1000L // 15 minutes
            } else {
                30 * 60 * 1000L // 30 minutes
            }

            // The flutter plugin updates the `triggerMillis` to tomorrow once the prayer passes.
            // So if `triggerMillis` is tomorrow, we must check if *today's* version of this prayer 
            // just passed and is still in the Iqamah window.
            val todaysTriggerMillis = if (triggerMillis > now + 12 * 60 * 60 * 1000L) {
                // If it's more than 12 hours away, it's likely tomorrow's time. 
                // Subtract 24 hours to get today's trigger time.
                triggerMillis - 24 * 60 * 60 * 1000L
            } else {
                triggerMillis
            }

            // If the prayer has passed today, check if we are *currently* in its Iqamah window
            if (now >= todaysTriggerMillis && now < todaysTriggerMillis + iqamaLimitMs) {
                activeIqamah = NextPrayer(prayerId, name, todaysTriggerMillis)
            }

            // Only consider for "closestFuture" if it hasn't passed (or is exactly now)
            if (triggerMillis >= now) {
                if (closestFuture == null || triggerMillis < closestFuture.triggerMillis) {
                    closestFuture = NextPrayer(prayerId, name, triggerMillis)
                }
            }
        }

        // If we are actively in an Iqamah window, prioritize showing that
        if (activeIqamah != null) return activeIqamah
        
        // If there's a future prayer today, return it
        if (closestFuture != null) return closestFuture
        
        // If NO prayers are left today (e.g. Isha finished running in complete background),
        // fall back to tomorrow's Fajr by rolling today's earliest prayer forward.
        //
        // This has to be a loop. A single +24h assumes the stored triggers are
        // at most one day stale — on a device that has been offline longer, the
        // result was *still* in the past, so remainingMs stayed negative and the
        // notification froze on "حان وقت صلاة الفجر" permanently.
        if (earliestToday != null) {
            var rolled = earliestToday.triggerMillis
            var guard = 0
            while (rolled <= now && guard < MAX_ROLL_FORWARD_DAYS) {
                rolled += 24 * 60 * 60 * 1000L
                guard++
            }
            if (rolled > now) {
                return NextPrayer(earliestToday.id, earliestToday.name, rolled)
            }
        }

        return null
    }

    private data class NextPrayer(
        val id: Int,
        val name: String,
        val triggerMillis: Long
    )

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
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

            val mgr = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            mgr.createNotificationChannel(channel)
        }
    }
}
