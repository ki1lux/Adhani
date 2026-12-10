# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Branches: `main` vs the release branch

There are two versions of the app, on purpose:

- **`main`** is the app as the owner wants it: every Adhan recording
  (`adhan1`–`adhan7`, including `adhan4`/`adhan5`) and the old countdown
  notification: `PrayerCountdownService`, a `specialUse` foreground service
  that redraws it every second, pinned (re-posted the moment it's swiped
  away). It is not published.
- **The release branch** (`release/*`) is what goes to Google Play: `main`
  plus one compliance commit that takes out what Play can't accept — the
  recordings without clear rights, the countdown service (with
  `FOREGROUND_SERVICE_SPECIAL_USE`) and the pin. Merging main brings the
  service back: revert it on the release branch again.

Do new work on `main`, then merge `main` into the release branch; the
compliance commit stays in effect. Never merge a release branch into `main`,
or the compliance changes come with it. A change that only Play needs goes on
the release branch alone.

## Commands

```bash
flutter pub get                    # install Dart deps
flutter analyze                    # static analysis (see analysis_options.yaml note below)
dart analyze <file>                # analyze a single file
flutter test                       # run all tests
flutter test test/widget_test.dart # run a single test file
flutter run                        # run on a connected device/emulator
flutter build apk                  # release build (Android)
```

`test/visual/shots.dart` and `test/visual/store_assets.dart` are generators,
not tests (no `_test` suffix, so `flutter test` skips them): they render every
screen, and the Play listing artwork in `fastlane/metadata/android/`, to PNG.
Run them explicitly — their headers give the commands.

Native Android (Kotlin) changes under `android/`: build/verify with Gradle from
the `android/` directory, e.g. `./gradlew :app:compileDebugKotlin` or
`./gradlew assembleDebug`. Requires a JDK on `PATH`.

There is no CI config in this repo (no `.github/workflows`).
`analysis_options.yaml` **does** enable `package:flutter_lints/flutter.yaml`,
and additionally promotes `avoid_print` and `use_build_context_synchronously`
to errors — the codebase is clean against that set, so a new analyzer finding
is a real regression, not pre-existing noise.

Release builds are signed from `android/key.properties` (gitignored; see
`android/key.properties.example`). Without that file the release build still
succeeds but is signed with the debug key and prints a warning — such an
artifact cannot be uploaded to Play. What is still left before publishing is
tracked in `PLAY_STORE_CHECKLIST.md`.

Debug logging: use `logDebug`/`logWarning` from `lib/services/app_logger.dart`
on the Dart side (`logDebug` compiles out of release builds); on the Kotlin
side `Log.d/v/i` are stripped from release by an `-assumenosideeffects` rule in
`proguard-rules.pro`, so use `Log.w`/`Log.e` for anything that must survive.

**Test on a physical Android device when touching native background
behavior** (alarms, the countdown notification, boot recovery, the home
screen widget) — emulators don't reliably reproduce Doze/battery-optimization
behavior that this app is specifically built around.

## Architecture

Adhani is a Flutter app whose Dart UI is a relatively thin layer on top of a
deep, independent native Android (Kotlin) backend. The Kotlin side keeps
prayer alarms, a live countdown notification, and a home screen widget
running correctly even when the Flutter engine/Dart isolate is not running
(app killed, device rebooted) — most of the actual "hard" logic lives in
`android/app/src/main/kotlin/com/ki1lux/adhani/`, not in `lib/`.

### The shared-storage contract (the crux of the whole system)

Dart and Kotlin do not talk to each other for prayer data at runtime — they
both read/write the **same Android SharedPreferences file**
(`FlutterSharedPreferences`) and treat it as the source of truth:

- Dart (`shared_preferences` plugin) writes keys like `prayer_1_name`.
- The plugin silently stores those on disk with a `flutter.` prefix, so
  Kotlin reads the *same* key as `flutter.prayer_1_name` via raw
  `SharedPreferences`.

