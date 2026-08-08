package com.ki1lux.adhani

import com.batoulapps.adhan2.CalculationMethod
import com.batoulapps.adhan2.CalculationParameters
import com.batoulapps.adhan2.Coordinates
import com.batoulapps.adhan2.HighLatitudeRule
import com.batoulapps.adhan2.Madhab
import com.batoulapps.adhan2.PrayerAdjustments
import com.batoulapps.adhan2.PrayerTimes
import com.batoulapps.adhan2.data.DateComponents
import com.google.gson.Gson
import com.google.gson.JsonObject
import kotlinx.datetime.Instant
import kotlinx.datetime.TimeZone
import kotlinx.datetime.toLocalDateTime
import org.junit.Assert.assertTrue
import org.junit.BeforeClass
import org.junit.Test
import java.io.File

/**
 * The Kotlin half of the offline-calculation validation.
 *
 * Mirrors `test/offline_calculation_validation_test.dart` exactly: same frozen
 * Aladhan fixture, same parameters (read from that fixture, not hardcoded
 * here), same offsets, same statistics. Two questions are being answered:
 *
 *  1. Does `adhan2` match what the production app currently shows users?
 *  2. Does `adhan2` match `adhan_dart`?
 *
 * The second matters as much as the first. The native side computes prayer
 * times independently of Dart — that is the whole reason the shared
 * SharedPreferences contract in CLAUDE.md exists, and the reason it is
 * fragile. If both languages compute the *same deterministic function*, that
 * entire class of divergence disappears along with the shared cache. If they
 * don't, going offline would replace one synchronisation problem with a worse
 * one.
 *
 * Run:
 * ```
 * ./gradlew -p android :app:testDebugUnitTest --tests '*OfflineCalculationValidationTest*'
 * ```
 *
 * This is a measurement harness, not a unit test of app behaviour. It touches
 * no production code and nothing here ships.
 */
class OfflineCalculationValidationTest {

    companion object {
        /** Above this, twilight definitions stop being well posed. */
        private const val POLAR_LATITUDE = 60.0

        private val PRAYERS = listOf("fajr", "sunrise", "dhuhr", "asr", "maghrib", "isha")

        private lateinit var repoRoot: File
        private lateinit var fixture: JsonObject

        @BeforeClass
        @JvmStatic
        fun loadFixture() {
            repoRoot = findRepoRoot()
            val file = File(repoRoot, "test/fixtures/aladhan_reference.json")
            require(file.exists()) {
                "Missing ${file.path}. Run: dart run tool/record_aladhan_fixtures.dart"
            }
            fixture = Gson().fromJson(file.readText(), JsonObject::class.java)
        }

        /**
         * Gradle's working directory for unit tests is the module directory,
         * but that is a convention rather than a guarantee, so walk up to the
         * directory that actually holds the fixture.
         */
        private fun findRepoRoot(): File {
            var dir: File? = File(System.getProperty("user.dir") ?: ".").absoluteFile
            while (dir != null) {
                if (File(dir, "test/fixtures/aladhan_reference.json").exists()) return dir
                if (File(dir, "pubspec.yaml").exists()) return dir
                dir = dir.parentFile
            }
            error("Could not locate the repository root from ${System.getProperty("user.dir")}")
        }
    }

    private data class Comparison(
        val city: String,
        val latitude: Double,
        val date: String,
        val prayer: String,
        val referenceMinutes: Int?,
        val computedMinutes: Int?,
        val degenerateReference: Boolean
    ) {
        val isPolar: Boolean get() = kotlin.math.abs(latitude) >= POLAR_LATITUDE

        val isUsable: Boolean
            get() = referenceMinutes != null && computedMinutes != null && !degenerateReference

        /** Signed minutes, wrapped so 23:59 vs 00:01 reads as +2, not −1438. */
        val diff: Int?
            get() {
                if (!isUsable) return null
                var d = computedMinutes!! - referenceMinutes!!
                if (d > 720) d -= 1440
                if (d < -720) d += 1440
                return d
            }

        val absDiff: Int? get() = diff?.let { kotlin.math.abs(it) }
    }

