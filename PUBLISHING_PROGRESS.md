# Publishing Progress — Adhani

Newest entry at the top. Log what was actually done and verified, not what was
planned. During the closed test, also log every tester report and the build
that answered it: the production-access questionnaire is written from this file.

---

## 5 December 2026 — Phase 2: release candidate (D1–D4)

### Your decisions and account facts
- D1 commit strategy approved. D2 replace the countdown service. D3 remove
  `adhan4`/`adhan5`. D4 RGBA icon.
- Account: **personal**, created **about August 2026**, so the 12-tester
  rule applies. Free, no ads, no IAP, no EEA/UK distribution planned.
  Preliminary trader status: **non-trader**. You submit it yourself.
- Your instruction: don't start the 12-tester process until the RC is ready.

### D2: countdown without a foreground service
- New `CountdownNotification.kt` (+ `CountdownNotificationReceiver`). Deleted
  `PrayerCountdownService.kt`. Every caller (Boot, TimeChange, PrayerUpdate
  worker, PrayerAlarmReceiver ×2, MainActivity bridge) now calls `refresh`.
  Bridge methods renamed `showCountdownNotification` /
  `hideCountdownNotification` (Dart updated). R8 keep rule swapped.
- Manifest: `FOREGROUND_SERVICE_SPECIAL_USE`, the service and its subtype
  property removed; the receiver added, not exported.
- Functionality kept: countdown, red Iqamah count-up, Maghrib's 15 min,
  rollover at Isha + 35 with the schedule rewrite, city/Hijri footer, Settings
  switch, reboot/time-change re-post. Limits (Android 14 swipe-away, header
  digits, past-zero if a re-post is late, OEM skins): PUBLISHING_RESEARCH §9.
- New `CountdownNotificationTest` (6 cases).

### D3: Adhan recordings
- `adhan4.mp3`, `adhan5.mp3` removed (`git rm`). Mapping removed from
  `AdhdanPlayer.kt`. New `lib/services/adhan_sounds.dart` is the single list.
  Stored ids that are no longer shipped resolve to `adhan1`.
  New `test/adhan_sounds_test.dart` (5 tests) ties the list, `res/raw` and
  the Kotlin mapping together.
- Store text "seven" → "five" (ar, en-US), README credits, screenshot 4
  regenerated.
- Licensing of the five that remain: distributor's permission only, no
  published licence (PUBLISHING_RESEARCH §5). The forum thread needs a
  browser to re-read. Not done: the Chrome extension wasn't connected.

### D4: store icon
- `fastlane/.../icon.png`: 512×512, RGBA, 16,958 bytes (≤1 MB).
  Pixel compare against the original: 0 RGB differences, 0 non-opaque alpha.
  `sips` JPEG renders of the old and new icon are byte-identical. Original kept
  at `design/store/icon-512-rgb-original.png` (14,714 bytes) and in history.

### Store artwork regenerated
- `store_assets.dart` (TZ=Africa/Algiers), flattened to 24-bit. Changed:
  `4_ar` (five reciters) and `1_ar`/`2_ar` (they show the real clock, now
  17:15 with a Maghrib countdown). `featureGraphic`, `3_ar`, `5_ar` and `6_ar`
  are pixel-identical to the previous ones.

### Permission review
- Removed only `FOREGROUND_SERVICE_SPECIAL_USE`. The rest are needed, or also
  declared by a library, so removing ours would change nothing (table in
  PUBLISHING_RESEARCH §11). Now 11 + AndroidX internal.

### The staged deletions
- All 7 original ones were used at HEAD, are unreferenced now, and were
  replaced by the new widget and Adhan-notification layouts (PUBLISHING_RESEARCH §12).

### Git
- Before committing, separated: **staged** = 10 deletions (7 old resources
  plus `PrayerCountdownService.kt`, `adhan4/5.mp3`); **unstaged** = 49
  modified; **untracked** = 58 incl. `AGENTS.md`.
- Commits on `release/1.0.0` (`main` untouched at `27603bb`):
  - `a029cae` chore: `.gitignore`, `ios/Podfile.lock` (2 files)
  - `24a0990` feature: app code, resources, assets, tests, the 10 deletions
    (91 files). Secret scan of the staged diff: clean.
  - docs/store commit: CLAUDE.md, DESIGN_IDENTITY, PLAY_STORE_CHECKLIST,
    PRIVACY_POLICY, README, the four PUBLISHING/RELEASE docs,
    REAL_DEVICE_TEST_PLAN, `fastlane/`, `test/visual/`, `design/store/`.
    Tagged `v1.0.0+1` (annotated, local only; not pushed).
- `AGENTS.md` left untracked (stale copy of CLAUDE.md).