Key naming convention (prayer IDs are always `1..5` = Fajr, Dhuhr, Asr,
Maghrib, Isha, with Arabic names as the "name" value):
- `prayer_{id}_name`, `prayer_{id}_time` (`HH:mm`), `prayer_{id}_trigger_millis` (epoch ms, always resolved to the *next* occurrence)
- `adhan_enabled_{arabicName}` (bool), `adhan_sound_{arabicName}` (string)
- `last_latitude` / `last_longitude`, `calculation_method` (an id in Aladhan's method numbering, kept from the API days; default `19` = Algeria)
- `cached_hijri_date`, `city_name`, `last_prayer_update`
- `prayer_offset_{id}` (int minutes, ±30, absent = 0) — the user's own
  correction per prayer (Settings → "تعديل المواقيت يدويًا", to match their
  mosque). `PrayerOffsets` (Dart) writes it; both calculators apply it, so
  every `PrayerCalculator.compute` call on either side must pass it
  (`userOffsets:` / `PrayerSchedule.userOffsets(prefs)`).
- `adhkar_reminder_morning` / `adhkar_reminder_evening` (bool, absent = off)
  — written by `AdhkarSettings` (Dart), read by `AdhkarReminder` (Kotlin).
  The other adhkar keys (`adhkar_progress`, `tasbih_state`,
  `adhkar_home_card`, `tasbih_vibration`, `adhkar_font_size`) are Dart-only.
- `adhan_stop_by_buttons` (bool, absent = on) — Settings → "إيقاف الأذان
  بأزرار الهاتف", read by `AdhanAlarmService` when an Adhan starts.

Dart's `setInt` is stored on disk as a **Long**: read ints on the Kotlin side
with `PrayerSchedule.getInt`, never `prefs.getInt`, which throws
ClassCastException on them.

Any change to these key names or formats must be made on **both** the Dart
and Kotlin sides, or the two halves of the app go out of sync silently (no
compiler will catch a typo'd SharedPreferences key across languages).

### Three independent writers of prayer data

Because the app must keep working with the Dart isolate dead, there are
**three separate code paths** that compute prayer times and write the keys
above — all must stay behaviorally consistent. None of them touches the
network: prayer times are calculated on-device from the stored coordinates.

1. **Dart**, `PrayerAlarmScheduler.scheduleAllPrayersWithData()`
   (`lib/prayer_alarm_scheduler.dart`) — driven by `prayerTimesProvider`
   (Riverpod), called from `main.dart` after permissions are granted and
   again whenever the user changes location/settings. Writes the prefs, then
   calls the native `scheduleNativePrayerAlarm` method per enabled prayer and
   finally `rescheduleFromPrefs` (see below).
2. **Kotlin**, `PrayerUpdateWorker` — a WorkManager periodic job (~24h,
   anchored to 00:05) that recomputes the day natively via
   `PrayerSchedule.write()` — **not** a call back into Dart — as a resilience
   fallback.
3. **Kotlin**, `CountdownNotification.onBoundary()` — the countdown
   notification's own change alarm fires at Isha+35m (the switch to
   tomorrow) and recomputes the schedule there (also via
   `PrayerSchedule.write()`), so alarms and the stored times don't wait for
   the WorkManager job. Only armed while the countdown notification is on.

`lib/services/prayer_calculator.dart` (Dart, `adhan_dart`) and
`PrayerCalculator.kt` (Kotlin, `adhan2`) are two **independent
implementations** of the same calculation — the same method table and the same
per-prayer minute offsets — and must be changed together. They agree to the
minute on 99.944% of 12,432 samples; `test/prayer_calculator_test.dart` and
`docs/offline-calculation-validation.md` are the evidence to keep current.

All three writers must end by calling `AlarmSchedulerHelper.rescheduleAllFromPrefs()`
(directly, or via the `rescheduleFromPrefs` MethodChannel call from Dart) —
that function is the single place that actually arms `AlarmManager`, for three
independent purposes:
- `scheduleAlarm()` — a high-priority `setAlarmClock` alarm → `PrayerAlarmReceiver`
  → `AdhanAlarmService`, only for prayers with Adhan enabled.
- `scheduleWidgetRefresh()` — a silent `setExactAndAllowWhileIdle` alarm that
  just re-broadcasts `ACTION_PRAYER_UPDATED` to `PrayerWidgetProvider`,
  armed **regardless** of whether Adhan is enabled for that prayer, so the
  home screen widget still transitions to the next prayer on time.
- `AdhkarReminder.schedule()` — the optional morning/evening adhkar
  reminders, a quiet notification 20 min after Fajr / Asr (request codes
  201/202). Being armed here is what makes them follow a change of city,
  method or offsets and survive a reboot; each firing arms the next day's.

### Dart ↔ Kotlin bridge

A single `MethodChannel('com.myadhan/notification')`, handled in
`MainActivity.kt`, is the entire bridge surface: `scheduleNativePrayerAlarm`,
`cancelAllNativeAlarms`, `rescheduleFromPrefs`, `registerDailyPrayerWorker`,
`showCountdownNotification` / `hideCountdownNotification`, `startAdhanService`, and the
exact-alarm permission checks, plus `consumeLaunchAdhkar` (the adhkar
category a tapped reminder asked to open, cleared once read). It's also the
one native → Dart call: `adhkarLaunched`, sent from `onNewIntent` when a
reminder is tapped while the app is already running. There's no
plugin/pigeon codegen — it's a hand-written `when (call.method)` switch.

### Home screen widget

`PrayerWidgetProvider` does **not** trust `trigger_millis` — it recomputes
yesterday's, today's and tomorrow's times with `PrayerCalculator` on every
update (falling back to the stored `HH:mm` strings only when there are no
coordinates), and `WidgetState` decides what to show from them, by the app's
own rules: count down to the next Adhan; count *up* inside the Iqamah window
(30 min, 15 after Maghrib) in the danger red; switch the day strip to
tomorrow at Isha + 35 min. `WidgetState` is pure Kotlin and unit-tested
(`android/app/src/test/.../WidgetStateTest.kt`, run with
`./gradlew :app:testDebugUnitTest --tests "*WidgetStateTest"`).

After each update the widget arms its **own** alarm for the next moment any of
that changes, so it stays right even if the scheduler's per-prayer refreshes
are missing; `onDisabled` cancels it.

It has four layouts sharing view ids — `widget_prayer_{small,square,medium,
large}.xml`. Android 12+ gets all four in one `RemoteViews(Map<SizeF, …>)`
and shows the closest fit; older versions pick by the reported size in
`layoutFor()`. Keep the `*_MIN` sizes in step with what the layouts really
need: a 4x1 on a Pixel launcher is only ~105dp tall. The widget uses the
system font on purpose — see DESIGN_IDENTITY.md §3.

### Countdown & Adhan playback

- `CountdownNotification` — the ongoing "time to the next prayer"
  notification, and **not** a service: Android's own notification chronometer
  (`setUsesChronometer` + `setChronometerCountDown`, header row) ticks it, so
  the app only re-posts when the content changes — the next Adhan, the end of
  an Iqamah window (count *up*, 15 min after Maghrib, 30 after others; the
  caption's red span was drawn grey by SystemUI on the Android 16 emulator;
  only a custom layout would guarantee it),
  the switch to tomorrow at Isha+35m — from one alarm per change (request code
  7400 → `CountdownNotificationReceiver`). Its state is the widget's
  (`PrayerWidgetProvider.compute` / `WidgetState`), so the two can't disagree.
  It replaced a `specialUse` foreground service that re-rendered every second;
  don't bring a service back for it — that type needs a Play declaration and
  is the riskiest one in review. On Android 14+ the user can swipe it away; it
  returns at the next change, and the Settings switch turns it off.
  **On `main` only**, `refresh()` hands the drawing to `PrayerCountdownService`
  (the old look: "02:15:30 — العصر 15:05", and "05:12+" in red during
  Iqamah; one-second ticks with the screen on, one-minute ticks with it off),
  still from `WidgetState`, and posts the chronometer version only when
  Android won't start the service. `hide()` stops it.
- `PrayerAlarmReceiver` (fired by the `AlarmManager` alarm above) starts
  `AdhanAlarmService`, which plays audio via `AdhanPlayer`
  (`AdhdanPlayer.kt`) on the `ALARM` audio stream so it isn't ducked, in the
  foreground with `AdhanNotification` — colorized to the brand navy, in the
  widget's palette (`res/values/brand_colors.xml`), with a Stop button in both
  its collapsed and expanded `RemoteViews`. The collapsed view is one line on
  purpose: Android 12+ gives it 48dp, and a line of Arabic is ~25dp. Swiping
  the notification away (its delete intent), the volume keys and the power
  button (seen as screen on/off broadcasts, ignored for the first 2s) also
  stop it, unless the user turned that off (`adhan_stop_by_buttons`); then
  neither receiver is registered and the screen isn't held on. If Android refuses to start the service — the inexact
  fallback alarm used without exact-alarm permission can't start a foreground
  service on Android 12+ — the receiver falls back to `AdhanVibrator`'s buzz
  and notification rather than staying silent.
- `BootReceiver` re-arms everything (`AlarmSchedulerHelper.rescheduleAllFromPrefs`
  + `CountdownNotification.refresh`) after reboot/app-update.
- The Adhan recordings are `res/raw/adhan{1,2,3,6,7}.mp3`, listed once in
  `lib/services/adhan_sounds.dart` (ids are raw-resource names; a stored id
  that isn't shipped resolves to `adhan1`) and mapped in
  `AdhanPlayer.getSoundResId`. `test/adhan_sounds_test.dart` keeps the three
  in step. `adhan4`/`adhan5` were removed for v1 over rights uncertainty —
  don't reuse those ids for different recordings.

### Dart app structure (`lib/`)

- `providers/` — Riverpod `StateNotifierProvider`s; `prayerTimesProvider` is
  the main one, wrapping fetch/refresh/day-rollover-timer logic.
- `controller/` — thin wrappers around device APIs (`geolocator`/`geocoding`
  for location, `flutter_qiblah` for the compass).
- `services/` — the on-device prayer calculator (`prayer_calculator.dart`),
  plus timezone, config and logging.
- `model/` — plain data classes (`PrayerTimeModel`, etc.), no serialization
  magic.
- `view/` — screens, wired together via `MainScreen`'s custom
  `FadeIndexedStack` (a state-preserving cross-fade alternative to
  `IndexedStack`) in `main.dart`, not a `Navigator`/route-based flow.
- `prayer_alarm_scheduler.dart` lives at the `lib/` root (not under any of
  the above folders) since it's the cross-cutting bridge into the native
  side described above.

### Adhkar

The fifth tab (`AdhkarScreen`, in the middle of the nav bar) with its reader
(`AdhkarReaderScreen`) and tasbih (`TasbihScreen`). The texts are bundled
offline in `assets/adhkar/adhkar.json` (Hisn al-Muslim; shape documented in
`lib/model/dhikr.dart`), with flat white SVG icons beside it. Rules:
- Cairo has no Quranic pause marks (U+06D6–U+06ED, including the U+06DD
  verse end): verse numbers go in ﴿١﴾ and the text carries no pause marks;
  `test/adhkar_data_test.dart` enforces it.
- The adhkar "day" rolls over at 03:00, not midnight (`AdhkarProgress.dayKey`),
  so the sleep adhkar read after midnight still count for the evening before.
- What's "due now" is `suggestAdhkar()` (`services/adhkar_schedule.dart`,
  pure, tested in `test/adhkar_schedule_test.dart`): after-prayer for 45 min
  after each Adhan, then morning Fajr→Dhuhr, evening Asr→Isha, sleep from
  Isha + 35 min (when `prayerTimesProvider` switches to tomorrow) until Fajr.
- After-prayer items vary by prayer: `count_after` (e.g. the Quls ×3 after
  Fajr and Maghrib) and `only_after`.

Prayer times come from local astronomical calculation on both sides
(`adhan_dart` / `adhan2`), never from the network. The only network use is
OpenStreetMap Nominatim for city names, and the city search must stay on
explicit submit: Nominatim's usage policy bans search-as-you-type, which
`test/city_search_policy_test.dart` guards. The older Aladhan-API version of
the app lives on the `aladhan-api` branch. `audioplayers` only plays the
compass ticks; the Adhan goes through the native `AdhanPlayer`.

### Design system

`DESIGN_IDENTITY.md` at the repo root documents the locked visual identity
(color roles, icon/logo style, the single Cairo typeface used for both
Arabic and Latin text, corner-radius scale) — read it before making any
theming/visual changes.