    /** Days where adhan2 refused to compute at all, collected for the report. */
    private val computeFailures = mutableListOf<String>()

    private fun compute(): List<Comparison> {
        computeFailures.clear()
        val spec = fixture.getAsJsonObject("spec")
        val offsetsJson = spec.getAsJsonObject("offsets")
        val offsets = PRAYERS.associateWith { offsetsJson.get(it).asInt }

        val results = mutableListOf<Comparison>()

        for (cityElement in fixture.getAsJsonArray("cities")) {
            val city = cityElement.asJsonObject
            val name = city.get("name").asString
            val latitude = city.get("lat").asDouble
            val zone = TimeZone.of(city.get("tz").asString)
            val coordinates = Coordinates(latitude, city.get("lng").asDouble)

            // adhan2 has no ALGERIAN preset; OTHER with explicit angles is
            // exactly what adhan_dart's algerian() expands to (18°/17°),
            // which is in turn exactly Aladhan's method 19.
            val params = CalculationParameters(
                fajrAngle = spec.get("fajrAngle").asDouble,
                ishaAngle = spec.get("ishaAngle").asDouble,
                method = CalculationMethod.OTHER,
                madhab = Madhab.SHAFI,
                // Aladhan reports latitudeAdjustmentMethod = ANGLE_BASED.
                highLatitudeRule = HighLatitudeRule.TWILIGHT_ANGLE,
                prayerAdjustments = PrayerAdjustments(
                    fajr = offsets.getValue("fajr"),
                    sunrise = offsets.getValue("sunrise"),
                    dhuhr = offsets.getValue("dhuhr"),
                    asr = offsets.getValue("asr"),
                    maghrib = offsets.getValue("maghrib"),
                    isha = offsets.getValue("isha")
                )
            )

            for (dayElement in city.getAsJsonArray("days")) {
                val day = dayElement.asJsonObject
                val date = day.get("date").asString
                val (y, m, d) = date.split("-").map { it.toInt() }

                // adhan2 THROWS IllegalStateException when the sun never
                // reaches the required angle, rather than returning a
                // degenerate value the way adhan_dart does. That is arguably
                // the better behaviour, but it is a hard constraint on any
                // production use: the countdown service and the widget would
                // crash inside the Arctic Circle if this were not handled.
                // Recorded as data rather than allowed to abort the run.
                val times = try {
                    PrayerTimes(coordinates, DateComponents(y, m, d), params)
                } catch (e: Exception) {
                    computeFailures.add("$name $date: ${e::class.simpleName}")
                    null
                }

                val computed = mapOf(
                    "fajr" to times?.fajr,
                    "sunrise" to times?.sunrise,
                    "dhuhr" to times?.dhuhr,
                    "asr" to times?.asr,
                    "maghrib" to times?.maghrib,
                    "isha" to times?.isha
                )

                val degenerate = isDegenerate(day)

                for (prayer in PRAYERS) {
                    results.add(
                        Comparison(
                            city = name,
                            latitude = latitude,
                            date = date,
                            prayer = prayer,
                            referenceMinutes = referenceMinutes(
                                day.get(prayer).asString, offsets.getValue(prayer)
                            ),
                            computedMinutes = localMinutes(computed[prayer], zone),
                            degenerateReference = degenerate
                        )
                    )
                }
            }
        }
        return results
    }

    /**
     * Aladhan emits one identical instant for several prayers when the sun
     * never reaches the required angle. Those rows measure the reference
     * breaking down, not the library's accuracy, so they are excluded.
     */
    private fun isDegenerate(day: JsonObject): Boolean {
        val values = PRAYERS.map { day.get(it).asString.substringBefore(' ') }
        return values.toSet().size < values.size - 1
    }

