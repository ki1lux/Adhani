# Adhani — أذاني

<div align="center">
  <img src="assets/mainIcon.png" width="150" alt="Adhani Logo">
  <br/>
  <em>Prayer times, the Adhan, and the Qibla — working even with no connection.</em>
  <br/><br/>

  [![Flutter](https://img.shields.io/badge/Flutter-3.7.2+-02569B?style=for-the-badge&logo=flutter&logoColor=white)](https://flutter.dev)
  [![Dart](https://img.shields.io/badge/Dart-3.7+-0175C2?style=for-the-badge&logo=dart&logoColor=white)](https://dart.dev)
  [![Kotlin](https://img.shields.io/badge/Kotlin-Native_Android-7F52FF?style=for-the-badge&logo=kotlin&logoColor=white)](https://kotlinlang.org)
  [![Android](https://img.shields.io/badge/Android-24_→_36-3DDC84?style=for-the-badge&logo=android&logoColor=white)](https://developer.android.com)
</div>

## About

**Adhani** is an Arabic-first Islamic app built with Flutter on top of a deep
native Android backend. It gives you accurate location-based prayer times, a
live countdown to the next prayer, the call to prayer at the right minute, and
a Qibla compass.

The hard part of an app like this isn't the UI — it's staying correct when
nobody is looking at it. Adhani puts most of its real logic in native Kotlin so
that alarms, the countdown notification and the home-screen widget keep working
when the app is killed, the device is rebooted, or there's no connection for a
month.

## Two versions, two branches

Prayer times can be produced two different ways, and each lives on its own
branch. There is **no runtime switch** — whichever branch you build *is* the
app's behaviour.

| Branch | Prayer times | Needs a connection? |
|---|---|---|
| `main` — the version published on Google Play | Computed on-device by `PrayerCalculator` | **No** — works forever, at any date, from coordinates alone |
| `aladhan-api` | [Aladhan API](https://aladhan.com/prayer-times-api) + a 30-day on-device cache | Yes, at least once, then good for ~30 days |

`main` replaces the API version's HTTP client and month cache with the
[Adhan](https://github.com/batoulapps/adhan-java) astronomical library on both
sides (`adhan_dart` in Flutter, `adhan2` in Kotlin), plus Umm al-Qura for the
Hijri date. It was measured against a frozen recording of the API before being
written: for the app's audience no prayer time moves by more than two minutes,
all 23 calculation methods match within one minute, and the Dart and Kotlin
engines agree to the minute on 99.944% of 12,432 samples — which is what
allowed the shared cache to be deleted rather than maintained.

Full measurements, method-by-method results and the known caveats are in
[`docs/offline-calculation-validation.md`](docs/offline-calculation-validation.md).

The rest of this README describes `main`. The network is used for one thing
only: looking up the name of your city.

## Features

- **Accurate prayer times** — calculated on the device for your exact
  coordinates, with **23 calculation methods** to choose from (Algeria,
  Umm al-Qura, ISNA, Muslim World League, Egypt, Turkey, and more).
- **Genuinely offline** — prayer times need no network at all, so alarms, the
  countdown and the widget keep working indefinitely, at any date.
- **Reliable Adhan alarms** — `AlarmManager.setAlarmClock` survives Doze, and
  the alarms re-arm themselves every time one fires, so they never run out.
  Falls back to an inexact alarm if you decline the exact-alarm permission — and
  to a vibration and notification if Android then won't let the Adhan start —
  rather than going silent.
- **Five Adhan recordings** — chosen per prayer, or vibrate / silent instead,
  played on the alarm audio stream so notification sounds can't duck them.
  Stop it from the notification, the volume keys or the power button.
- **Live countdown notification** — an ongoing notification counting down to
  the next prayer, and up through the Iqamah window after it. Can be switched
  off entirely.
- **Home-screen widget** — the day's five prayers, a progress ring, and a live
  chronometer to the next one. Re-derives what's next on every update, so it
  stays right even when data is stale.
- **Qibla compass** — a smooth needle to Mecca from the device's
  magnetometer, an instruction saying which way to turn and by how much, haptic
  and audio feedback as you approach alignment, a calibration prompt when the
  sensor needs it, and your great-circle distance to the Kaaba.
- **Hijri date** — turns over at Maghrib, when the Islamic day actually
  begins, not at midnight.
- **Survives reboots and updates** — `BootReceiver` re-arms everything.
- **No accounts, no analytics, no ads** — see [PRIVACY_POLICY.md](PRIVACY_POLICY.md).

## Architecture

The Dart UI is a relatively thin layer over an independent native Android
backend. The two halves **do not talk to each other at runtime** — they share
one `SharedPreferences` file as the source of truth, so the native side stays
fully functional with the Flutter engine dead.

```
┌───────────────────────────┐        ┌──────────────────────────────┐
│   Flutter / Dart (lib/)   │        │  Native Android (Kotlin)     │
│                           │        │                              │
│  Riverpod providers       │        │  AlarmSchedulerHelper        │
│  4 screens                │        │  CountdownNotification       │
│  PrayerCalculator         │        │  AdhanAlarmService + Player  │
│    (adhan_dart)           │        │  PrayerCalculator (adhan2)   │
│                           │        │  PrayerUpdateWorker, widget  │
└───────────┬───────────────┘        └──────────────┬───────────────┘
            │                                       │
            │        FlutterSharedPreferences       │
            └──────────────►  (shared state)  ◄─────┘
                         last_latitude / last_longitude
                         calculation_method
                         prayer_{id}_time, _trigger_millis …
                                   ▲
                    MethodChannel('com.myadhan/notification')
                       — used only for commands, not data
```

**Three independent writers** of prayer data keep it consistent no matter what
is or isn't running: the Dart scheduler, a daily WorkManager job, and the
countdown notification's own alarm at the day rollover. The two native ones
compute the schedule themselves from the stored coordinates (`PrayerSchedule`,
using `adhan2`) — *not* a callback into Dart, and no network. All three end by
re-arming alarms from the same shared prefs.

See [CLAUDE.md](CLAUDE.md) for the full contract, including the exact key names
that must stay in sync across both languages.

## Tech Stack

### Flutter

| Concern | Package |
|---|---|
| State management | [`flutter_riverpod`](https://pub.dev/packages/flutter_riverpod) |
| Prayer times | [`adhan_dart`](https://pub.dev/packages/adhan_dart) (on-device), [`hijri`](https://pub.dev/packages/hijri) (Umm al-Qura) |
| Location | [`geolocator`](https://pub.dev/packages/geolocator), [`geocoding`](https://pub.dev/packages/geocoding), [`http`](https://pub.dev/packages/http) → Nominatim for place names |
| Qibla | [`flutter_qiblah`](https://pub.dev/packages/flutter_qiblah) |
| Audio | [`audioplayers`](https://pub.dev/packages/audioplayers) (compass feedback) |
| Notifications | [`flutter_local_notifications`](https://pub.dev/packages/flutter_local_notifications), [`timezone`](https://pub.dev/packages/timezone) |
| Storage | [`shared_preferences`](https://pub.dev/packages/shared_preferences) |
| Permissions | [`permission_handler`](https://pub.dev/packages/permission_handler) |
| UI | [`flutter_svg`](https://pub.dev/packages/flutter_svg), [`intl`](https://pub.dev/packages/intl), Cairo variable font |

> **Note:** both sides compute prayer times with the same astronomical library
> — `adhan_dart` in Flutter, `adhan2` in Kotlin — and agree to the minute on
> 99.944% of 12,432 samples. The Adhan recordings play through the native
> player, not `audioplayers`.

### Native Android (Kotlin)

| Component | Role |
|---|---|
| `AlarmSchedulerHelper` | The single place `AlarmManager` is armed — Adhan alarms and silent widget-refresh alarms |
| `PrayerAlarmReceiver` | Fires at prayer time, starts playback, re-arms the next day |
| `AdhanAlarmService` / `AdhanPlayer` | Foreground media playback on the alarm stream, with audio focus; stopped by the notification, volume keys or power button |
| `AdhanVibrator` | Vibrate-only alert — also the fallback when the Adhan can't start |
| `CountdownNotification` | The live countdown notification — Android's own chronometer ticks it; one alarm per change re-posts it. No foreground service |
| `PrayerCalculator` / `PrayerSchedule` | On-device calculation (`adhan2`) and the one place native code writes the schedule |
| `PrayerUpdateWorker` | Daily WorkManager job that recomputes the schedule — no network |
| `PrayerWidgetProvider` | Home-screen widget, drawn with `RemoteViews` + generated bitmaps |
| `BootReceiver` / `TimeChangeReceiver` | Restore everything after a reboot, an app update, or a clock or timezone change |

## Project Structure

```text
Adhani/
├── android/app/src/main/
│   ├── kotlin/com/ki1lux/adhani/   # Native backend: services, receivers, workers, widget
│   └── res/                        # Widget & notification layouts, Adhan audio, icons
├── assets/                         # SVG icons, compass graphics, sound effects
├── lib/
│   ├── controller/                 # Thin wrappers over device APIs (location, compass)
│   ├── model/                      # Plain data classes
│   ├── providers/                  # Riverpod state (prayerTimesProvider is the main one)
│   ├── services/                   # On-device prayer calculator, timezone, config, logging
│   ├── theme/                      # The locked colour palette
│   ├── view/                       # Screens and shared widgets
│   └── prayer_alarm_scheduler.dart # The cross-cutting bridge into the native side
├── test/                           # Calculation, Qibla, layout and policy tests
│   └── visual/                     # Screenshot & store-artwork generators (not tests)
├── docs/                           # Offline-calculation validation
├── fastlane/metadata/android/      # Play listing: text, icon, feature graphic, screenshots
├── CLAUDE.md                       # Architecture & shared-storage contract
├── DESIGN_IDENTITY.md              # Locked visual identity
├── PRIVACY_POLICY.md
└── PLAY_STORE_CHECKLIST.md         # Release checklist
```

## Screenshots

| Home | Prayer times | Qibla | Adhan recording |
|:---:|:---:|:---:|:---:|
| <img src="fastlane/metadata/android/ar/images/phoneScreenshots/1_ar.png" width="200" alt="Home: the next prayer's countdown and the day's five times"> | <img src="fastlane/metadata/android/ar/images/phoneScreenshots/2_ar.png" width="200" alt="The day's prayer times"> | <img src="fastlane/metadata/android/ar/images/phoneScreenshots/3_ar.png" width="200" alt="Qibla compass telling you which way to turn"> | <img src="fastlane/metadata/android/ar/images/phoneScreenshots/4_ar.png" width="200" alt="Choosing the Adhan recording for a prayer"> |

These are the Play Store screenshots. `test/visual/store_assets.dart`
regenerates them from the real screens — see `PLAY_STORE_CHECKLIST.md` §6.

## Getting Started

### Prerequisites

- Flutter SDK **3.7.2+**
- JDK 17
- Android SDK — `minSdk 24`, `compileSdk`/`targetSdk 36`

### Run it

```bash
git clone https://github.com/ki1lux/Adhani.git
cd Adhani
flutter pub get
flutter run
```

No API keys or `.env` file are needed — prayer times are computed on-device,
and the one network service, Nominatim, is keyless.

> **Test background behaviour on a physical Android device.** Emulators
> don't reproduce the Doze and battery-optimisation behaviour this app is
> specifically built around, and that covers alarms, the countdown
> notification, boot recovery and the widget.

### Everyday commands

```bash
flutter analyze                       # static analysis (flutter_lints, clean)
flutter test                          # run the test suite
flutter build apk --release           # release APK
flutter build appbundle --release     # Play Store bundle

cd android && ./gradlew :app:compileDebugKotlin   # verify native changes
```

### Release signing

Release builds are signed from `android/key.properties`, which is **not** in
version control:

```bash
keytool -genkey -v -keystore ~/adhani-upload.jks \
        -keyalg RSA -keysize 2048 -validity 10000 -alias upload

cp android/key.properties.example android/key.properties   # then fill it in
```

Without that file the release build still succeeds but is signed with the debug
key and prints a warning — such a build cannot be uploaded to Google Play.
Full pre-launch steps are in [PLAY_STORE_CHECKLIST.md](PLAY_STORE_CHECKLIST.md).

## Privacy

Adhani has no accounts, no analytics and no ads, and the developer runs no
server. Prayer times are calculated on your device; your coordinates leave it
only to look up your city's name — from OpenStreetMap Nominatim, or Android's
own geocoder (Google) when Nominatim can't be reached. Location is never read in
the background, and the app works without the permission at all if you pick
your city by hand.

Full details: [PRIVACY_POLICY.md](PRIVACY_POLICY.md).

## Contributing

Issues and pull requests are welcome. Two things worth knowing first:

1. **Shared preference keys are a cross-language contract.** Change one on the
   Dart side and you must change it on the Kotlin side in the same commit — no
   compiler will catch a typo across that boundary. See CLAUDE.md.
2. **The visual identity is locked** in [DESIGN_IDENTITY.md](DESIGN_IDENTITY.md).
   Read it before any theming change.

Please make sure `flutter analyze` and `flutter test` are clean before opening
a PR. Nominatim's usage policy forbids search-as-you-type, so keep the city
search on explicit submit (`test/city_search_policy_test.dart` checks it).

## Credits

- Prayer-time calculation — [Adhan](https://github.com/batoulapps/adhan-java) by Batoul Apps (`adhan_dart`, `adhan2`)
- Hijri dates — Umm al-Qura, via [`hijri`](https://pub.dev/packages/hijri)
- Place names — [OpenStreetMap Nominatim](https://nominatim.openstreetmap.org/)
- Typeface — [Cairo](https://fonts.google.com/specimen/Cairo)
- Adhan recordings — from [aladhan.com/download-adhans](https://aladhan.com/download-adhans)
  (Islamic Network): Mishary Rashid Alafasy (two recordings), Ahmad
  al-Nafees, Hafiz Mustafa Özcan, and Mansour Al-Zahrani. (The Karl Jenkins
  recording and Alafasy's Dubai One TV recording were removed for v1: their
  rights sit with the recordings' publishers, beyond what the site's
  permission can cover.)
  <!-- Their own credits page states the recordings "own and retain their
       respective copyrights," which by itself isn't a redistribution grant —
       so permission to bundle them was asked for directly:
       https://community.islamic.network/d/264-permission-to-bundle-adhan-audio-in-a-published-free-android-app
       Confirmed by Islamic Network community staff (account "gokboru",
       replying to a question naming this app and package by name): "the
       files are available anyone to use as they see fit... There are no
       attribution requirements per se." Screenshot on file, dated 5 Aug
       2026. Consistent with a separate answer given to a different developer
       asking the same question in an earlier thread (account "meezaan", 8
       May 2026). -->

---

<div align="center">
  Made with Flutter &amp; Kotlin — by <a href="https://github.com/ki1lux">ki1lux</a>
</div>