### Tests (5 Dec, on the code of commit `24a0990`)
- `flutter analyze`: "No issues found!"
- `flutter test`: "+109: All tests passed!"
- Kotlin unit tests, forced rerun (`--rerun`, 17:34): 35 tests, 0 failures,
  0 errors (7 classes, incl. the new `CountdownNotificationTest`).

### Emulator smoke test of the current build (Android 16, API 36.1)
Release APK signed with the upload key, fresh install (uninstall first:
`install -r` over the old build silently kept it). Screenshots from the
emulator console. `screencap` returned stale frames headless.
- **Permissions:** 12 requested (our 11 + AndroidX's internal one); no
  `FOREGROUND_SERVICE_SPECIAL_USE` (`dumpsys package`).
- **Onboarding:** notification prompt → in-app location disclosure → system
  prompt with foreground-only options → Alarms & reminders page
  (`SCHEDULE_EXACT_ALARM` allowed). ✅
- **Prayer times:** first load timed out on the emulator's GPS (no fix for
  10 s; an emulator issue, the app showed its retry card). After streaming
  `geo fix`, retry loaded Algiers: 06:14 / 12:39 / 15:15 / 17:35 / 19:01.
  The city name «الجزائر» resolved a minute later. ✅
- **Countdown notification (new):** `id=2001`, importance low, ongoing,
  silent, `showChronometer=true`, `chronometerCountDown=true`, `when` =
  17:35:00, title «المغرب 17:35», caption «المتبقي على الأذان». The shade
  shows the header timer ticking (07:58 → 07:45 in 13 s). ✅
- **Alarms:** Adhan (`PrayerAlarmReceiver`, alarm clock), widget refresh, and
  the new `ACTION_COUNTDOWN_BOUNDARY` at 17:35:01, all exact
  (`exactAllowReason=permission`). Plus the existing pre-prayer reminder 4 min
  before (flutter_local_notifications). ✅
- **Sound picker:** 5 recordings, Alafasy selected by default. ✅
- **Real Maghrib Adhan at 17:35, app in the background:**
  `AdhanAlarmService` started as FGS (`types=0x2` mediaPlayback) via
  `ALARM_MANAGER_ALARM_CLOCK` at 17:35:00.2. MediaPlayer `started` on
  `USAGE_ALARM`, not muted, mixer track live. The countdown re-posted
  itself: «حان وقت صلاة المغرب 17:35», «مضى على الأذان», counting **up**
  (`chronometerCountDown=false`). The next change alarm was 17:50:01 (Maghrib
  + 15). Both notifications showed the same elapsed time (03:00). ✅
- **The Iqamah window's end, app in the background:** the 17:50:01
  change alarm re-posted the countdown as «العشاء 19:01», counting down. The
  next change alarm was armed for 19:01:01. ✅
- **Stop from the notification:** service gone, Adhan notification gone,
  player released. The countdown stays. ✅
- **Settings switch:** off removes the notification and cancels the pending
  change alarm (gone from the pending list). On brings both back. ✅
- **Found, not blocking:**
  - The red caption is drawn grey by SystemUI (both views). The old service
    very likely had the same issue (same mechanism; not re-tested). The
    collapsed caption line is clipped at the bottom. Device test C9.
  - Android 16 logged `AudioHardening … would be muted … level: full` (log
    only; playback was audible to the mixer). Android 17's rules: v1 (target
    36) is fine, and target 37 is covered by the exact-alarm waiver. Details in
    PUBLISHING_RESEARCH §3.
  - `Unhandled Exception: AppException(location)` logged by the first load's
    timeout (a `main.dart` listener). No crash. The UI showed its error card.
- **Not covered on the emulator:** audio itself (`-no-audio`), Doze, OEM
  skins, the widget on a home screen, reboot. Those are in REAL_DEVICE_TEST_PLAN.


### Release bundle (release candidate 1)
- Built 5 Dec 17:41 after `flutter clean`, in place, with the app code
  identical to `24a0990` (`git diff --quiet HEAD -- lib android pubspec.*
  assets`, no untracked files there). The docs commit and tag that follow
  change no build input (checked with `git diff --stat` between the two).
- `app-release.aab`, 64,627,708 bytes (73 MB before: the two recordings are
  gone), SHA-256 `73c1a06f1242fd9d77afb14b65b4b411d27e25e5a76d77bb10e475fba60770ef`.
- **Identity** (aapt2): `com.ki1lux.adhani`, versionCode 1, versionName
  1.0.0, minSdk 24, targetSdk 36, compileSdk 36.
- **Permissions:** 11 + `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`. No
  `FOREGROUND_SERVICE_SPECIAL_USE`. The manifest has no
  `PrayerCountdownService`. `CountdownNotificationReceiver` is present,
  `exported=false`. One FGS type: `mediaPlayback` (AdhanAlarmService).
