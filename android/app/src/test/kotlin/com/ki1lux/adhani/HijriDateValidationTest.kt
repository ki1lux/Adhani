package com.ki1lux.adhani

import com.google.gson.Gson
import com.google.gson.JsonObject
import org.junit.Assert.assertTrue
import org.junit.BeforeClass
import org.junit.Test
import java.io.File
import java.time.LocalDate
import java.time.chrono.HijrahChronology
import java.time.chrono.HijrahDate
import java.time.temporal.ChronoField

/**
 * Measures the *other* dependency on the Aladhan API: the Hijri date.
 *
 * No prayer-time library supplies one. `adhan_dart` and `adhan2` both compute
 * times only, so removing the API removes the Hijri date with it — and the
 * date is displayed on the home screen, in the countdown notification and on
 * the home screen widget.
 *
 * The app builds the string in exactly two places, both from the API's
 * `data.date.hijri` field:
 *   - `lib/services/prayer_times_api_service.dart` (lines 46-47, 145-147)
 *   - `android/.../AladhanApiClient.kt` (lines 71-75, 152-155)
 * Everything downstream just propagates that string.
 *
 * The candidate replacement on Android is [HijrahDate], which is part of
 * `java.time` and therefore already available: the project enables
 * `coreLibraryDesugaring` with `desugar_jdk_libs`, so it works down to the
 * declared minSdk of 24 without a new dependency. Java's default Hijrah
 * chronology is Umm al-Qura.
 *
 * The question this answers is narrow and factual: **does Umm al-Qura agree
 * with what Aladhan currently shows users?** A calendar that is off by a day
 * is far more visible than a prayer time that is off by a minute.
 */
class HijriDateValidationTest {

    companion object {
        private lateinit var fixture: JsonObject

        /**
         * The Arabic month names the app currently renders, taken from
         * Aladhan's `month.ar`. Any offline implementation has to ship these
         * itself — `HijrahDate` gives numbers, not localised names.
         */
        private val ARABIC_MONTHS = listOf(
            "مُحَرَّم", "صَفَر", "رَبيع الأوّل", "رَبيع الثاني",
            "جُمادى الأولى", "جُمادى الآخرة", "رَجَب", "شَعْبان",
            "رَمَضان", "شَوّال", "ذُو القَعْدة", "ذُو الحِجّة"
        )

        @BeforeClass
        @JvmStatic
        fun loadFixture() {
            var dir: File? = File(System.getProperty("user.dir") ?: ".").absoluteFile
            var found: File? = null
            while (dir != null && found == null) {
                val candidate = File(dir, "test/fixtures/aladhan_reference.json")
                if (candidate.exists()) found = candidate
                dir = dir.parentFile
            }
            require(found != null) { "Could not locate test/fixtures/aladhan_reference.json" }
            fixture = Gson().fromJson(found.readText(), JsonObject::class.java)
        }
    }

    private data class HijriRow(
        val gregorian: String,
        val referenceDay: Int,
        val referenceMonth: Int,
        val referenceYear: Int,
        val computedDay: Int,
        val computedMonth: Int,
        val computedYear: Int
    ) {
        val exact: Boolean
            get() = referenceDay == computedDay &&
                referenceMonth == computedMonth &&
                referenceYear == computedYear

        /** Whole-day offset between the two calendars, via absolute day count. */
        fun dayOffset(): Int {
            val ref = HijrahChronology.INSTANCE.date(referenceYear, referenceMonth, referenceDay)
            val computed =
                HijrahChronology.INSTANCE.date(computedYear, computedMonth, computedDay)
            return (computed.toEpochDay() - ref.toEpochDay()).toInt()
        }
    }

    private fun rows(): List<HijriRow> {
        // The Hijri conversion is calendrical, not astronomical, so Aladhan
        // returns the same value for every location. Verified separately
        // below; one city is therefore enough here.
        val city = fixture.getAsJsonArray("cities")
            .map { it.asJsonObject }
            .first { it.get("name").asString == "Algiers" }

        return city.getAsJsonArray("days").mapNotNull { element ->
            val day = element.asJsonObject
            val gregorian = day.get("date").asString
            val (y, m, d) = gregorian.split("-").map { it.toInt() }

            val hijrah = HijrahDate.from(LocalDate.of(y, m, d))

            HijriRow(
                gregorian = gregorian,
                referenceDay = day.get("hijriDay").asString.toInt(),
                referenceMonth = day.get("hijriMonth").asString.toInt(),
                referenceYear = day.get("hijriYear").asString.toInt(),
                computedDay = hijrah.get(ChronoField.DAY_OF_MONTH),
                computedMonth = hijrah.get(ChronoField.MONTH_OF_YEAR),
                computedYear = hijrah.get(ChronoField.YEAR)
            )
        }
    }

