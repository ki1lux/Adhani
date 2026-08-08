# Offline prayer calculation — validation results

**Branch:** `feature/offline-prayer-calculation`
**Status:** measurement only. No production code has been modified.

## The question

Can the API-based prayer-time system be replaced with deterministic local
calculation **without users noticing meaningful differences?**

## Verdict: GO, with two mandatory conditions

For the app's actual audience the answer is yes, with a wide margin. Two
things must be handled during implementation, both identified below and
neither of them a blocker.

---

## How this was measured

| | |
|---|---|
| Reference | `test/fixtures/aladhan_reference.json` — a frozen recording of the live Aladhan API |
| Coverage | **2,190 days** — 6 cities × the full year 2026 |
| Comparisons | **13,140** individual prayer times per engine |
| Dart engine | `adhan_dart` 2.0.1 |
| Kotlin engine | `com.batoulapps.adhan:adhan2:0.0.5` |
| Offsets | The app's own `+1/+1/+2/+4/+3`, applied to **both** sides |

Offsets on both sides means every number below is a difference in **what a
user would actually see**, not in raw astronomical output.

Parameters were taken from the API's own `meta` block rather than assumed:

| Parameter | Value | Source |
|---|---|---|
| Method | 19 — Algeria | `calculation_method` pref, default `19` |
| Fajr / Isha angle | **18° / 17°** | verified against `/v1/methods` |
| Madhab | Shafi | Aladhan `school: STANDARD` |
| High-latitude rule | Twilight angle | Aladhan `latitudeAdjustmentMethod: ANGLE_BASED` |
| Rounding | Nearest minute | matches Aladhan |

Method 19 turned out to be **plain angles with no proprietary table behind
it**, which is why it maps cleanly onto both libraries. `adhan_dart` ships a
`CalculationMethod.algerian()` preset that is exactly 18°/17°; `adhan2` has no
such preset, so `OTHER` with explicit angles was used — the two were verified
to produce identical output.

Cities span both hemispheres and the full usable latitude range: **Algiers**
and **Batna** (primary audience), **Oslo** (high-latitude European), **Tromsø**
(inside the Arctic Circle), **Singapore** (near-equatorial), **Cape Town**
(southern hemisphere).

---

## Result 1 — Primary audience (Algiers + Batna, 4,380 samples)

| Prayer | Exact | ≤1 min | ≤2 min | Max |
|---|---|---|---|---|
| Fajr | 96.2% | **100%** | 100% | 1m |
| Sunrise | 97.7% | **100%** | 100% | 1m |
| Dhuhr | 99.7% | **100%** | 100% | 1m |
| **Asr** | 15.6% | 74.5% | **100%** | **2m** |
| Maghrib | 98.2% | **100%** | 100% | 1m |
| Isha | 89.2% | **100%** | 100% | 1m |
| **All** | 82.8% | 95.8% | **100%** | **2m** |

**No Algerian user would ever see a time differ by more than 2 minutes, and
only Asr can differ by 2 at all.** Every other prayer is within one minute,
always.

In practice ~13% of displayed times would move by 1 minute and ~4% by 2
minutes. That is a real, visible change for an attentive user comparing
against the current version — but it is smaller than the app's own
hand-applied offsets (`+1/+1/+2/+4/+3`), which are already larger than the
disagreement being measured.

## Result 2 — All non-polar cities (10,950 samples)

95.0% within ±1 min, 98.1% within ±2 min, **max 7 min**.

The 7-minute cases are **all Oslo Asr in deep winter**. This is inherent, not
a bug: at 60°N in January the sun barely clears the Asr shadow angle, so it
crosses that threshold almost horizontally and a tiny difference in the solar
model becomes minutes of clock time.

The Asr signed deviation has a **mean of 0.013 minutes** — it is symmetric
noise, not a constant bias. That rules out the obvious fix: retuning the
existing `+2` Asr offset cannot compensate for a spread that is already
centred on zero.

## Result 3 — Dart vs Kotlin agreement

This matters as much as agreement with the API. The native side computes
prayer times independently of Dart — that is why the shared SharedPreferences
contract in `CLAUDE.md` exists, and why it is fragile.

| | |
|---|---|
| Rows where both produced a time | 12,432 |
| **Identical to the minute** | **12,425 (99.944%)** |
| Within ±1 minute | **12,432 (100%)** |
| Maximum difference | **1 minute** |

Exactly **two** rows differ, both Oslo, both by one minute.

