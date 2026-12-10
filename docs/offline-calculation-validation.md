# Offline prayer calculation

**Status:** shipped. The app computes prayer times on-device and makes no
prayer-time network request.

## What changed

Prayer times, sunrise and the Hijri date are computed locally by
[`PrayerCalculator`](../lib/services/prayer_calculator.dart) (Dart) and
[`PrayerCalculator.kt`](../android/app/src/main/kotlin/com/ki1lux/adhani/PrayerCalculator.kt)
(Kotlin), replacing an HTTP dependency on `api.aladhan.com` that existed in
three independent places.

### Deleted

| File | What it did |
|---|---|
| `lib/services/prayer_times_api_service.dart` | Dart HTTP client |
| `lib/services/prayer_times_cache.dart` | 30-day on-disk cache |
| `lib/services/connectivity_service.dart` | Reconnect-triggered retry |
| `lib/view/OfflineBanner.dart` | "times may be stale" warning |
| `AladhanApiClient.kt` | Native HTTP client |
| `PrayerMonthCache.kt` | Native mirror of the cache |

Also gone: the `prayer_month_cache` shared key, the retry ladder, the
coverage-floor and month-boundary logic, the staleness marker, and the
`connectivity_plus` dependency.

The `flutter.prayer_{id}_*` preferences remain, but they are now a **derived
scratchpad** rather than a cache: AlarmManager needs concrete epoch instants
and RemoteViews needs strings, but anything can recompute them, so a stale or
missing value repairs itself instead of going quietly wrong.

## Why this is safe — the measurements

Reference: `test/fixtures/aladhan_reference.json`, a frozen recording of the
live API — **2,190 days** (6 cities × the full year 2026) = **13,140 prayer
times**. The app's offsets (`+2/+1/+1/+4/+1` since 2026-12, calibrated to the
official Batna times; `+1/+1/+2/+4/+3` before) are applied on both sides, so every
figure is a difference in **what a user actually sees**.

### Accuracy against the API the app used to call

| Scope | Result |
|---|---|
| **Algeria** (Algiers, Batna) | Fajr/Sunrise/Dhuhr/Maghrib/Isha **≤1 min**; Asr **≤2 min** |
| Non-polar worldwide | ≤1 min, except Asr ≤8 min at ~60°N in deep winter |
| All 23 calculation methods | **≤1 min**, every one |

Asr near the winter solstice at high latitude is numerically ill-conditioned:
the sun barely clears the shadow angle, so it crosses almost horizontally and a
small difference in the solar model becomes minutes. Its deviation is symmetric
noise (mean 0.013 min), so it cannot be corrected by retuning an offset.

### Dart ↔ Kotlin agreement

| | |
|---|---|
| Identical to the minute | **99.944%** (12,425 / 12,432) |
| Within ±1 minute | **100%** |
| Maximum difference | **1 minute** |

This is what allowed the shared cache to be deleted. Both sides evaluate the
same deterministic function of (coordinates, date, method), so there is nothing
left to synchronise — the cross-language drift CLAUDE.md warns about is now
structurally impossible for prayer times, rather than merely avoided.

It holds only while the two method tables, offset sets and polar resolutions
stay identical, which `PrayerCalculatorParityTest.kt` enforces.

### Hijri date

Neither prayer library supplies one. Both replacements reproduce the values the
app used to display **365/365 days exactly**:

- Kotlin: `java.time.chrono.HijrahDate` (Umm al-Qura) — no new dependency, works
  at minSdk 24 via existing core-library desugaring.
- Dart: the `hijri` package.

The conversion is calendrical, not astronomical — verified identical across all
six cities — so it needs no location input. Arabic month names ship with the
app, since both libraries return numbers.

## Two things worth knowing

### Polar handling is ours, not the libraries'

Inside the polar circles twilight-based times are undefined, and the two
libraries fail differently: `adhan2` throws, `adhan_dart` returns a scrambled
day (Fajr 20:47, Maghrib 08:32 on the June solstice). `adhan_dart`'s own
`PolarCircleResolution` is a **no-op in 2.0.1** — all three settings return
byte-identical output.

So resolution is implemented by hand in both languages (`_resolvePolar` /
`resolvePolar`): *aqrab balad* — step the latitude toward the equator in 0.5°
increments until the prayers run in order, then use those times. Tested at
Tromsø on both solstices.

For context, the old API was **already broken** there: it collapsed several
prayers onto one instant on 678 of its own rows.

### Methods with non-standard Maghrib

Jafari and Tehran define Maghrib by a sun angle (4° / 4.5°) rather than sunset —
about twenty minutes' difference — and `adhan2` exposes no `maghribAngle`.
Rather than re-implement solar geometry, both engines ask the library the same
question in a form it does support: Isha *is* "the time the sun reaches angle X
after noon", so a throwaway calculation with `ishaAngle` set to the Maghrib
angle yields exactly the right instant. Public API only, identical both sides,
and both methods now match the API to within a minute.

## What still needs the network

Only **city search and reverse geocoding** (Nominatim, and the platform
geocoder). `INTERNET` therefore stays in the manifest. Everything else —
prayer times, alarms, the countdown notification, the home screen widget, the
Hijri date and the Qibla compass — works with no connection, at any date,
forever.

Coordinates no longer leave the device for prayer times at all, which is a
privacy improvement; `LocationDisclosure` and the settings attribution were
updated to stop claiming otherwise.

## Reproducing

```bash
# Re-record the reference fixtures (only if regenerating)
dart run tool/record_aladhan_fixtures.dart
dart run tool/record_method_fixtures.dart

# Dart
flutter test test/prayer_calculator_test.dart
flutter test test/method_coverage_test.dart
flutter test test/hijri_validation_test.dart

# Kotlin
./android/gradlew -p android :app:testDebugUnitTest
```

Every test asserts the measured bounds, so a library upgrade, a retuned offset
or a typo in either method table fails loudly rather than quietly shifting
somebody's Fajr.

## Not yet verified

- Hijri agreement was measured for **2026 only**. Worth widening.
- No on-device testing has been done for this change — per `CLAUDE.md`, alarms,
  the countdown and the widget need a physical Android device, since emulators
  don't reproduce Doze.