    private fun referenceMinutes(raw: String, offset: Int): Int? {
        val parts = raw.substringBefore(' ').split(":")
        if (parts.size != 2) return null
        val h = parts[0].toIntOrNull() ?: return null
        val m = parts[1].toIntOrNull() ?: return null
        return (h * 60 + m + offset).mod(24 * 60)
    }

    private fun localMinutes(instant: Instant?, zone: TimeZone): Int? {
        if (instant == null) return null
        return try {
            val local = instant.toLocalDateTime(zone)
            local.hour * 60 + local.minute
        } catch (e: Exception) {
            null
        }
    }

    @Test
    fun `compare adhan2 against the recorded Aladhan reference`() {
        val all = compute()
        assertTrue("fixture produced no comparisons", all.isNotEmpty())

        val nonPolar = all.filter { !it.isPolar }
        val report = StringBuilder()

        report.appendLine()
        report.appendLine("=".repeat(78))
        report.appendLine("OFFLINE PRAYER CALCULATION — adhan2 (Kotlin) vs Aladhan reference")
        report.appendLine("=".repeat(78))
        report.appendLine("Samples:   ${all.size} individual prayer times")
        report.appendLine("Offsets:   applied to BOTH sides (user-visible comparison)")

        report.appendLine()
        report.appendLine("NON-POLAR CITIES")
        report.appendLine("-".repeat(78))
        report.appendLine(tableHeader())
        report.appendLine(tableRow("ALL", nonPolar))

        report.appendLine()
        report.appendLine("PER PRAYER (non-polar)")
        report.appendLine("-".repeat(78))
        report.appendLine(tableHeader())
        for (prayer in PRAYERS) {
            report.appendLine(tableRow(prayer, nonPolar.filter { it.prayer == prayer }))
        }

        report.appendLine()
        report.appendLine("PER CITY")
        report.appendLine("-".repeat(78))
        report.appendLine(tableHeader())
        for (city in all.map { it.city }.distinct()) {
            report.appendLine(tableRow(city, all.filter { it.city == city }))
        }

        val primary = all.filter { it.city == "Algiers" || it.city == "Batna" }
        report.appendLine()
        report.appendLine("PRIMARY AUDIENCE (Algiers + Batna)")
        report.appendLine("-".repeat(78))
        report.appendLine(tableHeader())
        report.appendLine(tableRow("ALL", primary))
        for (prayer in PRAYERS) {
            report.appendLine(tableRow(prayer, primary.filter { it.prayer == prayer }))
        }

        report.appendLine()
        report.appendLine("ADHAN2 COMPUTATION FAILURES (threw instead of returning a time)")
        report.appendLine("-".repeat(78))
        report.appendLine("  ${computeFailures.size} of ${all.size / PRAYERS.size} days")
        computeFailures.take(5).forEach { report.appendLine("    $it") }

        report.appendLine()
        report.appendLine("=".repeat(78))
        println(report)

        writeResults(all, nonPolar, primary)
    }

    /**
     * Thresholds mirror the Dart harness so a regression in either language
     * is caught by both. Set from measured values, with headroom.
     */
    @Test
    fun `primary audience agreement does not regress`() {
        val primary = compute()
            .filter { it.isUsable && (it.city == "Algiers" || it.city == "Batna") }
        assertTrue("no usable Algerian comparisons", primary.isNotEmpty())

        val withinOne = primary.count { it.absDiff!! <= 1 }.toDouble() / primary.size
        val withinTwo = primary.count { it.absDiff!! <= 2 }.toDouble() / primary.size
        val max = primary.maxOf { it.absDiff!! }

        assertTrue(
            "≥95% of Algerian times within ±1 minute, got ${pct(withinOne)}",
            withinOne >= 0.95
        )
        assertTrue(
            "every Algerian time within ±2 minutes, got ${pct(withinTwo)}",
            withinTwo == 1.0
        )
        assertTrue("max Algerian deviation must be ≤2 minutes, got ${max}m", max <= 2)
    }

