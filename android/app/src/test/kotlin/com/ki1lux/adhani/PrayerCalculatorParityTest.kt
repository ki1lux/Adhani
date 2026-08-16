package com.ki1lux.adhani

import com.google.gson.Gson
import com.google.gson.JsonObject
import kotlinx.datetime.Instant
import kotlinx.datetime.TimeZone
import kotlinx.datetime.toLocalDateTime
import org.junit.Assert.assertTrue
import org.junit.BeforeClass
import org.junit.Test
import java.io.File
import java.util.Calendar

/**
 * Proves the native calculator produces the same times the app used to fetch,
 * and — more importantly — the same times the Dart side computes.
 *
 * The second guarantee is what the whole offline architecture rests on. The
 * native side computes prayer times independently of Dart; that independence
 * is why the shared-preferences contract in CLAUDE.md exists and why it was
 * fragile. Now that both sides evaluate the same deterministic function, there
 * is no cache to keep in sync — but only for as long as the two tables, the
 * two offset sets and the two polar resolutions stay identical. Nothing but a
 * test can enforce that across two languages, so this is that test.
 *
 * Run:
 * ```
 * ./gradlew -p android :app:testDebugUnitTest --tests '*PrayerCalculatorParityTest*'
 * ```
 */
class PrayerCalculatorParityTest {