- **Signing:** `jarsigner -verify` "jar verified". Certificate `CN=Adhani,
  OU=Android, O=ki1lux`, SHA-256 `BC:06:56:…:24:1B`, the same upload key as
  before.
- **Native libraries:** 9 `.so` (3 ABIs), LOAD alignment 0x4000 or 0x10000.
  Debug symbols, the R8 mapping and baseline profiles are in `BUNDLE-METADATA`.
- **Recordings:** `res/raw` holds `adhan1, 2, 3, 6, 7`.
- **Same code as the smoke-tested build:** the APK pulled from the emulator
  and this bundle have byte-identical `classes.dex`, `classes2.dex` and all 9
  native libraries (including `libapp.so` ×3, the Dart code). 42/44 assets
  are identical. The other 2 are the APK's copies of the baseline profile,
  which a bundle keeps in `BUNDLE-METADATA`.
- Backed up to the scratchpad as `app-release.rc1.aab`. **Not uploaded.**


### Not done, and why
- Play Console status inspection and the forum thread re-read: the Chrome
  extension wasn't connected. Your verification statuses remain unconfirmed
  (master plan phase 2 table).
- Nothing uploaded, declared, accepted, pushed or merged.

**Next action (you):** inspect the verification statuses, submit the trader
declaration, choose D6, back up the keystore. Then Console setup (phases 3–4)
with RC1. The closed test starts only after that.

---

## 5 December 2026 — Phase 1b: independent verification

### Git state
- 36 modified files, 52 untracked files (now including the new docs), and 7
  staged deletions. The staged deletions are the old widget layout, its 4
  icons and the 2 old notification layouts. `grep` finds no remaining
  reference to any of them.
- Secret scan of every changed or untracked text file (passwords, keys,
  tokens, private-key blocks, Google API keys): nothing found.
- Debug leftovers: `Log.d` calls only, and `proguard-rules.pro` strips them
  from release with `-assumenosideeffects`. No `print`, TODO or hard-coded
  test coordinates.
- `ios/Podfile.lock`: drops `connectivity_plus`, catching up with its removal
  from pubspec in `d22ff23`. Harmless.
- `AGENTS.md`: an untracked, stale copy of CLAUDE.md for another tool. Not
  part of the release.
- Nothing committed or discarded. The proposed strategy is in the master plan.

