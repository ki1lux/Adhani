# Play Store Release Checklist — Adhani

**App:** Adhani (أذاني) · `com.ki1lux.adhani` · v1.0.0 (versionCode 1)
**Build this checklist describes:** `main` — prayer times computed on-device,
no prayer-time API. (The older Aladhan-API version is on the `aladhan-api`
branch; `PLAY_STORE_AUDIT.md` was written for it.)
**Last verified:** 1 December 2026, against a fresh release build. The bundle
itself was re-verified on 5 December 2026 (identity, signing, 16 KB, built from
the current tree), and again after the 5 December changes (countdown without a
service, five recordings, RGBA icon): a new emulator smoke test on Android 16
and a bundle built from the release commit. The evidence is in
`PUBLISHING_PROGRESS.md`.

Everything under "Done" was checked in a release build. Everything under "You
must do" needs you: a private key, a Play Console form, or a real phone.

---

## ✅ Done — verified on the release build

### The bundle

| Check | Result |
|---|---|
| `flutter build appbundle --release` | Builds (72.7 MB `.aab`; each device downloads only its own ABI slice) |
| `targetSdk` | 36 — Play's requirement for new apps since 31 Aug 2026 |
| 16 KB page size (required since Nov 2025) | Every `.so` in the bundle has 16 KB-or-larger LOAD alignment |
| Native debug symbols | Bundled (`libflutter.so.sym`) — no "missing debug symbols" warning |
| R8 mapping file | Bundled — crash reports deobfuscate in the Play Console |
| Merged permissions | 11 (5 Dec, after removing `FOREGROUND_SERVICE_SPECIAL_USE`), plus AndroidX's internal `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`; none restricted: no background location, no full-screen intent, no `USE_EXACT_ALARM`, no ad ID |
| Exported components | Only the launcher activity, the system-sent receivers and the widget; plugin ones are guarded by system permissions |
| Signing | Upload key (`CN=Adhani`), not the debug key — see §1 |
| `flutter analyze` / `flutter test` | Clean / all passing |

**Fixed in this pass — the release build did not build at all before it.** R8
stopped on `kotlinx.serialization.Serializable`, an optional dependency of
`kotlinx-datetime` (pulled in by the on-device calculation). A `-dontwarn` in
`android/app/proguard-rules.pro` fixes it; nothing at runtime needs the class.

### Smoke-tested on an emulator (Android 15, release build of 1 Dec)

This predates the Adhkar tab, the widget redesign, the Adhan notification
redesign and the per-prayer offsets. **Superseded** by the 5 Dec run on
Android 16 (PUBLISHING_PROGRESS, Phase 2): onboarding, times, the new
countdown notification, a real Adhan, stop, and the Settings switch.

- Launches, all four tabs render, nothing in the crash buffer.
- Countdown notification ran as a `specialUse` foreground service then; it is
  now a plain notification with a system chronometer (5 Dec, see below).
- Adhan alarms are armed as exact alarms and fire on time (clock moved forward
  to the alarm); the Adhan plays as a `mediaPlayback` foreground service.
- **Power button stops the Adhan** — both with the screen on (screen-off press)
  and with the screen off (screen-on press). A screen that was dark when the
  Adhan began is not woken by it.
- **Fresh install, signed with the upload key:** onboarding runs notifications
  → in-app location disclosure → system prompt (foreground-only options), then
  real Algiers times with all five Adhan alarms armed.

### Policy and privacy fixes made in this pass

- **The system location prompt could appear before the disclosure** — the
  order Play requires, reversed. On a fresh install, closing the notification
  prompt resumes the app, and the refresh that runs on resume asked for
  location itself; on a fast device it beat the disclosure to the screen. It
  would also have re-prompted on every resume anyone who answered "not now".
  Refreshes now only *check* the permission. The start-up flow and the
  «استخدم GPS» button — which now shows the disclosure first instead of
  failing silently — are the only places that ask.
  `test/location_permission_test.dart` guards it.
