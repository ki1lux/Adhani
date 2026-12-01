package com.ki1lux.adhani

import android.content.Context
import android.util.Log
import androidx.work.*
import java.util.Calendar
import java.util.concurrent.TimeUnit

/**
 * Daily job that re-derives the prayer schedule and re-arms everything.
 *
 * Runs at ~00:05 every day. It performs **no network access at all**:
 * [PrayerSchedule.write] computes the day's times from stored coordinates via
 * [PrayerCalculator], so this succeeds on a device that has never had a
 * connection and on one that has been in a tunnel for a month.
 *
 * The previous version fetched from the Aladhan API and treated cached data as
 * a failure path — a path that was unreachable anyway, because the job
 * declared `NetworkType.CONNECTED` and therefore simply never ran offline. The
 * result was that adhan alarms went silent from the second offline day. There
 * is no fetch and no constraint now, so there is nothing left to be offline
 * *from*.
 *
 * Strictly speaking this job is now belt-and-braces: [PrayerAlarmReceiver]
 * re-arms after every prayer, so the schedule perpetuates itself without it.
 * It is kept because it also repairs a device whose alarms were dropped
 * entirely — by a force-stop, or by the system under memory pressure.
 */
class PrayerUpdateWorker(
    appContext: Context,
    params: WorkerParameters
) : CoroutineWorker(appContext, params) {

    companion object {
        private const val TAG = "PrayerUpdateWorker"
        private const val UNIQUE_WORK_NAME = "daily_prayer_update"

        /**
         * Enqueue the daily periodic worker.
         *
         * Deliberately unconstrained: requiring a network meant the job never
         * ran on the device that most needed its alarms re-armed. Nothing here
         * touches the network any more, so a constraint would be pure harm.
         *
         * `ExistingPeriodicWorkPolicy.UPDATE`, not `KEEP` — with KEEP, changes
         * here would never reach anyone who already has the app installed.
         */
        fun enqueue(context: Context) {
            val delay = calculateDelayUntilMidnight()

            val request = PeriodicWorkRequestBuilder<PrayerUpdateWorker>(24, TimeUnit.HOURS)
                .setInitialDelay(delay, TimeUnit.MILLISECONDS)
                .addTag(UNIQUE_WORK_NAME)
                .build()

            WorkManager.getInstance(context).enqueueUniquePeriodicWork(
                UNIQUE_WORK_NAME,
                ExistingPeriodicWorkPolicy.UPDATE,
                request
            )

            Log.d(TAG, "📅 Daily prayer worker enqueued (delay=${delay / 1000}s)")
        }

        /**
         * Milliseconds until the *next* 00:05 — today's if it hasn't happened
         * yet, otherwise tomorrow's. This used to target tomorrow
         * unconditionally, so a first run at 00:03 waited nearly 24 hours
         * instead of two minutes.
         */
        private fun calculateDelayUntilMidnight(): Long {
            val now = Calendar.getInstance()
            val midnight = Calendar.getInstance().apply {
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 5)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
            }
            if (midnight.timeInMillis <= now.timeInMillis) {
                midnight.add(Calendar.DAY_OF_YEAR, 1)
            }
            return midnight.timeInMillis - now.timeInMillis
        }
    }

    override suspend fun doWork(): Result {
        Log.d(TAG, "🔄 Worker started")

        val prefs = PrayerSchedule.prefs(applicationContext)
        val written = PrayerSchedule.write(
            applicationContext,
            PrayerSchedule.reportingDay(prefs)
        )

        if (!written) {
            // Either no coordinates yet, or a polar latitude where the times
            // are undefined. Re-arm from whatever is already stored so the app
            // keeps working, and try again tomorrow — retrying sooner would
            // not change the answer.
            Log.w(TAG, "No schedule written; re-arming from existing preferences")
        }

        AlarmSchedulerHelper.rescheduleAllFromPrefs(applicationContext)
        PrayerCountdownService.startIfNeeded(applicationContext)

        val intent = android.content.Intent("com.ki1lux.adhani.ACTION_PRAYER_UPDATED")
        intent.setPackage(applicationContext.packageName)
        applicationContext.sendBroadcast(intent)

        Log.d(TAG, "✅ Prayer schedule recomputed and alarms rescheduled")
        // Always a success: there is no transient failure to retry, because
        // there is nothing to fail.
        return Result.success()
    }
}
