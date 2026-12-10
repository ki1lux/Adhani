package com.ki1lux.adhani

import com.batoulapps.adhan2.CalculationMethod
import com.batoulapps.adhan2.CalculationParameters
import com.batoulapps.adhan2.Coordinates
import com.batoulapps.adhan2.HighLatitudeRule
import com.batoulapps.adhan2.Madhab
import com.batoulapps.adhan2.PrayerAdjustments
import com.batoulapps.adhan2.PrayerTimes
import com.batoulapps.adhan2.data.DateComponents
import kotlinx.datetime.Instant
import kotlinx.datetime.TimeZone
import kotlinx.datetime.toLocalDateTime
import java.util.Calendar
import java.util.Date

/**
 * Computes prayer times natively, with no network of any kind.
 *
 * This is the Kotlin mirror of `lib/services/prayer_calculator.dart` and
 * **must be kept in step with it**: same method table, same offsets, same
 * high-latitude rule, same polar resolution. Both wrap ports of the same
 * Batoul Apps algorithm, and were measured agreeing to the minute on 99.944%
 * of 12,432 samples and to within one minute on 100% — see
 * `docs/offline-calculation-validation.md`.
 *
 * That agreement is what allowed `AladhanApiClient` and `PrayerMonthCache` to
 * be deleted. Dart and Kotlin no longer exchange prayer data at all: each
 * evaluates the same deterministic function of (coordinates, date, method),
 * so there is nothing left to keep in sync and no way for the two halves of
 * the app to silently diverge — the failure mode CLAUDE.md warns about, now
 * structurally impossible for prayer times.
 *
 * The `flutter.prayer_{id}_*` preferences still exist, but purely as a derived
 * scratchpad for AlarmManager, which needs concrete epoch instants. Any reader
 * can recompute them at will, so a stale or missing value repairs itself.
 */
object PrayerCalculator {

    /** Aladhan's method id, kept as the stored setting so installs carry over. */
    const val DEFAULT_METHOD = 19

    /**
     * Largest correction, either way, a user may set on a prayer — matches
     * `PrayerOffsets.max` in lib/services/prayer_offsets.dart.
     */
    const val MAX_USER_OFFSET = 30

    /**
     * Per-prayer minute offsets — the Algerian ministry's precaution minutes,
     * calibrated against its times for Batna. Must match `_offsets` in
     * lib/services/prayer_calculator.dart, which documents the calibration.
     */
    private val OFFSETS = PrayerAdjustments(
        fajr = 2, sunrise = 0, dhuhr = 1, asr = 1, maghrib = 4, isha = 1
    )

    data class Times(
        val fajr: Long,
        val sunrise: Long,
        val dhuhr: Long,
        val asr: Long,
        val maghrib: Long,
        val isha: Long
    ) {
        /** Epoch millis for prayer [id], using the app's 1..5 numbering. */
        fun millisForId(id: Int): Long = when (id) {
            1 -> fajr
            2 -> dhuhr
            3 -> asr
            4 -> maghrib
            else -> isha
        }
    }

    /**
     * Computes the day's times for [date] at [latitude]/[longitude].
     *
     * Returns null only if the underlying library refuses — which it does by
     * throwing inside the polar circles when the sun never reaches the
     * required angle. [PolarCircleResolution] is not available in adhan2, so
     * unlike the Dart side this cannot be resolved away; callers must handle
     * null rather than let it crash a foreground service or a widget update.
     *
     * [userOffsets] is the user's own correction per prayer, in minutes,
     * indexed 1..5 ([PrayerSchedule.userOffsets]); sunrise is never moved.
     * Every caller that arms, shows or reasons about a prayer must pass it,
     * as the Dart side does, or the two would disagree by exactly that much.
     */
    fun compute(
        latitude: Double,
        longitude: Double,
        date: Calendar = Calendar.getInstance(),
        method: Int = DEFAULT_METHOD,
        userOffsets: IntArray? = null
    ): Times? {
        val base = computeBase(latitude, longitude, date, method) ?: return null
        if (userOffsets == null) return base
        fun shift(time: Long, id: Int) = time + userOffsets.getOrElse(id) { 0 }
            .coerceIn(-MAX_USER_OFFSET, MAX_USER_OFFSET) * 60_000L
        return base.copy(
            fajr = shift(base.fajr, 1),
            dhuhr = shift(base.dhuhr, 2),
            asr = shift(base.asr, 3),
            maghrib = shift(base.maghrib, 4),
            isha = shift(base.isha, 5)
        )
    }