    @Test
    fun `report Umm al-Qura agreement with the Aladhan Hijri date`() {
        val all = rows()
        assertTrue("no Hijri rows in fixture", all.isNotEmpty())

        val exact = all.count { it.exact }
        val offsets = all.filter { !it.exact }.groupingBy { it.dayOffset() }.eachCount()

        val b = StringBuilder()
        b.appendLine()
        b.appendLine("=".repeat(78))
        b.appendLine("HIJRI DATE — java.time HijrahDate (Umm al-Qura) vs Aladhan")
        b.appendLine("=".repeat(78))
        b.appendLine("Days compared : ${all.size}")
        b.appendLine("Exact match   : $exact (${"%.1f".format(100.0 * exact / all.size)}%)")
        b.appendLine("Mismatched    : ${all.size - exact}")
        b.appendLine()
        b.appendLine("OFFSET DISTRIBUTION (computed − reference, in days)")
        b.appendLine("-".repeat(78))
        offsets.toSortedMap().forEach { (offset, count) ->
            b.appendLine("  ${if (offset > 0) "+$offset" else "$offset"} day(s): $count")
        }

        val sample = all.filter { !it.exact }.take(8)
        if (sample.isNotEmpty()) {
            b.appendLine()
            b.appendLine("SAMPLE MISMATCHES")
            b.appendLine("-".repeat(78))
            sample.forEach {
                b.appendLine(
                    "  ${it.gregorian}  aladhan=${it.referenceDay}/${it.referenceMonth}/${it.referenceYear}" +
                        "  hijrah=${it.computedDay}/${it.computedMonth}/${it.computedYear}" +
                        "  (${it.dayOffset()}d)"
                )
            }
        }

        b.appendLine()
        b.appendLine("Month names must be supplied locally either way; HijrahDate")
        b.appendLine("returns numbers, not the Arabic names the UI renders today.")
        b.appendLine("Example rendering: ${ARABIC_MONTHS[0]} .. ${ARABIC_MONTHS[11]}")
        b.appendLine("=".repeat(78))
        println(b)

        val out = File(
            File(System.getProperty("user.dir")).let { dir ->
                var d: File? = dir.absoluteFile
                while (d != null && !File(d, "pubspec.yaml").exists()) d = d.parentFile
                d ?: dir
            },
            "build/validation/hijri_results.json"
        )
        out.parentFile?.mkdirs()
        out.writeText(
            Gson().toJson(
                mapOf(
                    "engine" to "java.time.HijrahDate (Umm al-Qura)",
                    "daysCompared" to all.size,
                    "exactMatches" to exact,
                    "pctExact" to 100.0 * exact / all.size,
                    "offsetDistribution" to offsets.mapKeys { it.key.toString() },
                    "sampleMismatches" to sample.map {
                        mapOf(
                            "gregorian" to it.gregorian,
                            "aladhan" to "${it.referenceDay}/${it.referenceMonth}/${it.referenceYear}",
                            "hijrah" to "${it.computedDay}/${it.computedMonth}/${it.computedYear}",
                            "offsetDays" to it.dayOffset()
                        )
                    }
                )
            )
        )
    }

    /**
     * If the Hijri date varied by location, an offline implementation would
     * need location-aware conversion rather than a plain calendar lookup.
     * It does not — worth establishing rather than assuming.
     */
    @Test
    fun `Aladhan's Hijri date is the same for every location`() {
        val cities = fixture.getAsJsonArray("cities").map { it.asJsonObject }
        val byDate = mutableMapOf<String, MutableSet<String>>()

        for (city in cities) {
            for (element in city.getAsJsonArray("days")) {
                val day = element.asJsonObject
                byDate.getOrPut(day.get("date").asString) { mutableSetOf() }
                    .add(day.get("hijri").asString)
            }
        }

        val varying = byDate.filterValues { it.size > 1 }
        assertTrue(
            "Hijri date varies by location on ${varying.size} dates, e.g. " +
                varying.entries.take(3).joinToString { "${it.key}=${it.value}" },
            varying.isEmpty()
        )
    }
}