    companion object {
        private val PRAYERS = listOf("fajr", "sunrise", "dhuhr", "asr", "maghrib", "isha")

        /** Above this, twilight definitions stop being well posed. */
        private const val POLAR_LATITUDE = 60.0

        private lateinit var fixture: JsonObject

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
            require(found != null) {
                "Could not locate test/fixtures/aladhan_reference.json. " +
                    "Run: dart run tool/record_aladhan_fixtures.dart"
            }
            fixture = Gson().fromJson(found.readText(), JsonObject::class.java)
        }
    }

    private fun offsets(): Map<String, Int> {
        val spec = fixture.getAsJsonObject("spec").getAsJsonObject("offsets")
        return PRAYERS.associateWith { spec.get(it).asInt }
    }

    /**
     * Worst deviation from the recorded Aladhan reference, per prayer.
     *
     * Times are compared in the *city's* zone: [PrayerCalculator] works in the
     * device's, which in production is the user's but on a build machine is
     * not. Skipping this projection makes every DST-observing city read as
     * exactly sixty minutes wrong.
     */
    private fun deviations(city: JsonObject): Map<String, Int> {
        val latitude = city.get("lat").asDouble
        val longitude = city.get("lng").asDouble
        val zone = TimeZone.of(city.get("tz").asString)
        val offsets = offsets()
        val worst = PRAYERS.associateWith { 0 }.toMutableMap()

        for (element in city.getAsJsonArray("days")) {
            val day = element.asJsonObject

            // Rows where Aladhan collapsed several prayers onto one instant
            // measure the reference breaking down, not this calculator.
            val raw = PRAYERS.map { day.get(it).asString.substringBefore(' ') }
            if (raw.toSet().size < raw.size - 1) continue

            val (y, m, d) = day.get("date").asString.split("-").map { it.toInt() }
            val calendar = Calendar.getInstance().apply { set(y, m - 1, d) }

            val times = PrayerCalculator.compute(latitude, longitude, calendar) ?: continue
            val computed = mapOf(
                "fajr" to times.fajr,
                "sunrise" to times.sunrise,
                "dhuhr" to times.dhuhr,
                "asr" to times.asr,
                "maghrib" to times.maghrib,
                "isha" to times.isha
            )

            for (prayer in PRAYERS) {
                val parts = day.get(prayer).asString.substringBefore(' ').split(":")
                val reference =
                    (parts[0].toInt() * 60 + parts[1].toInt() + offsets.getValue(prayer))
                        .mod(1440)

                val local = Instant.fromEpochMilliseconds(computed.getValue(prayer))
                    .toLocalDateTime(zone)
                val mine = local.hour * 60 + local.minute

                var diff = mine - reference
                if (diff > 720) diff -= 1440
                if (diff < -720) diff += 1440

                val abs = kotlin.math.abs(diff)
                if (abs > worst.getValue(prayer)) worst[prayer] = abs
            }
        }
        return worst
    }

    private fun cities(): List<JsonObject> =
        fixture.getAsJsonArray("cities").map { it.asJsonObject }

    @Test
    fun `Algeria - no prayer time moves by more than 2 minutes`() {
        for (city in cities().filter {
            it.get("name").asString == "Algiers" || it.get("name").asString == "Batna"
        }) {
            val worst = deviations(city)
            for ((prayer, max) in worst) {
                // Asr is the only prayer that can reach 2: its shadow-angle
                // threshold amplifies the small difference between the two
                // solar models more than a fixed twilight angle does.
                val bound = if (prayer == "asr") 2 else 1
                assertTrue(
                    "${city.get("name").asString} $prayer deviated by ${max}m (bound ${bound}m)",
                    max <= bound
                )
            }
        }
    }

    @Test
    fun `non-polar cities worldwide stay within the documented bounds`() {
        for (city in cities().filter {
            kotlin.math.abs(it.get("lat").asDouble) < POLAR_LATITUDE
        }) {
            val worst = deviations(city)
            for ((prayer, max) in worst) {
                // Asr near the winter solstice at ~60° is ill-conditioned: the
                // sun barely clears the shadow angle, so it crosses it almost
                // horizontally and a tiny model difference becomes minutes.
                val bound = if (prayer == "asr") 8 else 1
                assertTrue(
                    "${city.get("name").asString} $prayer deviated by ${max}m",
                    max <= bound
                )
            }
        }
    }

    @Test
    fun `produces a coherent ordered day inside the Arctic Circle`() {
        // Tromsø, both solstices — the worst case in each direction, and the
        // exact input on which the old API returned
        // Fajr = Sunrise = Maghrib = Isha = 00:45.
        for (month in listOf(6 to 21, 12 to 21)) {
            val calendar = Calendar.getInstance().apply {
                set(2026, month.first - 1, month.second)
            }
            val times = PrayerCalculator.compute(69.6492, 18.9553, calendar)

            assertTrue("no times computed for 2026-${month.first}-${month.second}", times != null)
            val ordered = listOf(
                times!!.fajr, times.sunrise, times.dhuhr,
                times.asr, times.maghrib, times.isha
            )
            for (i in 1 until ordered.size) {
                assertTrue(
                    "prayers out of order on 2026-${month.first}-${month.second}: $ordered",
                    ordered[i] > ordered[i - 1]
                )
            }
            assertTrue(
                "prayers span more than a day",
                ordered.last() - ordered.first() < 24 * 60 * 60 * 1000L
            )
        }
    }

    @Test
    fun `never returns the same instant for several prayers`() {
        for (day in 1..28) {
            val calendar = Calendar.getInstance().apply { set(2026, 5, day) }
            val times = PrayerCalculator.compute(69.6492, 18.9553, calendar) ?: continue
            val distinct = setOf(
                times.fajr, times.dhuhr, times.asr, times.maghrib, times.isha
            )
            assertTrue("collapsed prayers on 2026-06-$day", distinct.size == 5)
        }
    }

    @Test
    fun `every calculation method offered in settings is reproduced`() {
        var methodFixture: File? = null
        var dir: File? = File(System.getProperty("user.dir") ?: ".").absoluteFile
        while (dir != null && methodFixture == null) {
            val candidate = File(dir, "test/fixtures/aladhan_methods.json")
            if (candidate.exists()) methodFixture = candidate
            dir = dir.parentFile
        }
        require(methodFixture != null) { "Run: dart run tool/record_method_fixtures.dart" }

        val json = Gson().fromJson(methodFixture.readText(), JsonObject::class.java)
        val city = json.getAsJsonObject("city")
        val latitude = city.get("lat").asDouble
        val longitude = city.get("lng").asDouble
        val zone = TimeZone.of(city.get("tz").asString)
        val offsetsJson = json.getAsJsonObject("offsets")

        val checked = listOf("fajr", "dhuhr", "asr", "maghrib", "isha")

        for (element in json.getAsJsonArray("methods")) {
            val method = element.asJsonObject
            val id = method.get("id").asInt
            var worst = 0

            for (dayElement in method.getAsJsonArray("days")) {
                val day = dayElement.asJsonObject
                val (y, m, d) = day.get("date").asString.split("-").map { it.toInt() }
                val calendar = Calendar.getInstance().apply { set(y, m - 1, d) }

                val times = PrayerCalculator.compute(latitude, longitude, calendar, id)
                    ?: continue
                val computed = mapOf(
                    "fajr" to times.fajr, "dhuhr" to times.dhuhr, "asr" to times.asr,
                    "maghrib" to times.maghrib, "isha" to times.isha
                )

                for (prayer in checked) {
                    val parts = day.get(prayer).asString.substringBefore(' ').split(":")
                    val reference =
                        (parts[0].toInt() * 60 + parts[1].toInt() +
                            offsetsJson.get(prayer).asInt).mod(1440)
                    val local = Instant.fromEpochMilliseconds(computed.getValue(prayer))
                        .toLocalDateTime(zone)
                    var diff = (local.hour * 60 + local.minute) - reference
                    if (diff > 720) diff -= 1440
                    if (diff < -720) diff += 1440
                    if (kotlin.math.abs(diff) > worst) worst = kotlin.math.abs(diff)
                }
            }

            assertTrue(
                "method $id (${method.get("name").asString}) deviated by ${worst}m — " +
                    "the Kotlin method table has drifted from the Dart one",
                worst <= 2
            )
        }
    }
}