    private fun computeBase(
        latitude: Double,
        longitude: Double,
        date: Calendar,
        method: Int
    ): Times? {
        val spec = specFor(method)
        val coordinates = Coordinates(latitude, longitude)
        val components = DateComponents(
            date.get(Calendar.YEAR),
            date.get(Calendar.MONTH) + 1,
            date.get(Calendar.DAY_OF_MONTH)
        )

        return try {
            val times = resolvePolar(coordinates, components, parametersFor(method))
                ?: return null

            // Jafari and Tehran define Maghrib by a sun angle rather than by
            // sunset — about twenty minutes apart at mid latitudes — and
            // adhan2 exposes no maghribAngle. Rather than re-implement solar
            // geometry (and risk drifting from Dart), ask the same question in
            // the form the library does support: Isha *is* "the time the sun
            // reaches angle X after noon", so a throwaway calculation with
            // ishaAngle set to the Maghrib angle yields exactly that instant.
            val maghrib = spec.maghribAngle?.let { angle ->
                val viaAngle = resolvePolar(
                    coordinates,
                    components,
                    CalculationParameters(
                        fajrAngle = spec.fajrAngle,
                        ishaAngle = angle,
                        method = CalculationMethod.OTHER,
                        madhab = Madhab.SHAFI,
                        highLatitudeRule = HighLatitudeRule.TWILIGHT_ANGLE
                    )
                ) ?: return null
                // The throwaway calculation carries no adjustments, so the
                // app's own Maghrib offset and the method's correction are
                // added here instead.
                viaAngle.isha.toEpochMilliseconds() +
                    (OFFSETS.maghrib + spec.maghribAdjustment) * 60_000L
            } ?: times.maghrib.toEpochMilliseconds()

            Times(
                fajr = times.fajr.toEpochMilliseconds(),
                sunrise = times.sunrise.toEpochMilliseconds(),
                dhuhr = times.dhuhr.toEpochMilliseconds(),
                asr = times.asr.toEpochMilliseconds(),
                maghrib = maghrib,
                isha = times.isha.toEpochMilliseconds()
            )
        } catch (e: Exception) {
            // Polar day / polar night. Not an error worth crashing for.
            null
        }
    }

    /**
     * Computes a day that actually makes sense, even inside the polar circles.
     *
     * Where the sun never rises or never sets, twilight-based prayer times are
     * undefined, and the two libraries fail differently: `adhan2` throws while
     * `adhan_dart` returns a scrambled day. Neither is acceptable in a
     * foreground service or a widget.
     *
     * **Must stay identical to `_resolvePolar` in prayer_calculator.dart.**
     * The resolution is done here, by hand, precisely because the libraries
     * cannot be relied on to agree: adhan_dart's own `PolarCircleResolution`
     * is a no-op in 2.0.1 (all three settings return byte-identical output)
     * and adhan2 has no equivalent at all.
     *
     * The approach is *aqrab balad* ("nearest locality"): step the latitude
     * toward the equator until the sun behaves, and use the times from there.
     */
    private fun resolvePolar(
        coordinates: Coordinates,
        components: DateComponents,
        params: CalculationParameters
    ): PrayerTimes? {
        val direct = try {
            PrayerTimes(coordinates, components, params)
        } catch (e: Exception) {
            null
        }
        if (direct != null && isCoherent(direct)) return direct

        // 0.5 degrees is about 55km — fine enough that the substitute locality
        // is a plausible neighbour, coarse enough to converge quickly. Twenty
        // steps reaches from the pole to roughly the Arctic Circle.
        val sign = if (coordinates.latitude < 0) -1 else 1
        for (step in 1..20) {
            val adjusted = Coordinates(
                coordinates.latitude - sign * step * 0.5,
                coordinates.longitude
            )
            val candidate = try {
                PrayerTimes(adjusted, components, params)
            } catch (e: Exception) {
                continue
            }
            if (isCoherent(candidate)) return candidate
        }

        return direct
    }