### Release bundle
- **Identity** (aapt2 on the bundle's manifest): `com.ki1lux.adhani`,
  versionCode 1, versionName 1.0.0, minSdk 24, targetSdk 36, compileSdk 36.
- **Permissions:** 12 declared plus
  `com.ki1lux.adhani.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` (added by
  AndroidX). FGS types: `mediaPlayback` (AdhanAlarmService) and `specialUse`
  (PrayerCountdownService). Geolocator's service has no type.
- **Signing:** `jarsigner -verify` reports "jar verified". The certificate is
  `CN=Adhani, OU=Android, O=ki1lux`, SHA-256
  `BC:06:56:98:17:BA:5E:AE:69:25:2E:6C:A8:1C:DD:86:1A:8B:1D:8E:CE:D9:C5:67:CC:B3:8D:C2:8C:41:24:1B`,
  identical to the `upload` PrivateKeyEntry in `~/adhani-upload.jks`. The
  password was read from `key.properties` straight into keytool, never printed.
- **16 KB:** LOAD alignment is 0x4000 or 0x10000 for all 9 `.so` files.
- **Metadata:** native debug symbols (3 ABIs) and the R8 mapping are bundled.
- **Built from the current source?** The 3 Dec bundle (SHA-256 `c1977cac…4d73`)
  was backed up to the scratchpad. Then `flutter clean` and a release rebuild
  in place produced `a3a883b3…9a21`. **479/480 entries are byte-identical**,
  including the Dart code (`libapp.so` ×3), the DEX, the manifest and the
  assets. The one difference is `dependencies.pb`: same size, same 118
  library coordinates, different order. **Conclusion: the 3 Dec bundle is the
  current working tree.**
- **Reproducible from a clean checkout?** Exactly the files a commit would
  contain (`git ls-files -co --exclude-standard`) were copied to a scratch
  folder and built there, without `key.properties`, so it was debug-signed.
  It built, and 475/480 entries matched. The differences were `libapp.so` ×3
  (same size; Dart embeds the absolute build path, and the in-place rebuild
  proves path is the only variable) plus two build-metadata files.
  **Conclusion: nothing the build needs lives in an ignored file except the
  signing config.** Verify again from the real commit once it exists.
- Toolchain: Flutter 3.41.9 stable (rev 00b0c91f06), AGP 8.11.1, NDK 27.0.12077973.
- Side effect: `build/` now holds the rebuilt bundle (`a3a883b3…`), which is
  equivalent to the 3 Dec one.

### Foreground services
- Confirmed both types in the built bundle. Read Google's FGS type,
  background-start, Android 15/16 and Play declaration pages.
- The Adhan (`mediaPlayback`) is the right type and starts via the
  exact-alarm exemption. Never started from `BOOT_COMPLETED`. **The existing
  declaration video doesn't show the user starting playback**, which Google's
  media-playback row asks for. Re-record it.
- The countdown (`specialUse`) runs by default and from boot. It is
  avoidable: the widget already counts down with a Chronometer and no
  service. Decision D2 is yours.
- Details: PUBLISHING_RESEARCH §3.

### Testing requirement (re-checked)
- 12 testers, 14 consecutive days, personal accounts created after 13 Nov
  2023: confirmed on Google's page.
- "Continuously" is per tester. A dropout loses only their own days.
  **Corrected** PLAY_STORE_CHECKLIST §7, which said a dropout "restarts the
  count".
- Daily use is **not** an official requirement. Engagement is assessed, but
  Google doesn't define it.
- Emulators: still no official statement, and the community sources
  contradict each other. Marked unconfirmed.

### Requirements missing from Phase 1 (now in the plan)
- Device verification with the Play Console app on a physical Android 10+
  phone.
- Contact email and phone verification.
- Trader status (EU DSA), due immediately for new accounts.
- What's public for personal accounts: legal name, country, developer email.
- The Health apps declaration is required for every app, closed tests included.

### Other findings
- Store icon is 24-bit with no alpha; Google's spec says 32-bit with alpha
  (D4). The other graphics and all text lengths are within spec (`sips`,
  character counts).
- Adhan recordings: two tracks (`adhan4` Karl Jenkins, `adhan5` One Dubai TV)
  carry IP risk despite the distributor's permission (D3).
- PLAY_STORE_CHECKLIST's emulator smoke test was of the 1 Dec build, before
  the Adhkar, widget and offsets work. Marked as such.
- Phase 1 cited the wrong page for the exact-alarm policy (12253906 is
  *Policy Deadlines*). Corrected to 13986130.

### Documents
- Created `REAL_DEVICE_TEST_PLAN.md`: about 50 procedures, none run yet.
- Rewrote PUBLISHING_RESEARCH, PUBLISHING_MASTER_PLAN and RELEASE_CHECKLIST.
  Corrected PLAY_STORE_CHECKLIST.

**Next action:** your answers on D1–D5 and the account details (B1). Then:
commit on `release/1.0.0`, rebuild and re-verify from the commit, and run a
release smoke test of the current build on the emulator.

---

## 5 December 2026 — Phase 1: audit and research

**Investigated**
- Repo state: `main` at `27603bb`. The working tree has 36 modified files and
  about 30 untracked ones: the Adhkar tab, the widget redesign, prayer offsets,
  the Adhan notification, and Kotlin and Dart tests.
- Build config (`android/app/build.gradle.kts`): applicationId
  `com.ki1lux.adhani`, compile and target SDK 36, minSdk 24, R8 and resource
  shrinking on, and release signing from `android/key.properties`.
- Signing: `~/adhani-upload.jks` and `android/key.properties` both exist, are
  mode 600, and are gitignored. Their contents were not read.
- Manifest: 12 permissions, none restricted. FGS types are `mediaPlayback` and
  `specialUse` (with subtype). Geolocator's location FGS type is stripped.
- Release bundle `build/app/outputs/bundle/release/app-release.aab` (3 Dec
  23:24, 73 MB) is newer than every source file.
- Existing release docs: PLAY_STORE_CHECKLIST.md (1 Dec, current) and
  PLAY_STORE_AUDIT.md (written for the old Aladhan-API branch).

**Verified**
- `flutter analyze`: no issues.
- `flutter test`: 104/104 passed.

**Researched** (details and links in PUBLISHING_RESEARCH.md)
- The 12-tester, 14-continuous-day closed-test rule is confirmed on Google's
  help page. It applies to personal accounts created after 13 Nov 2023.
- Emulators are not mentioned by Google. We found no first-hand evidence either
  way. Decision: don't use them to reach the count.
- Target API 36 for new apps (since 31 Aug 2026): met.
- Android developer verification: Play apps are registered automatically. Check
  Console Home.
- The July 2026 policy update has nothing that applies.

**Changed**
- `.gitignore`: added `/brag-output/`, a 413 MB folder of video renders that a
  blanket `git add` would have committed.
- Created PUBLISHING_MASTER_PLAN.md, PUBLISHING_RESEARCH.md,
  RELEASE_CHECKLIST.md and this file.

**Errors:** none.

**Next action:** answers from you on blockers B1 (account type, creation date
and verification status) and B2 (approval to commit the release tree). Then
rebuild the AAB from that commit and move to Console setup (phases 3–4) and the
closed track (phase 7).
