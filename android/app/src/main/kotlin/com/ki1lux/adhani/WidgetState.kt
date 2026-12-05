package com.ki1lux.adhani

/**
 * What the home-screen widget shows at a given instant, worked out from the
 * prayer times alone — no Android types, so it is unit-testable.
 *
 * The rules are the app's own, so the widget can never disagree with the
 * screen next to it:
 *  - For 30 minutes after an Adhan (15 after Maghrib) the widget is in that
 *    prayer's Iqamah window and counts *up* from the Adhan, as
 *    `CountdownTimer.dart` and the countdown notification do.
 *  - Otherwise it counts down to the next Adhan.
 *  - From Isha + 35 minutes the day shown is tomorrow's — the same rollover
 *    as `prayer_times_provider.dart`.
 */
object WidgetState {

    enum class Phase {
        /** Counting down to [Snapshot.adhanMillis]. */
        TO_ADHAN,

        /** Counting up from [Snapshot.adhanMillis], inside its Iqamah window. */
        SINCE_ADHAN,
    }

    class Snapshot(
        /** 1..5 — the prayer the heading is about. */
        val prayerId: Int,
        val phase: Phase,
        /** The Adhan being counted down to, or — in [Phase.SINCE_ADHAN] — the one just past. */
        val adhanMillis: Long,
        /** Whose times the day strip shows: 0 = today's, 1 = tomorrow's. */
        val dayOffset: Int,
        /** The shown day's prayers that are already past, indexed 1..5 (0 unused). */
        val passed: BooleanArray,
        /** The next instant at which any of the above changes. */
        val nextChangeMillis: Long,
    )

    const val IQAMA_MINUTES = 30L
    const val MAGHRIB_IQAMA_MINUTES = 15L

    /** Matches prayer_times_provider.dart: the schedule rolls over at Isha + 35m. */
    const val ROLLOVER_AFTER_ISHA_MINUTES = 35L

    private const val MINUTE = 60_000L
    private const val FAJR = 1
    private const val MAGHRIB = 4
    private const val ISHA = 5

    fun iqamaWindowMillis(prayerId: Int): Long =
        (if (prayerId == MAGHRIB) MAGHRIB_IQAMA_MINUTES else IQAMA_MINUTES) * MINUTE

    /**
     * The widget's state at [now].
     *
     * [yesterday], [today] and [tomorrow] are Adhan instants in epoch millis,
     * indexed by prayer id 1..5 (index 0 unused). Yesterday's matter only for
     * an Isha late enough that its Iqamah window runs past midnight.
     */
    fun at(now: Long, yesterday: LongArray, today: LongArray, tomorrow: LongArray): Snapshot {
        require(yesterday.size == 6 && today.size == 6 && tomorrow.size == 6) {
            "prayer times are indexed 1..5"
        }

        val rollover = today[ISHA] + ROLLOVER_AFTER_ISHA_MINUTES * MINUTE
        val dayOffset = if (now >= rollover) 1 else 0
        val shown = if (dayOffset == 1) tomorrow else today
        val passed = BooleanArray(6) { id -> id in 1..5 && shown[id] <= now }

        // Inside an Iqamah window? Candidates in time order, so if two windows
        // ever overlapped the later Adhan wins.
        var iqamaId = -1
        var iqamaAdhan = 0L
        val candidates = listOf(ISHA to yesterday[ISHA]) + (1..5).map { it to today[it] }
        for ((id, adhan) in candidates) {
            if (adhan <= now && now < adhan + iqamaWindowMillis(id)) {
                iqamaId = id
                iqamaAdhan = adhan
            }
        }
        if (iqamaId != -1) {
            return Snapshot(
                prayerId = iqamaId,
                phase = Phase.SINCE_ADHAN,
                adhanMillis = iqamaAdhan,
                dayOffset = dayOffset,
                passed = passed,
                nextChangeMillis = iqamaAdhan + iqamaWindowMillis(iqamaId),
            )
        }

        // Counting down: the first of today's Adhans still ahead, else
        // tomorrow's Fajr.
        var nextId = FAJR
        var nextAdhan = tomorrow[FAJR]
        for (id in 1..5) {
            if (today[id] > now) {
                nextId = id
                nextAdhan = today[id]
                break
            }
        }
        // Between the end of Isha's window and the rollover nothing but the
        // day shown changes, so the rollover is the next thing to wake for.
        val nextChange = if (now < rollover) minOf(nextAdhan, rollover) else nextAdhan
        return Snapshot(
            prayerId = nextId,
            phase = Phase.TO_ADHAN,
            adhanMillis = nextAdhan,
            dayOffset = dayOffset,
            passed = passed,
            nextChangeMillis = nextChange,
        )
    }
}