    /**
     * A day is coherent when the prayers run forward in order.
     *
     * Ordering alone, deliberately: at 59°N in June, Fajr around 01:00 and
     * Isha around 23:30 are twenty-two hours apart and entirely correct, so
     * bounding the span would reject every valid substitute latitude.
     */
    private fun isCoherent(times: PrayerTimes): Boolean {
        val ordered = listOf(
            times.fajr, times.sunrise, times.dhuhr,
            times.asr, times.maghrib, times.isha
        ).map { it.toEpochMilliseconds() }

        for (i in 1 until ordered.size) {
            if (ordered[i] <= ordered[i - 1]) return false
        }
        return true
    }

    /**
     * Local "HH:mm" for an epoch instant, the format every pref stores.
     *
     * Always Western digits. `String.format` without a locale uses the
     * device's, and on Arabic locales that number in Arabic-Indic digits
     * (Saudi Arabia, Egypt…) it wrote "٠٦:١١" — into the widget, the
     * notification, and the prefs the Dart side reads back — while the app
     * itself shows "06:11" everywhere.
     */
    fun formatLocal(epochMillis: Long): String {
        val local = Instant.fromEpochMilliseconds(epochMillis)
            .toLocalDateTime(TimeZone.currentSystemDefault())
        return String.format(java.util.Locale.US, "%02d:%02d", local.hour, local.minute)
    }

    /**
     * The Hijri date in effect right now, which turns over at **Maghrib**.
     *
     * The Islamic day begins at sunset, so from Maghrib onward the date is the
     * next Gregorian day's. That keeps the displayed date in step with the
     * prayer schedule: Maghrib and Isha of a given evening belong to the
     * Islamic day that has just begun, not the one that just ended.
     */
    fun hijriNow(
        latitude: Double,
        longitude: Double,
        method: Int = DEFAULT_METHOD,
        now: Calendar = Calendar.getInstance()
    ): String {
        val today = compute(latitude, longitude, now, method)
        val target = (now.clone() as Calendar)
        if (today != null && now.timeInMillis >= today.maghrib) {
            target.add(Calendar.DAY_OF_YEAR, 1)
        }
        return HijriFormatter.format(target.time)
    }

    fun parametersFor(method: Int): CalculationParameters {
        val spec = specFor(method)
        return CalculationParameters(
            fajrAngle = spec.fajrAngle,
            ishaAngle = spec.ishaAngle,
            ishaInterval = spec.ishaInterval,
            // Moonsighting is not an angle — the library special-cases this
            // enum to run its seasonal Fajr/Isha algorithm. adhan_dart has the
            // same value, so the two engines stay in step.
            method = if (spec.moonsighting) {
                CalculationMethod.MOON_SIGHTING_COMMITTEE
            } else {
                CalculationMethod.OTHER
            },
            madhab = Madhab.SHAFI,
            highLatitudeRule = HighLatitudeRule.TWILIGHT_ANGLE,
            prayerAdjustments = OFFSETS,
            // Each authority's own published corrections — Diyanet's +7 on
            // Maghrib, Morocco's +5 on Dhuhr. Part of the method's definition,
            // not a preference; omitting them put those methods out by up to
            // seven minutes. Held here rather than taken from adhan2's presets
            // because it has none for Morocco, Portugal, Tehran or Jafari, and
            // the two engines must agree.
            methodAdjustments = spec.adjustments
        )
    }

    private fun specFor(method: Int): MethodSpec = METHODS[method] ?: METHODS[DEFAULT_METHOD]!!

    private data class MethodSpec(
        val fajrAngle: Double,
        val ishaAngle: Double,
        val ishaInterval: Int = 0,
        val maghribAngle: Double? = null,
        val adjustments: PrayerAdjustments = PrayerAdjustments(),
        val moonsighting: Boolean = false
    ) {
        val maghribAdjustment: Int get() = adjustments.maghrib
    }

