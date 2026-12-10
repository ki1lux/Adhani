package com.ki1lux.adhani

import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.util.Log

/**
 * Plays the Adhan, in the foreground with [AdhanNotification], and stops it
 * on the notification's Stop button, on the notification being swiped away,
 * or — unless the user turned it off in Settings — on the volume or power
 * button.
 */
class AdhanAlarmService : Service() {

    companion object {
        private const val TAG = "AdhanAlarmService"
        private const val NOTIFICATION_ID = 1001
        const val ACTION_STOP_ADHAN = "com.ki1lux.adhani.STOP_ADHAN"

        /** Longest the Adhan may run before the service stops itself. */
        private const val MAX_PLAYBACK_MS = 6 * 60 * 1000L

        /**
         * Settings → "إيقاف الأذان بأزرار الهاتف" (Dart writes
         * `adhan_stop_by_buttons`; the plugin adds the `flutter.` prefix).
         * Absent means on — the behaviour before the switch existed.
         */
        private const val KEY_STOP_BY_BUTTONS = "flutter.adhan_stop_by_buttons"

        /**
         * Screen on/off events this soon after the Adhan starts are not
         * treated as a power-button press — see [screenStateReceiver].
         */
        private const val SCREEN_EVENT_GRACE_MS = 2_000L
    }

    private var currentPrayerName = "الصلاة"
    private var currentPrayerTime = ""
    private val handler = Handler(Looper.getMainLooper())
    private var isPlaying = false

    /**
     * Hard ceiling on how long this foreground service may live.
     *
     * The service normally stops itself from [AdhanPlayer]'s completion
     * callback. If MediaPlayer stalls without ever reporting completion or an
     * error — a decoder wedged on a corrupt file, audio focus lost to a call
     * that never ends — nothing else would ever call [stopAdhanAndService],
     * and a foreground service with a wake-locked media player would sit there
     * draining the battery until the user rebooted. The longest bundled Adhan
     * is under four minutes.
     */
    private val playbackTimeout = Runnable {
        Log.w(TAG, "Adhan exceeded its maximum duration — stopping")
        stopAdhanAndService()
    }