- **In-app location disclosure** now names both places coordinates can go:
  OpenStreetMap, and Android's own geocoder (Google) as its fallback. It used to
  name only OpenStreetMap. Play's User Data policy reviews exactly this text.
- **Data-sources dialog** no longer says coordinates are sent "only when you
  search" — the city-name lookup runs automatically.
- **`PRIVACY_POLICY.md` rewritten** for on-device calculation. It still said
  coordinates were sent to Aladhan to calculate prayer times and that a month
  of times was cached; neither is true on this branch.
- **City search no longer queries OpenStreetMap while you type.** Nominatim's
  usage policy lists client-side autocomplete among uses that are "strictly
  forbidden and will get you banned" — and a ban would break city names for
  every install at once. It now searches on the keyboard's search key or the
  magnifier, encodes the query properly, and shows "© مساهمو OpenStreetMap"
  under the results.

### Bugs found and fixed in this pass

- **Qibla instruction pointed the wrong way.** It read the plugin's
  anticlockwise angle as clockwise, so facing 38° in Algiers it said
  «أدر يسارًا 67°» while the Kaaba marker sat 67° to the *right*. Fixed and
  covered by `test/qibla_turn_test.dart`.
- **Qibla footer showed a meaningless angle** («القبلة 293°» in Algiers, changing
  as the phone turned). It now shows the real bearing from north (105°),
  matching the no-compass screen.
- **Adhan could pass in silence without exact-alarm permission.** Android 14+
  denies exact alarms to new installs by default; the inexact fallback alarm
  can't start a foreground service from the background, and the failure was
  only logged. It now falls back to the vibrate-mode alert (buzz +
  notification).
- **Home kept showing the old city** after you picked a new one, until the
  app restarted — Algiers' times captioned "Mountain View". It now follows the
  change (`test/home_location_tag_test.dart`).
- "Rate the app" now opens the Play app directly (`market://` added to
  `<queries>`); the sound dialog's title is spelled «إشعار», not «اشعار».

### Store listing — ready to upload

All under `fastlane/metadata/android/` (the layout `fastlane supply` uploads
from, and readable as plain files without it):

| Asset | File | Spec |
|---|---|---|
| App icon | `ar/images/icon.png` | 512×512, full-bleed square (Play applies its own mask) |
| Feature graphic | `ar/images/featureGraphic.png` | 1024×500, 24-bit, no alpha |
| Phone screenshots | `ar/images/phoneScreenshots/1_ar.png` … `6_ar.png` | 6 × 1080×1920 (9:16), 24-bit — meets the "4+ at 1080px" bar for promotion; 6 is the Adhkar reader |
| Title | `ar/title.txt`, `en-US/title.txt` | 29 and 28 of 30 chars |
| Short description | `ar/short_description.txt`, `en-US/…` | 69 and 71 of 80 |
| Full description | `ar/full_description.txt`, `en-US/…` | 1,300 and 1,759 of 4,000 |
| Release notes | `ar/changelogs/1.txt`, `en-US/…` | for versionCode 1 |

The screenshots are the real screens rendered by `test/visual/store_assets.dart`,
with prayer times from the app's own calculation for Algiers. Every feature line
in the descriptions was checked against the code. Make Arabic the listing's
default language; the English text is optional.

---

## 📋 You must do

### 1. Signing key — ✅ done, **back it up**

The upload key exists and `flutter build appbundle --release` signs with it:

| | |
|---|---|
| Keystore | `~/adhani-upload.jks` (PKCS12, alias `upload`, RSA 4096, valid until 2054) |
| Password | in `android/key.properties` — gitignored, readable only by your user |
| Certificate | `CN=Adhani, OU=Android, O=ki1lux` |
| SHA-256 | `BC:06:56:98:17:BA:5E:AE:69:25:2E:6C:A8:1C:DD:86:1A:8B:1D:8E:CE:D9:C5:67:CC:B3:8D:C2:8C:41:24:1B` |