    /**
     * Fajr/Isha parameters per Aladhan method id, plus each authority's own
     * published corrections. **Must match `_methods` in prayer_calculator.dart.**
     * Every entry is verified against a recorded Aladhan fixture by
     * `test/method_coverage_test.dart` and `MethodParityTest.kt`.
     */
    private val METHODS: Map<Int, MethodSpec> = mapOf(
        0 to MethodSpec(16.0, 14.0, maghribAngle = 4.0), // Jafari
        1 to MethodSpec(18.0, 18.0), // Karachi
        2 to MethodSpec(15.0, 15.0), // ISNA
        3 to MethodSpec(18.0, 17.0), // Muslim World League
        4 to MethodSpec(18.5, 0.0, ishaInterval = 90), // Umm Al-Qura
        5 to MethodSpec(19.5, 17.5), // Egypt
        7 to MethodSpec(17.7, 14.0, maghribAngle = 4.5), // Tehran
        8 to MethodSpec(19.5, 0.0, ishaInterval = 90), // Gulf Region
        9 to MethodSpec(18.0, 17.5), // Kuwait
        10 to MethodSpec(18.0, 0.0, ishaInterval = 90), // Qatar
        11 to MethodSpec(20.0, 18.0, adjustments = PrayerAdjustments(dhuhr = 1)), // Singapore
        12 to MethodSpec(12.0, 12.0), // France (UOIF)
        13 to MethodSpec(
            18.0, 17.0,
            adjustments = PrayerAdjustments(sunrise = -7, dhuhr = 5, asr = 4, maghrib = 7)
        ), // Turkey (Diyanet)
        14 to MethodSpec(16.0, 15.0), // Russia
        15 to MethodSpec(18.0, 18.0, moonsighting = true), // Moonsighting Committee
        16 to MethodSpec(
            18.2, 18.2,
            adjustments = PrayerAdjustments(sunrise = -3, dhuhr = 3, maghrib = 3)
        ), // Dubai
        17 to MethodSpec(20.0, 18.0), // Malaysia (JAKIM)
        18 to MethodSpec(18.0, 18.0), // Tunisia
        19 to MethodSpec(18.0, 17.0), // Algeria — the default
        20 to MethodSpec(20.0, 18.0), // Indonesia (KEMENAG)
        21 to MethodSpec(
            19.0, 17.0,
            adjustments = PrayerAdjustments(sunrise = -3, dhuhr = 5, maghrib = 5)
        ), // Morocco
        22 to MethodSpec(
            18.0, 0.0, ishaInterval = 77,
            adjustments = PrayerAdjustments(dhuhr = 5, maghrib = 3, isha = 3)
        ), // Portugal
        23 to MethodSpec(18.0, 18.0, adjustments = PrayerAdjustments(maghrib = 5)) // Jordan
    )
}

/**
 * Renders a Gregorian date as the Hijri string the UI has always shown:
 * `"<day> <arabic month name> <year>"`.
 *
 * Uses `java.time`'s Umm al-Qura chronology, which reproduced the Aladhan
 * values this app used to display on 365 of 365 days — so nobody's calendar
 * shifted. Available at minSdk 24 because the module enables
 * `coreLibraryDesugaring`; no new dependency.
 *
 * The chronology returns numbers, so the Arabic names ship with the app. They
 * must match `PrayerCalculator._arabicMonths` on the Dart side exactly.
 */
object HijriFormatter {

    private val ARABIC_MONTHS = listOf(
        "مُحَرَّم", "صَفَر", "رَبيع الأوّل", "رَبيع الثاني",
        "جُمادى الأولى", "جُمادى الآخرة", "رَجَب", "شَعْبان",
        "رَمَضان", "شَوّال", "ذُو القَعْدة", "ذُو الحِجّة"
    )

    fun format(date: Date): String {
        return try {
            val calendar = Calendar.getInstance().apply { time = date }
            val local = java.time.LocalDate.of(
                calendar.get(Calendar.YEAR),
                calendar.get(Calendar.MONTH) + 1,
                calendar.get(Calendar.DAY_OF_MONTH)
            )
            val hijri = java.time.chrono.HijrahDate.from(local)
            val day = hijri.get(java.time.temporal.ChronoField.DAY_OF_MONTH)
            val month = hijri.get(java.time.temporal.ChronoField.MONTH_OF_YEAR)
            val year = hijri.get(java.time.temporal.ChronoField.YEAR)
            "$day ${ARABIC_MONTHS[(month - 1).coerceIn(0, 11)]} $year"
        } catch (e: Exception) {
            ""
        }
    }
}