    // Volume keys silence the Adhan — the same gesture that silences any
    // other alarm.
    private val hardwareButtonReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            Log.d(TAG, "Hardware/Screen action received: ${intent.action}")
            stopAdhanAndService()
        }
    }

    /**
     * The power button silences the Adhan, the same as it silences an
     * incoming call.
     *
     * Apps can't see the power key itself — only the system's window manager
     * gets it — but every press of it turns the screen off or on, and the
     * system broadcasts both. So a screen change while the Adhan is playing is
     * taken as the user's press.
     *
     * Two things change the screen without the user pressing anything, and
     * both are handled so they don't cut the Adhan short:
     *  - **The notification waking the screen.** Some devices light the screen
     *    for a high-priority notification, which is exactly what this
     *    service posts as it starts. Screen changes in the first
     *    [SCREEN_EVENT_GRACE_MS] are therefore not treated as a press.
     *  - **The screen timing out.** If the screen is on while the Adhan plays,
     *    [keepScreenOn] holds it on, so the only way it goes off is the power
     *    button (or a cover/proximity sensor, which is also deliberate).
     */
    private val screenStateReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (!isPlaying) return
            val sinceStart = System.currentTimeMillis() - playbackStartedAt
            if (sinceStart < SCREEN_EVENT_GRACE_MS) {
                Log.d(TAG, "Ignoring ${intent.action} ${sinceStart}ms after start")
                // The notification just lit the screen. Keep it lit so it
                // can't time out and be mistaken for a press later.
                if (intent.action == Intent.ACTION_SCREEN_ON) keepScreenOn()
                return
            }
            Log.d(TAG, "Power button (${intent.action}) — stopping Adhan")
            stopAdhanAndService()
        }
    }

    /**
     * Whether the volume and power buttons stop the Adhan, read once in
     * [onCreate]. When off, neither receiver is registered and the screen is
     * not held on — that wake lock only exists so a screen timeout isn't
     * mistaken for a power-button press.
     */
    private var stopByButtons = true

    /** When the current Adhan started, for [SCREEN_EVENT_GRACE_MS]. */
    private var playbackStartedAt = 0L

    /** Held only while the Adhan plays with the screen on — see [keepScreenOn]. */
    private var screenWakeLock: PowerManager.WakeLock? = null

    // The notification's Stop button, and the notification being swiped
    // away (its delete intent) — see AdhanNotification.
    private val stopReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            Log.d(TAG, "Stop action received")
            stopAdhanAndService()
        }
    }

    override fun onCreate() {
        super.onCreate()
        AdhanNotification.ensureChannel(this)
        // Register stop receiver
        val filter = IntentFilter(ACTION_STOP_ADHAN)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(stopReceiver, filter, RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            registerReceiver(stopReceiver, filter)
        }

        stopByButtons = getSharedPreferences(PrayerAlarmReceiver.PREFS_NAME, Context.MODE_PRIVATE)
            .getBoolean(KEY_STOP_BY_BUTTONS, true)
        if (!stopByButtons) {
            Log.w(TAG, "Volume/power buttons won't stop the Adhan (turned off in Settings)")
            return
        }

        // Register hardware buttons receiver. VOLUME_CHANGED_ACTION is a
        // protected system broadcast, so NOT_EXPORTED is both correct and
        // what Android 14+ asks for — an unflagged registration is what
        // trips SecurityException on API 34.
        val hardwareFilter = IntentFilter("android.media.VOLUME_CHANGED_ACTION")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(hardwareButtonReceiver, hardwareFilter, RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            registerReceiver(hardwareButtonReceiver, hardwareFilter)
        }

        // Power button. SCREEN_ON/OFF are protected system broadcasts that
        // are only ever delivered to receivers registered at runtime, so this
        // can't move to the manifest — and, like the volume one above,
        // NOT_EXPORTED still receives them.
        val screenFilter = IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_OFF)
            addAction(Intent.ACTION_SCREEN_ON)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(screenStateReceiver, screenFilter, RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            registerReceiver(screenStateReceiver, screenFilter)
        }
    }

    /**
     * Keeps the screen from timing out while the Adhan plays.
     *
     * Without it, a phone left on the table with the screen on would time out
     * thirty seconds in, and [screenStateReceiver] couldn't tell that apart
     * from a power-button press — the Adhan would stop on its own. The power
     * button still turns the screen off through any wake lock.
     *
     * Only taken while the screen is actually on: it is never used to wake a
     * dark screen (no ACQUIRE_CAUSES_WAKEUP).
     */
    private fun keepScreenOn() {
        if (screenWakeLock?.isHeld == true) return
        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        if (!pm.isInteractive) return
        try {
            // Deprecated, but still the only way a Service (which has no
            // window to set FLAG_KEEP_SCREEN_ON on) can hold the screen on.
            @Suppress("DEPRECATION")
            screenWakeLock = pm.newWakeLock(
                PowerManager.SCREEN_DIM_WAKE_LOCK,
                "Adhani:AdhanScreen"
            ).apply {
                setReferenceCounted(false)
                // Self-releasing, so a missed release can't pin the screen on.
                acquire(MAX_PLAYBACK_MS)
            }
        } catch (e: Exception) {
            Log.w(TAG, "Could not keep the screen on: ${e.message}")
        }
    }

    private fun releaseScreenWakeLock() {
        try {
            screenWakeLock?.takeIf { it.isHeld }?.release()
        } catch (e: Exception) {
            // Already released by its own timeout.
        }
        screenWakeLock = null
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val prayerName = intent?.getStringExtra("prayerName") ?: "الصلاة"
        val prayerTime = intent?.getStringExtra("prayerTime") ?: "حان وقت الصلاة"
        val soundName = intent?.getStringExtra("soundName") ?: "adhan1"

        currentPrayerName = prayerName
        currentPrayerTime = prayerTime

        Log.d(TAG, "Starting Adhan: $prayerName at $prayerTime, sound=$soundName")

        // Build notification with stop action FIRST (required before startForeground)
        val notification = AdhanNotification.build(this, prayerName, prayerTime)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(NOTIFICATION_ID, notification,
                    android.content.pm.ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
        } catch (e: Exception) {
            Log.e(TAG, "Failed to start foreground: ${e.message}")
            // Still try to play audio even if foreground fails
        }


        // Play Adhan on ALARM stream with audio focus
        val resId = AdhanPlayer.getSoundResId(this, soundName)
        AdhanPlayer.play(this, resId) {
            // Called when playback completes
            Log.d(TAG, "Adhan completed, stopping service")
            stopAdhanAndService()
        }

        isPlaying = true
        playbackStartedAt = System.currentTimeMillis()
        if (stopByButtons) keepScreenOn()
        handler.removeCallbacks(playbackTimeout)
        handler.postDelayed(playbackTimeout, MAX_PLAYBACK_MS)

        return START_NOT_STICKY
    }

    override fun onDestroy() {
        Log.d(TAG, "Service destroyed")
        isPlaying = false
        handler.removeCallbacks(playbackTimeout)
        AdhanPlayer.stop()
        releaseScreenWakeLock()
        try {
            unregisterReceiver(stopReceiver)
        } catch (e: Exception) {
            // Already unregistered
        }
        try {
            unregisterReceiver(hardwareButtonReceiver)
        } catch (e: Exception) {
            // Already unregistered
        }
        try {
            unregisterReceiver(screenStateReceiver)
        } catch (e: Exception) {
            // Already unregistered
        }
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun stopAdhanAndService() {
        isPlaying = false
        handler.removeCallbacks(playbackTimeout)
        AdhanPlayer.stop()
        releaseScreenWakeLock()
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

}