This is the strongest single argument for the change. If both languages
evaluate the same deterministic function of (lat, lng, date, params), then
`prayer_month_cache`, `PrayerMonthCache.kt`, `prayer_times_cache.dart` and the
entire class of cross-language drift can be **deleted**, not merely maintained.

## Result 4 — Hijri date

The one field the app takes from the API that is not a prayer time. Neither
prayer library supplies it. It originates in exactly two places, both parsing
`data.date.hijri`:

- `lib/services/prayer_times_api_service.dart` — lines 46-47 and 145-147
- `android/app/src/main/kotlin/com/ki1lux/adhani/AladhanApiClient.kt` — lines 71-75 and 152-155

Both assemble `"<day> <arabic month name> <year>"`. Everything downstream —
`cached_hijri_date`, `MonthCache.hijriNow()`, the notification title, the
widget date line, `adhan_screen` — only propagates that string.

| Candidate | Platform | Result (365 days, 2026) |
|---|---|---|
| `java.time.HijrahDate` (Umm al-Qura) | Kotlin | **365/365 exact (100%)** |
| `hijri` 3.0.1 | Dart | **365/365 exact (100%)** |

Also established: **Aladhan's Hijri date is identical for all six cities**, so
the conversion is purely calendrical and needs no location input.

`HijrahDate` requires no new Android dependency — it is `java.time`, and the
project already enables `coreLibraryDesugaring`, so it works at minSdk 24.

Both libraries return *numbers*. The Arabic month names the UI renders today
would have to ship with the app.

**The Hijri date is not an obstacle.** Validated for 2026 only; worth
re-running across a wider span before implementation.

---

## The two mandatory conditions

### 1. Polar handling is required before any high-latitude user is served

The two engines fail differently, and both fail:

- **`adhan2` throws `IllegalStateException`** — 118 of 365 Tromsø days. Shipped
  unguarded, this would **crash the countdown service, the widget and the
  update worker** inside the Arctic Circle.
- **`adhan_dart` returns nonsense silently** — e.g. Tromsø on the June
  solstice: Fajr 20:47, Maghrib 08:32.

Mitigation exists (`PolarCircleResolution.aqrabBalad` / `aqrabYaum` on the
Dart side, mandatory try/catch on the Kotlin side), but it must be a deliberate
decision, not an oversight.

Worth noting: **the current API-based system is already broken there.** Aladhan
collapsed several prayers onto one identical instant on **678 of 2,190** polar
rows — Fajr = Sunrise = Maghrib = Isha = `00:45` in polar day. Those rows were
excluded from all statistics above, because they measure the reference failing
rather than the library's accuracy. Going local does not make the Arctic worse;
it makes an existing silent failure explicit.

### 2. Asr will move by up to 2 minutes for Algerian users

Unavoidable, symmetric, not correctable by offset tuning. This is a product
judgement, not a technical one: it is well inside normal methodological
variance between prayer-time sources, but it *is* a visible change.

---

## What the change would buy

- **Deletes**: `AladhanApiClient.kt`, `PrayerMonthCache.kt`,
  `prayer_times_cache.dart`, the month/day fetch in `PrayerTimesApiService`,
  the worker's fetch/retry/backoff, `fetchFreshDataDirectly`, connectivity
  retry, the offline banner, the staleness marker, coverage-floor and
  month-boundary logic.
- **Eliminates** the shared-cache synchronisation contract entirely.
- **Removes** the 30-day cache horizon — correct at any date, forever, offline.
- **Removes** third-party availability risk (rate limits, outages, API changes).

Not eliminated: city *search* and reverse geocoding still need the network, so
`INTERNET` stays and "fully offline" applies to prayer times, not to naming a
new city by hand.

---

## Reproducing

```bash
# Re-record the reference (only needed if the fixture is regenerated)
dart run tool/record_aladhan_fixtures.dart

# Dart engine
flutter test test/offline_calculation_validation_test.dart
flutter test test/hijri_validation_test.dart

# Kotlin engine
./android/gradlew -p android :app:testDebugUnitTest \
    --tests '*OfflineCalculationValidationTest*' --tests '*HijriDateValidationTest*'

# Cross-engine comparison (run after both of the above)
dart run tool/compare_engines.dart
```

The harnesses assert the measured thresholds, so a library upgrade or a
parameter change that degrades agreement fails loudly rather than silently
shifting somebody's Fajr.

## Suggested next commit

1. Decide the Asr question (product call).
2. Implement polar handling and prove it with a test before anything else.
3. Introduce a local calculation path behind a flag, with the API still
   present, and diff them live on-device for a few days.
4. Only then delete the API and cache machinery.