New apps always use Play App Signing: Google holds the key that signs what
users install, and this one only signs your uploads. On the first upload keep
the default, **"Use a Google-generated key"**. If this key is ever lost, Play
support can reset it — but that takes days, so:

- [ ] Copy `~/adhani-upload.jks` **and** `android/key.properties` to a password
      manager or an encrypted drive — somewhere other than this Mac
- [ ] Never commit either (both are already gitignored)

### 2. Privacy policy URL — ✅ live

`https://github.com/ki1lux/Adhani/blob/main/PRIVACY_POLICY.md` — the link the
app opens from Settings — now serves the on-device policy: this branch was
merged into `main` and pushed, and the URL was checked signed out.

- [ ] Enter the same URL in Play Console → App content → Privacy policy

### 3. Data safety form — **blocking**

Must agree with the policy and the app's network traffic. Answers for this
build:

| Question | Answer |
|---|---|
| Does your app collect or share any of the required user data types? | **Yes** |
| Is all data encrypted in transit? | **Yes** (HTTPS only) |
| Account creation | **My app does not allow users to create an account** |
| **Location → Approximate** and **Precise** | Collected: **Yes**. Shared: **Yes** (OpenStreetMap; Google via Android's geocoder) |
| …processed ephemerally? | **No** — the services that receive it keep their own logs; "ephemeral" would be a claim about them you can't make |
| …required or optional? | **Optional** — the app works with a manually chosen city |
| …purpose | **App functionality** only |
| **App activity → In-app search history** | Collected: **Yes** (a typed city name goes to OpenStreetMap). Shared: **No** — the user starts the search and expects the lookup. Optional; app functionality |
| Everything else | **Not collected** — no personal info, identifiers, analytics, crash logs or ads |

### 4. Foreground-service declarations — **blocking**

Play Console → App content → **Foreground service permissions**. The declaration needs a
short description and a video link (an unlisted YouTube clip is fine).

- **`FOREGROUND_SERVICE_SPECIAL_USE`: no longer needed (5 Dec).** The
  countdown notification is now a plain notification whose timer Android
  ticks itself (`CountdownNotification.kt`); the permission and the service
  are gone from the manifest. Only one declaration remains.

- [ ] **`FOREGROUND_SERVICE_MEDIA_PLAYBACK`** — the Adhan. Suggested text:

  > Plays the recorded call to prayer at the prayer time the user scheduled, on
  > the alarm audio stream. It is shown as a notification with a stop control,
  > can be stopped with the volume or power buttons or by swiping the
  > notification away, and stops when the recording ends.

- [ ] Upload the Adhan video to YouTube as *Unlisted* and paste the link
      into the declaration. The two videos in **Desktop → «Adhani - Play
      Console videos»** were recorded on the 1 Dec build: the countdown one is
      obsolete (no declaration needs it now), and the Adhan one shows the
      Adhan arriving at Dhuhr and stopped from its notification. They are silent (the emulator records no audio) — if a
      reviewer asks to hear the Adhan, record it on your phone with Android's
      screen recorder, which captures device audio.
- [ ] **Re-record the Adhan video before declaring.** Google's media-playback
      row asks the video to show "a user starting video or audio playback"
      ([FGS requirements](https://support.google.com/googleplay/android-developer/answer/13392821)).
      The current clip starts with the Adhan already arriving, and it predates
      the notification's redesign. Record on a real phone, with audio: the
      user turning the Adhan on for a prayer and choosing a sound, the Adhan
      playing at that time, and the Stop button. The countdown clip can stay
      unless decision D2 in `PUBLISHING_MASTER_PLAN.md` changes the countdown.

### 5. Other App content declarations

- [ ] **App access**: all functionality available without special access (no login)
- [ ] **Ads**: No
- [ ] **Advertising ID**: No (the app doesn't declare `AD_ID`)
- [ ] **Content rating**: category "All Other App Types"; every content
      question is No → expect Everyone / PEGI 3
- [ ] **Target audience**: 13+ age groups. Including under-13 puts the app
      under the Families policy and its extra review, for no benefit here
- [ ] **News app**: No · **Government app**: No · **Financial features**: None
- [ ] **Health apps declaration**: "My app doesn't provide any health features".
      Required for every app, closed tests included
      ([14738291](https://support.google.com/googleplay/android-developer/answer/14738291))
- [ ] **Store settings**: category **Lifestyle**; contact email
      `khalilbenfiala001@gmail.com`

### 6. Store listing

- [ ] Upload the files from `fastlane/metadata/android/` (table above), Arabic as
      the default language
- [ ] To regenerate the artwork after a UI change:

  ```bash
  TZ=Africa/Algiers STORE_DIR=/tmp/adhani-store \
    flutter test test/visual/store_assets.dart   # exits non-zero; check the "wrote" lines
  python3 - <<'EOF'
  from PIL import Image
  import glob
  for src in glob.glob('/tmp/adhani-store/**/*.png', recursive=True):
      im = Image.open(src).convert('RGBA')
      bg = Image.new('RGBA', im.size, (5, 19, 31, 255))
      name = src.replace('/tmp/adhani-store/', '').replace('.png', '_ar.png') \
          if 'phoneScreenshots' in src else src.replace('/tmp/adhani-store/', '')
      Image.alpha_composite(bg, im).convert('RGB').save(
          f'fastlane/metadata/android/ar/images/{name}', optimize=True)
  EOF
  ```

### 7. Closed test before production — **blocking for new personal accounts**

If your developer account is a **personal** account created after
13 November 2023, Play won't let you apply for production until a closed test
has run with **at least 12 testers opted in for 14 continuous days**.
Organisation accounts are exempt.

- [ ] Create a Google Group (groups.google.com) for testers, and add the group's
      address as the closed test's tester list — people then join the group
      instead of you collecting emails
- [ ] Create a closed-testing track and upload the signed `.aab` to it
- [ ] Invite 15 or more people, not exactly 12. Each tester's 14 days are
      counted separately: one who opts out before day 14 doesn't count, and
      if they rejoin, their own 14 days start again. A buffer keeps you at 12
      or more without waiting. Message below — fill in the two links
- [ ] Then apply for production access (Dashboard), answering the questions about the test

Invitation (Arabic):

> السلام عليكم،
> أعمل على تطبيق «أذاني» لمواقيت الصلاة والأذان واتجاه القبلة، وأحتاج إلى
> مساعدتك في تجربته قبل نشره على Google Play؛ إذ تشترط Google أن يجرّبه 12 شخصًا
> على الأقل مدة 14 يومًا متتالية.
> 1. انضمّ إلى مجموعة المختبرين من حساب Google الذي تستخدمه على هاتفك: [رابط المجموعة]
> 2. افتح رابط الاختبار من الحساب نفسه واضغط «Become a tester»، ثم نزّل التطبيق: [رابط الاختبار]
> 3. أبقِ التطبيق مثبّتًا 14 يومًا على الأقل، واستخدمه كما تشاء.
> ملاحظاتك تهمّني: khalilbenfiala001@gmail.com — جزاك الله خيرًا.

Invitation (English):

> I'm getting my prayer-times app, Adhani, ready for Google Play, and Google
> requires at least 12 people to test it for 14 days in a row first. Could you
> help?
> 1. Join the testers' group with the Google account on your phone: [group link]
> 2. Open the test link with the same account, tap "Become a tester", and install the app: [test link]
> 3. Keep it installed for at least 14 days.
> Feedback is very welcome: khalilbenfiala001@gmail.com. Thank you!

### 8. Physical-device testing — **do not skip**

The emulator run above covers the release build and the alarm path, but
CLAUDE.md is right that emulators don't reproduce Doze or OEM battery killers.
On a real phone:

- [ ] Adhan sounds on time with the app **killed**, and in **Doze** (leave the
      phone idle, or `adb shell dumpsys deviceidle force-idle`)
- [ ] Power button stops it with the screen on and with the screen off
- [ ] Adhan notification: Stop works from the heads-up and from the lock
      screen, and swiping the notification away stops the Adhan. A volume
      key stops it too — but Android only reports a press that changes the
      volume, so a press at the end of the range (down at the lowest, up at
      the highest) doesn't. The emulator, which has no audio device, can't
      test the volume keys at all
- [ ] Alarms survive a **reboot**
- [ ] Home-screen widget: rolls over to the next prayer on time, counts up
      in red for the Iqamah window after an Adhan, and still opens the app
      from anywhere on the card. Try it at 4x2, 4x1 and 2x2 — each size has
      its own layout
- [ ] Countdown notification stops when switched off in Settings
- [ ] **Deny "Alarms & reminders"**, turn the countdown off, and check that a
      prayer still produces at least a vibration and a notification
- [ ] Deny location: prayer times still appear for a hand-picked city
- [ ] City search: results appear only after pressing search, not while typing
- [ ] Qibla: the instruction turns you toward the Kaaba marker, not away from it
- [ ] TalkBack walk-through of all five tabs; largest font size on a small phone
- [ ] Adhkar: switch on the morning and evening reminders and check they
      arrive ~20 min after Fajr / Asr with the app killed, and that tapping
      one opens the right adhkar. The tasbih and the reader's counter should
      give a light tick per tap and a firmer one when a round completes —
      the emulator has no vibration motor to check that on

### 9. Adhkar texts — have them proofread

`assets/adhkar/adhkar.json` follows Hisn al-Muslim's chapters 1 (waking),
25 (after the salam), 27 (morning and evening) and 28 (sleep). Every text was
checked word by word against the book's text published by hisnmuslim.com
(vowel marks aside), and the counts and order follow the book. Every
morning/evening, after-prayer, sleep and waking entry in those chapters is
in the app. Where the book's own editions differ, the app does this:

- The Quls after prayer: once, and three times after Fajr and Maghrib (the
  English edition says so; the Arabic one says only "after every prayer").
- «لا إله إلا الله وحده … اللهم لا مانع لما أعطيت»: once, with a note that
  the Arabic edition marks the opening tahlil «ثلاثاً».
- «اللهم قني عذابك يوم تبعث عبادك»: once, as both editions have it. The
  narration in Abu Dawud is reported to say three times — check it.

The sources shown under each dhikr are the book's references in short form,
and the vowelling is the app's own (the book's text is in the older imla'i
spelling). A religious text in a public app should still be proofread by
someone qualified before release.

- [ ] Proofread every text, count and source in `adhkar.json` against a
      printed Hisn al-Muslim and the mushaf; fixes go in that file only
      (`flutter test test/adhkar_data_test.dart` re-checks its shape)

### 10. Release

- [ ] Every later upload needs a higher versionCode — bump `version:` in
      `pubspec.yaml` (e.g. `1.0.1+2`) and `AppConfig.version` together
- [ ] Read the **pre-launch report** on the closed-test build before applying
      for production
- [ ] Start production with a staged rollout (10–20%)

---

## Optional polish (not blocking)

- [ ] The Android 12+ launch splash is plain navy (its icon resource is
      transparent). Adding the icon there would make it jump when Flutter's own
      animated splash takes over, so leaving it is a reasonable choice.
- [ ] Delete `assets/audio/adhan1-3.mp3` and `assets/Vector1.svg` from the repo —
      not bundled, ~7.7 MB of dead weight in the working tree only.
- [ ] `assets/Vector.svg` is 740 KB; an SVG optimiser would shrink the download.