    @Test
    fun `Fajr Dhuhr Maghrib Isha and Sunrise agree within a minute outside the polar region`() {
        val strict = setOf("fajr", "dhuhr", "maghrib", "isha", "sunrise")
        val rows = compute().filter { it.isUsable && !it.isPolar && it.prayer in strict }
        assertTrue(rows.isNotEmpty())

        val max = rows.maxOf { it.absDiff!! }
        assertTrue("expected ≤1 minute across all non-polar cities, got ${max}m", max <= 1)
    }

    private fun writeResults(
        all: List<Comparison>,
        nonPolar: List<Comparison>,
        primary: List<Comparison>
    ) {
        fun stats(rows: List<Comparison>): Map<String, Any> {
            val usable = rows.filter { it.isUsable }
            if (usable.isEmpty()) {
                return mapOf("samples" to rows.size, "usable" to 0, "skipped" to rows.size)
            }
            return mapOf(
                "samples" to rows.size,
                "usable" to usable.size,
                "skipped" to rows.size - usable.size,
                "exact" to usable.count { it.absDiff == 0 },
                "withinOneMinute" to usable.count { it.absDiff!! <= 1 },
                "withinTwoMinutes" to usable.count { it.absDiff!! <= 2 },
                "pctExact" to 100.0 * usable.count { it.absDiff == 0 } / usable.size,
                "pctWithinOneMinute" to 100.0 * usable.count { it.absDiff!! <= 1 } / usable.size,
                "pctWithinTwoMinutes" to 100.0 * usable.count { it.absDiff!! <= 2 } / usable.size,
                "maxDeviationMinutes" to usable.maxOf { it.absDiff!! }
            )
        }

        // Every computed value, so the report generator can diff Kotlin
        // against Dart row by row rather than only comparing summaries.
        val perRow = all.map {
            mapOf(
                "city" to it.city,
                "date" to it.date,
                "prayer" to it.prayer,
                "computedMinutes" to it.computedMinutes,
                "referenceMinutes" to it.referenceMinutes,
                "degenerate" to it.degenerateReference
            )
        }

        val out = mapOf(
            "engine" to "adhan2",
            "overall" to stats(nonPolar),
            "primaryAudience" to stats(primary),
            "perPrayer" to PRAYERS.associateWith { p ->
                stats(nonPolar.filter { it.prayer == p })
            },
            "perCity" to all.map { it.city }.distinct().associateWith { c ->
                stats(all.filter { it.city == c })
            },
            "computeFailures" to computeFailures.size,
            "computeFailureSample" to computeFailures.take(5),
            "rows" to perRow
        )

        val file = File(repoRoot, "build/validation/kotlin_results.json")
        file.parentFile?.mkdirs()
        file.writeText(Gson().toJson(out))
        println("Wrote ${file.path}")
    }

    private fun tableHeader() =
        "  " + "group".padEnd(12) + "n".padStart(6) + "exact".padStart(9) +
            "<=1m".padStart(9) + "<=2m".padStart(9) + "max".padStart(7) +
            "skipped".padStart(9)

    private fun tableRow(label: String, rows: List<Comparison>): String {
        val usable = rows.filter { it.isUsable }
        val skipped = rows.size - usable.size
        if (usable.isEmpty()) {
            return "  " + label.padEnd(12) + rows.size.toString().padStart(6) +
                "-".padStart(9) + "-".padStart(9) + "-".padStart(9) +
                "-".padStart(7) + skipped.toString().padStart(9)
        }
        fun p(n: Int) = String.format("%.1f%%", 100.0 * n / usable.size)
        return "  " + label.padEnd(12) + usable.size.toString().padStart(6) +
            p(usable.count { it.absDiff == 0 }).padStart(9) +
            p(usable.count { it.absDiff!! <= 1 }).padStart(9) +
            p(usable.count { it.absDiff!! <= 2 }).padStart(9) +
            ("${usable.maxOf { it.absDiff!! }}m").padStart(7) +
            skipped.toString().padStart(9)
    }

    private fun pct(v: Double) = String.format("%.1f%%", v * 100)
}
