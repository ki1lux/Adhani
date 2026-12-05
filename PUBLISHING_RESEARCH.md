# Publishing Research — Adhani on Google Play

Evidence behind `PUBLISHING_MASTER_PLAN.md`. Each finding is labelled:

- **[Official]**: stated on a Google page linked here. Quoted where the wording matters.
- **[Community]**: reported by developers or third-party guides. Useful, but not policy. Many of these guides are written by companies selling tester services.
- **[Inference]**: our own reasoning where no source says it. Unconfirmed.

Researched 5 December 2026 (Phase 1, then re-checked in the Phase 1b
verification). Google's help pages show no "last updated" date, only
"©2026 Google". **Re-read the official page before each blocking step.**

---

## 1. Testing requirement for new personal accounts

### Official rule

Source: [App testing requirements for new personal developer accounts](https://support.google.com/googleplay/android-developer/answer/14151465?hl=en)

| Point | Google's wording / meaning |
|---|---|
| Who | "personal accounts created after November 13, 2023". Organisation accounts are not covered. Production and pre-registration stay disabled until the requirement is met |
| What | "a closed test for their app with a minimum of 12 testers who have been opted in continuously for at least 14 days" |
| When it is measured | At least 12 testers must be opted in **when you apply**, and opted in continuously for the **preceding** 14 days |
| Dropouts | "Testers who opt in, test for fewer than 14 days, and then opt out do not count toward the requirement." Opting back in needs a fresh 14 consecutive days |
| Instruction to testers | "Inform your testers that they need to remain opted in to your closed test continuously for at least 14 days." |
| Track | "You must run a closed test before applying to publish your app to production." Only a closed test is named |
| Application | Three sections: *About your closed test* (how hard recruiting was, tester engagement, feedback and how it was collected), *About your app* (audience, value, expected first-year installs), *About your production readiness* (changes made from the test, how you decided it was ready) |
| Review | "Review usually takes seven days or less, but can occasionally take longer." |
| Why more testing may be required | "fewer than 12 opted-in testers or insufficient tester engagement during the testing period" |

### What "continuously" means: established vs. not

- **Established [Official]:** the measure is being **opted in**. The clock is
  **per tester**: a dropout loses their own days, and the others keep theirs.
  So a dropout delays the date you can apply. It does not reset everyone.
  (Phase 1 of this file and PLAY_STORE_CHECKLIST §7 said a dropout "restarts
  the count". That was wrong and has been corrected.) Some third-party guides
  claim a drop below 12 resets the whole clock
  ([testerscommunity](https://www.testerscommunity.com/blog/google-play-closed-testing-requirements-2026)).
  The official wording doesn't support that.
- **Not established:** that testers must **install** the app, or **use it
  daily**. No official page says either. Daily use is **not** a formal
  requirement. What Google does say is that "insufficient tester engagement"
  can lead to more testing, and the application asks how testers engaged.
  Engagement therefore matters, but Google publishes no threshold or metric.
- **Not established:** whether leaving the **Google Group** counts as opting
  out. *[Inference]* Group membership controls who may join the test, so
  leaving the group very likely removes access. Ask testers to stay in the
  group.

### How testers join [Official]

Source: [Set up an open, closed, or internal test](https://support.google.com/googleplay/android-developer/answer/9845334?hl=en)

- A Google Account is required: "Users need a Google Account or a Google Workspace account to join a test."
- A closed test uses an email list or a Google Group. Group members "must join the group before opting into your test."
- "Each tester needs to opt in using the link." The link appears only once the release is "Published", and the first publish "can take several hours to become available."
- A user who opts into **internal** testing "is no longer eligible to receive an open or closed test". Keep your 12+ testers off the internal track.

### Developer experiences [Community]

- **Rejected for engagement.** Developers quote Google's notice that testers
  "were not engaged" and that they should test for another 14 days.
  ([Samsung forum](https://forum.developer.samsung.com/t/google-play-store-testing-and-rejection/41740),
  [MIT App Inventor](https://community.appinventor.mit.edu/t/googles-20-testers-requirement-now-only-12-14-testers-jun-2025/100767?page=3))
- **Updates during the test.** Developers report that tests with no new builds
  get rejected
  ([Samsung forum](https://forum.developer.samsung.com/t/applying-for-production/40753),
  [dev.to](https://dev.to/zmsoft/google-closed-testing-reject-you-need-to-think-about-how-to-get-testers-36hj)).
  This is consistent with the official question about "changes made from the test".
- **Recruit a buffer** of 15–20
  ([dev.to](https://dev.to/hangar/how-to-pass-google-plays-12-testers-rule-in-2026-without-getting-rejected-53ef)).
- **Tester count stuck at 0.** Testers opt in with an account other than the
  one on their phone, or join the group but never open the opt-in link
  ([dev.to](https://dev.to/appcircleuk/why-is-my-google-play-closed-testing-tester-count-not-going-up-stuck-at-0-or-below-12-4o9)).
- **Requirement history.** Several guides say it was 20 testers until
  11 Dec 2024. Not on Google's current page, and irrelevant now.
- **Reddit.** We found no r/androiddev thread that answers these questions.
  One developer reports their recruiting post there was removed
  ([dev.to](https://dev.to/ingrid_dev/how-to-find-12-testers-for-your-android-app-2o54)).
- **Google's community guide**
  ["Everything about the 12 testers requirement"](https://support.google.com/googleplay/android-developer/community-guide/255621488/everything-about-the-12-testers-requirement?hl=en)
  exists, but its body would not load in our fetch. **Read it in a browser
  before recruiting.**

## 2. Emulators and multiple devices

| Question | Finding | Basis |
|---|---|---|
| Can an emulator install a closed-test build? | Technically yes, with a "Google Play" system image, a signed-in account and the opt-in link. One guide describes opting in from an emulator's browser ([12-testers guide](https://12-testers-google-play.github.io/guides/can-you-use-android-emulators-for-google-play-closed-testing-12-testers/)) | Community |
| Do emulator testers count? | **No official statement exists.** Google's testing pages don't mention emulators. Third-party sources contradict each other: one says emulator opt-ins don't count and get flagged (same guide as above), another reads the rule as device-neutral ([primetestlab](https://primetestlab.com/blog/emulator-google-play-closed-testing)). Neither cites Google, and we found **no first-hand report** of an approval or rejection tied to emulators | Unconfirmed |
| Related official signal | Google's **developer** device check requires "any non-rooted **physical** Android mobile device" with Android 10+ ([14316361](https://support.google.com/googleplay/android-developer/answer/14316361)). This applies to the developer, not to testers, so it doesn't settle the question. It does show Google distinguishes physical devices where it cares | Official, adjacent |
| One person, many emulators or accounts | A tester base made of one person isn't 12 testers, and the application asks about their engagement and feedback. Ruled out as non-compliant. Community posts say Google detects identical devices and empty accounts | Inference + community |
| One tester, several phones | Testers are Google accounts, so one account counts once | Inference |
| Several real people's accounts on one shared phone | Each real person who opts in with their own account is a real tester. Their engagement will look like one device's | Inference |
| Tester leaves before 14 days | Doesn't count. Rejoining starts their 14 days again | Official |

**Conclusion.** The rule is confirmed with high confidence. Emulator
eligibility is unknown, so don't rely on it: it would only add risk, and
using emulators to make up the count is off the table anyway. Use emulators
for your own QA only.

## 3. Foreground services (Phase 1b)

### What the app declares [verified in the built bundle]

| Service | Type | Started from | Default | What it does |
|---|---|---|---|---|
| `AdhanAlarmService` | `mediaPlayback` | `PrayerAlarmReceiver`, fired by a `setAlarmClock` exact alarm | **On** for all five prayers (`adhan_enabled_*` defaults to `true`) | Plays the Adhan on the alarm stream (`USAGE_ALARM`), with a Stop notification |
| ~~`PrayerCountdownService`~~ | ~~`specialUse`~~ | **Removed 5 Dec (D2).** Replaced by `CountdownNotification`, a plain notification with a system chronometer. See §9 | — | — |

Geolocator's service is in the manifest with its FGS type stripped, and it is
never promoted to the foreground.

### Official rules

- **Types** ([service types](https://developer.android.com/develop/background-work/services/fgs/service-types)):
  `mediaPlayback` = "Continue audio or video playback from the background."
  `specialUse` = "Covers any valid foreground service use cases that aren't
  covered by the other foreground service types". Its subtype values "are
  reviewed when you submit your app in the Google Play Console."
- **Background-start exemptions** ([restrictions](https://developer.android.com/develop/background-work/services/fgs/restrictions-bg-start)):
  "Your app invokes an exact alarm to complete an action that the user
  requests". Also exempt: `BOOT_COMPLETED`, `MY_PACKAGE_REPLACED`,
  `TIMEZONE_CHANGED` and `TIME_CHANGED` broadcasts.
- **Android 15** ([behavior changes](https://developer.android.com/about/versions/15/behavior-changes-15)):
  `BOOT_COMPLETED` receivers may not launch `dataSync`, `camera`,
  **`mediaPlayback`**, `phoneCall`, `mediaProjection` or `microphone`
  services. `specialUse` is not on that list. The 6-hour limit applies only
  to `dataSync` and `mediaProcessing`.
- **Android 16** ([behavior changes](https://developer.android.com/about/versions/16/behavior-changes-16)):
  no FGS changes that affect us.
- **Play declaration** ([FGS requirements](https://support.google.com/googleplay/android-developer/answer/13392821)):
  apps targeting Android 14+ must declare every FGS type they use. For each
  type: a description, the impact if the task is deferred or interrupted, a
  demo video link, and a use case from a preset list. "All foreground service
  types are subject to review." For media playback, the video must show "a
  user starting video or audio playback", and "any automatic soundtracks that
  play when you open an app do not qualify."

### Assessment

**Adhan, `mediaPlayback`. Needed: yes. Technically compliant: yes. Policy risk: medium-low.**
- Sustained audio playback from the background is what this type is for. The
  service is never started from `BOOT_COMPLETED` (BootReceiver only starts the
  countdown), so the Android 15 restriction doesn't apply.
- The start is covered by the exact-alarm exemption ("an action that the user
  requests"). Without the exact-alarm permission the start fails, and the
  code falls back to a vibration and a notification (verified in code).
- **Risk:** the declaration video must show *a user starting playback*. The
  existing video shows the Adhan arriving at Dhuhr and being stopped, not the
  user turning it on. It also predates the notification redesign. And because
  the Adhan is on by default, "the user requested it" rests on the app's
  purpose (users install an Adhan app to hear the Adhan), not on an explicit
  choice. **Fix:** re-record the video to show the user enabling the Adhan for
  a prayer and choosing a sound, then the Adhan playing at that time and being
  stopped.
- **Alternative to know about:** the `systemExempted` type lists apps holding
  `SCHEDULE_EXACT_ALARM` that use an FGS to continue alarms. It is described
  as "reserved for system applications and specific system integrations". Not
  recommended without further research.

**Countdown, `specialUse`: resolved by D2 (option c), 5 Dec.** The service,
its `FOREGROUND_SERVICE_SPECIAL_USE` permission and its subtype property are
gone. The built APK requests no `SPECIAL_USE` (checked on the emulator,
`dumpsys package`). Only the `mediaPlayback` declaration remains. How the
replacement behaves, and its limits, are in §9.

### Android 17 background audio hardening (found in the 5 Dec smoke test)

At the Maghrib Adhan on the Android 16 emulator, the log showed
`AudioHardening focus request … would be ignored` and `background playback
would be muted … level: full`. The playback **was not** muted: the player was
`started`, `mutedState:none`, and the mixer track ran at −4.8 dB. Focus was
granted. So the hardening was **log-only** on that build.

[Official] [Background audio hardening, Android 17](https://developer.android.com/about/versions/17/changes/bg-audio):
- **All apps on Android 17:** background audio needs "a visible activity" or
  a foreground service not of type `SHORT_SERVICE`. Our `mediaPlayback`
  service meets this.
- **Apps targeting API 37:** a background app needs a foreground service
  *with while-in-use capabilities*. `level: full` in our log means exactly
  this condition is unmet: an alarm-started service doesn't get WIU. But
  Google waives it if the app "has been granted the exact alarm
  permission" and uses `USAGE_ALARM` streams. The Adhan does both, and
  without the permission it falls back to a vibration rather than audio.
- Blocked playback is "silenced", with no exception. The page gives no dates.
  Test: `adb shell cmd audio set-enable-hardening enable` (from Android 17
  Beta 3). `enable` ignores the alarm waiver, so it is a worst case.

**Assessment:** no impact on v1 (target 36). Before moving to target 37,
re-test the Adhan on Android 17 with the permission granted. Logged as a
follow-up in the master plan, phase 12.

## 4. Other requirements: verified status

| Requirement | Finding | Source | Adhani |
|---|---|---|---|
| Target API | New apps must target API 36 since 31 Aug 2026 | [11926878](https://support.google.com/googleplay/android-developer/answer/11926878?hl=en) | ✅ `targetSdkVersion 36` in the built bundle (aapt2, 5 Dec) |
| 16 KB page size | Required for new apps targeting 15+ since Nov 2025 | [page sizes](https://developer.android.com/guide/practices/page-sizes) | ✅ Every `.so` LOAD segment is aligned to 0x4000 or 0x10000 (llvm-readelf, 5 Dec) |
| Exact alarms | `USE_EXACT_ALARM` is restricted to alarm/timer and calendar apps and needs a declaration. `SCHEDULE_EXACT_ALARM` is user-granted and not described as restricted | [Permissions and APIs that access sensitive information](https://support.google.com/googleplay/android-developer/answer/13986130) (that section was **summarised, not read verbatim**; re-read before declaring). *Correction: Phase 1 cited answer/12253906, which is the Policy Deadlines page* | ✅ Only `SCHEDULE_EXACT_ALARM` in the bundle |
| Battery optimisation | The in-app entry opens the system list. No `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` permission | Verified in bundle | ✅ No declaration needed |
| Android developer verification | Play packages must be registered by 30 Sep 2026. Google auto-registered more than 99% of Play apps. Enforcement starts in BR, ID, SG and TH, and expands globally in 2027 | [blog, Jun 2026](https://android-developers.googleblog.com/2026/06/android-developer-verification.html), [16984799](https://support.google.com/googleplay/android-developer/answer/16984799) | ⏳ Check Console Home once the app exists |
| **Identity verification** | "You must verify your developer account before you can submit apps" | [10841920](https://support.google.com/googleplay/android-developer/answer/10841920) | ❓ You |
| **Device verification** *(missing from Phase 1)* | New personal accounts must verify access to a "non-rooted physical Android mobile device" (Android 10+) with the **Play Console mobile app** before making an app available | [14316361](https://support.google.com/googleplay/android-developer/answer/14316361) | ❓ You |
| **Contact email and phone verification** *(missing)* | One-time codes. The phone can be verified only after identity and device verification | [13628312](https://support.google.com/googleplay/android-developer/answer/13628312) | ❓ You |
| **Trader status, EU DSA** *(missing)* | New accounts must declare "immediately upon account creation". All accounts by 1 Feb 2027. A non-trader tells EEA/UK users that consumer-protection rights don't apply. A personal **trader** must show a phone number, and their **address is shown publicly**. Misdeclaring "to bypass verification" can lead to suspension. The page also says you can declare non-trader if you don't distribute in the EEA or UK | [17594752](https://support.google.com/googleplay/android-developer/answer/17594752) | ⛔ Yours to declare. Analysis in §7 |
| **What's public for a personal account** *(missing)* | "your legal name, your country … and your developer email address". The full address appears only if you monetise | [13628312](https://support.google.com/googleplay/android-developer/answer/13628312) | ℹ️ Know this before you create the account |
| **Health apps declaration** | "All developers that have an app published on Google Play must complete the Health apps declaration, including apps on closed testing". Answer "My app doesn't provide any health features" | [14738291](https://support.google.com/googleplay/android-developer/answer/14738291) | ⏳ Blocks the closed test too. Answer in §8 |
| Store graphics | Icon: "32-bit PNG (with alpha)", 512×512, ≤1 MB. Feature graphic: 1024×500 JPEG or 24-bit PNG, no alpha. 2–8 phone screenshots, sides 320–3840 px, ratio ≤2.3:1 | [9866151](https://support.google.com/googleplay/android-developer/answer/9866151) | ✅ Feature graphic and six 1080×1920 screenshots are correct. **Icon converted 5 Dec (D4):** now 512×512 RGBA, 16,958 bytes. Every RGB value is unchanged and the alpha is fully opaque (pixel compare), and a JPEG render matches the original byte for byte. Original kept in `design/store/icon-512-rgb-original.png` |
| July 2026 policy update | Geofencing FGS removal, SMS/call log, children's anonymous chat, earned-wage loans | [17134731](https://support.google.com/googleplay/android-developer/answer/17134731?hl=en) | ✅ None apply |

## 5. Intellectual property: the Adhan recordings

**Decision D3 (5 Dec): `adhan4` and `adhan5` removed.** The files are deleted
(`git rm`; recoverable from history), along with their entries in
`AdhanPlayer.getSoundResId` and the picker. The picker list now lives in one
place, `lib/services/adhan_sounds.dart`. A stored `adhan4` or `adhan5` choice
falls back to `adhan1` (Alafasy), and `test/adhan_sounds_test.dart` keeps the
list, `res/raw` and the Kotlin mapping in step. The emulator's picker shows 5
recordings. Store text now says "five" (both locales), screenshot 4 was
regenerated, and README's credits were updated.

**Licensing of the five that remain: verified as far as public sources go.**

| id | Reciter (picker) | Source on aladhan.com/download-adhans | Licence found |
|---|---|---|---|
| `adhan1` | Mishary Alafasy | Alafasy recording | None stated |
| `adhan2` | Ahmad al-Nafees | a1 | None stated |
| `adhan3` | Hafiz Mustafa Özcan | a2 | None stated |
| `adhan6` | Mishary Alafasy, «أذان آخر» | a7 "Another Adhan by Alafasy" | None stated |
| `adhan7` | Mansour Al-Zahrani | a11 | None stated |

- [Official, distributor] The aladhan credits say the audio files' owners
  "own and retain their respective copyrights". No licence (CC or otherwise)
  is published for any of them.
- [Distributor permission] On 5 Aug 2026, Islamic Network staff said the files
  are "available anyone to use as they see fit". The screenshot is on file,
  and the thread is [community.islamic.network/d/264](https://community.islamic.network/d/264-permission-to-bundle-adhan-audio-in-a-published-free-android-app).
  That page needs JavaScript and could not be re-read automatically. **Open
  it in a browser and save a PDF of it next to the screenshot.**
- [Inference] This is permission from the distributor, not a licence from
  the reciters or producers. No public source lets us verify the rights chain
  further. The remaining risk is a takedown complaint, not a review
  rejection. It is lower than for the two removed tracks, which were a
  commercial album track and a TV recording. Doing more would mean writing to
  the reciters, which is out of proportion for a free app.
- **Mapping caveat:** two of the ids map to the download page's
  numbering by reciter and name. `adhan1` versus a9 "Yet Another Adhan"
  (both Alafasy) was not matched by audio fingerprint. Either way, the
  reciter and the source are the same.

## 6. Open questions

1. ~~Account type and creation date~~: personal, about Aug 2026 (you, 5 Dec). Verification state: to inspect in the Console (§7, master plan phase 2).
2. Whether emulators count. No official answer. Not needed if you recruit real testers.
3. Whether the owner's own account counts as a tester. Undocumented. Don't count it.
4. The body of Google's community guide on the 12-tester requirement. Read it in a browser.
5. ~~Whether the Console refuses a 24-bit icon~~: moot, the icon is now RGBA.
6. Whether Play is available in Algeria for distribution: check play.google.com/supported-locations (§10).
7. Whether a non-trader may still distribute in the EEA: Google's page doesn't say (§7).
8. Chronometer behaviour past zero and on OEM skins: device tests C1–C8 (§9).

## 7. Trader status (EU Digital Services Act), re-checked 5 Dec

Source: [Trader status declaration, 17594752](https://support.google.com/googleplay/android-developer/answer/17594752).
Account facts from you: **personal** account, created **about August 2026**,
app **free with no ads and no in-app purchases**, **no EEA/UK distribution
planned**. Your preliminary choice is **non-trader**.

**Where it's declared [Official]**
- **Account level**: Play Console → *Manage account* (or Settings) →
  *Account details* → *About you*. The trader or non-trader answer is made
  here, once, for the whole account.
- **App level**: only *traders* then confirm, per app, under *App content*,
  that the app is offered in their trade. A non-trader has no per-app step.
- New accounts must declare "immediately upon account creation". Existing
  accounts have until 1 Feb 2027. The status can be changed later, and Google
  may ask you to confirm it.

**Who is a trader [Official]** Someone "acting for purposes relating to their
trade, business, craft or profession". Google's signals include paid apps,
in-app purchases, ads, transaction volume, a business set-up and a D-U-N-S
number. Google's page also allows declaring non-trader "if you don't
distribute apps in the EEA or UK".

**What each answer makes public [Official]**

| | Non-trader (personal account) | Trader (personal account) |
|---|---|---|
| Developer name, country | Public (already, for every personal account: legal name and country) | Public |
| Developer email | Public | Public |
| Phone number | Not shown | **Shown publicly** to EEA users, and everywhere from 1 Mar 2027 |
| Address | Not shown (shown only if you monetise) | **Shown publicly** |
| Extra steps | None | Self-certification that you comply with EU law, plus a link to terms |
| What EEA/UK users see | A notice that EU consumer-protection rights don't apply to the contract with you | Your trader details |

**Assessment [Inference, not legal advice]**
- On every signal Google lists, your facts point to non-trader: no price, no
  IAP, no ads, no business. Your choice is consistent with the page as
  written. Both of Google's routes to non-trader apply: you aren't acting in
  a trade, and you don't plan to distribute in the EEA or UK.
- **Uncertainty 1:** "trade, business, craft or profession" is a legal test
  under EU law. Google's page lists signals, not a definition. A free hobby
  app is the typical non-trader case, but if the app is ever part of
  professional activity (a portfolio for paid work, sponsorship, donations
  links), re-assess.
- **Uncertainty 2:** the page doesn't say whether a non-trader may later
  distribute in the EEA. It implies it's allowed (EEA users are then shown
  the "no consumer rights" notice). If you later add EEA countries, re-read
  the page first.
- **Uncertainty 3:** a misdeclaration can lead to suspension or termination.
  That risk is about declaring falsely to avoid verification. It doesn't
  attach to an honest non-trader answer that matches your activity.
- **Not done on your behalf:** you submit the declaration yourself (your
  instruction). Before submitting, open the page above again and check its
  date. Google has changed it several times in 2026.

## 8. Health apps declaration

Source: [Health apps declaration, 14738291](https://support.google.com/googleplay/android-developer/answer/14738291).
- [Official] Every app on Play must complete it, "including apps on closed
  testing". It sits in App content and blocks publishing the closed test.
- The listed categories are Activity and fitness, Nutrition and weight
  management, Period tracking, Sleep management, Stress management /
  relaxation / mental acuity, Medical (several), and Health research.
  Religious, prayer and dhikr apps are not mentioned.
- [Inference] Adhani has no health feature. Prayer times, the Adhan, Qibla,
  adhkar and tasbih aren't fitness, sleep or medical tracking, and the adhkar
  aren't presented as stress relief or meditation. **Answer: "My app doesn't
  provide any health features".** The only conceivable overlap, "relaxation /
  mindfulness", doesn't fit: the app makes no wellbeing claims (both store
  descriptions and `lib/` were searched for relaxation, stress, calm, health
  and their Arabic equivalents on 5 Dec: no matches).

## 9. The countdown notification without a service (D2), 5 Dec

**What was built.** `CountdownNotification.kt` replaces `PrayerCountdownService`.
It is a normal notification (channel `prayer_countdown_channel`, importance
low, ongoing, silent). Android draws its live timer: `setUsesChronometer(true)`,
`setChronometerCountDown(…)` and `setWhen(adhan)`. The content comes from
`PrayerWidgetProvider.compute` / `WidgetState`, the widget's own state machine,
so the notification, the widget and the app can't disagree. One
`setExactAndAllowWhileIdle` alarm (request code 7400) re-posts it at each
change: the Adhan, the end of the Iqamah window, and Isha + 35 min. At Isha +
35 it also recomputes the next day and re-arms all alarms (writer #3 in
CLAUDE.md). Callers that used to start the service now call `refresh`.

**Functionality kept**

| Before (service) | Now |
|---|---|
| Countdown to the next Adhan | ✅ Header chronometer counting down |
| Count-up in red during the Iqamah window (30 min, 15 after Maghrib) | 🟡 Header chronometer counts **up** from the Adhan, title «حان وقت صلاة …», caption «مضى على الأذان». **The red isn't shown on Android 16:** the code sets a red colour span, but SystemUI drew the caption in its usual grey in both the collapsed and expanded views (pixel sample on the emulator). The deleted service used the same mechanism (a `<font color>` span in a non-colorized standard notification), so its red was very likely dropped the same way. That is inferred, not re-tested. The app and the widget still show the red |
| Switch to tomorrow at Isha + 35 | ✅ Change alarm at Isha + 35, which also writes the new day's schedule |
| City and Hijri date | ✅ In the notification's subText (header row) |
| Comes back after reboot, update, time change | ✅ Same receivers, now calling `refresh` |
| Settings switch | ✅ `showCountdownNotification` / `hideCountdownNotification` |

**What changed, and the known limits**
- [Official] Android 14+ lets the user swipe away ongoing notifications that
  aren't foreground services, on an unlocked phone
  ([Android 14 behaviour changes](https://developer.android.com/about/versions/14/behavior-changes-all)).
  It comes back at the next change. The Settings switch turns it off for
  good. *Assessment:* acceptable. A user who swipes it away wanted it gone.
- [Official API] The timer is in the header, in the system's font and digits,
  not in the app's own text line. Under an hour it shows `MM:SS`.
- [Unconfirmed] What the header shows once a count-down passes zero before the
  re-post lands. The docs don't say. It happens only if the change alarm is
  late, which needs the exact-alarm permission to be denied. Device test C2.
- [Unconfirmed] OEM skins that hide or restyle the header `when`. The docs
  don't cover OEM behaviour, and no issue-tracker or community source was
  searched. Device test C8. If a skin hides it, the title still names the
  prayer and its time.
- [Observed, emulator] In the **collapsed** view the caption line's lower
  edge is clipped (the dots below Arabic letters are cut). The expanded view is
  fine. It's the system template, the old service used the same one, and it
  may be emulator-specific. Device test C9.
- [Official] Android 16 "Live Updates" (promoted ongoing notifications) need
  `POST_PROMOTED_NOTIFICATIONS` and a standard style. Not used. It would be an
  optional later improvement, not a requirement.

**Evidence**
- Unit tests: `CountdownNotificationTest` (6 cases: to-Adhan, Iqamah
  count-up, Maghrib's 15 min, Isha window → rollover, after rollover, no
  data), plus the existing `WidgetStateTest`. Kotlin 35/35 pass.
- Emulator (Android 16, release build, 5 Dec; details in PUBLISHING_PROGRESS).
  The posted notification has `showChronometer=true`,
  `chronometerCountDown=true`, `when` = Maghrib 17:35:00, and the title
  «المغرب 17:35». The shade shows the header timer ticking (07:58 → 07:45
  in 13 s). `dumpsys alarm` shows `ACTION_COUNTDOWN_BOUNDARY` at 17:35:01.

## 10. Distributing in Algeria only, without the EEA or UK

Sources: [Distribute to specific countries, 7550024](https://support.google.com/googleplay/android-developer/answer/7550024),
[Set up a test, 3131213](https://support.google.com/googleplay/android-developer/answer/3131213),
[supported locations](https://support.google.com/googleplay/android-developer/table/3541286).

- [Official] Countries are set **per track**. Production: *Production →
  Countries / regions*. Closed test: *Testing → Closed testing → (track) →
  Countries / regions*. The internal test has no country targeting.
- [Official] Testing tracks follow production's countries by default. A test
  track can be **unsynced** to have its own list.
- [Official] A tester's country is the one their Play account is registered
  in, not their location.
- [Not confirmed] That Algeria is a Play distribution country. The table page
  links to play.google.com/supported-locations, which wasn't fetched. Check
  it, or look for Algeria in the Countries / regions picker itself.
- **Avoid:** the 27 EU states (confirmed list: Austria, Belgium, Bulgaria,
  Croatia, Cyprus, Czechia, Denmark, Estonia, Finland, France, Germany, Greece,
  Hungary, Ireland, Italy, Latvia, Lithuania, Luxembourg, Malta, Netherlands,
  Poland, Portugal, Romania, Slovakia, Slovenia, Spain, Sweden). Also avoid
  Iceland, Liechtenstein and Norway, the rest of the EEA (from general
  knowledge; not re-fetched). The United Kingdom is separate from the EEA, and
  Play treats it separately.
- **Steps:** in *Countries / regions*, choose **Add countries / regions**,
  tick **Algeria only**, and save. Then read back the saved list before
  anything else (it should show one country / region). The exact button
  labels are from the help page, not from your console: confirm on screen. Repeat for the closed track if it's unsynced.
- **The catch with testers:** a tester whose Play account is registered
  outside Algeria (for example, family in France) can't install a test
  targeted at Algeria only. Either recruit testers registered in Algeria, or
  add their countries knowingly (which, for an EEA country, is EEA
  distribution — see §7 uncertainty 2).

## 11. Permission review (5 Dec)

Declared by `AndroidManifest.xml` after the change: 11, plus AndroidX's
internal `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`.

| Permission | Kept? | Why |
|---|---|---|
| `INTERNET` | Kept | City names (Nominatim, geocoder). flutter_qiblah also declares it |
| `ACCESS_FINE_LOCATION` / `ACCESS_COARSE_LOCATION` | Kept | `LocationController` asks for `LocationAccuracy.best`, and flutter_qiblah declares both itself, so removing ours wouldn't remove them |
| `POST_NOTIFICATIONS` | Kept | Adhan, countdown, adhkar reminders |
| `SCHEDULE_EXACT_ALARM` | Kept | Adhan on time, user-granted. No `USE_EXACT_ALARM` |
| `RECEIVE_BOOT_COMPLETED` | Kept | Re-arming after reboot. WorkManager declares it too |
| `WAKE_LOCK` | Kept | `AdhanAlarmService`. WorkManager declares it too |
| `VIBRATE` | Kept | Vibrate-only Adhan, tasbih, reader, Qibla |
| `FOREGROUND_SERVICE` | Kept | The Adhan service. WorkManager declares it too |
| `FOREGROUND_SERVICE_MEDIA_PLAYBACK` | Kept | The Adhan service's type |
| `ACCESS_NETWORK_STATE` | Kept | Declared by WorkManager 2.10.0 anyway; removing ours changes nothing |
| ~~`FOREGROUND_SERVICE_SPECIAL_USE`~~ | **Removed** | Its only user, the countdown service, is gone |

## 12. The seven staged deletions (5 Dec)

Each one was checked individually against HEAD and the working tree. Every one
was used at HEAD and is referenced nowhere now (word-match `git grep` over
code and resources). The release build links without them.

| File | Used at HEAD by | Replaced by |
|---|---|---|
| `res/layout/widget_prayer_times.xml` | HEAD's `PrayerWidgetProvider` and `prayer_widget_info.xml` | `widget_prayer_{small,square,medium,large}.xml` + preview |
| `res/drawable/ic_widget_{moon,sun,sunrise,sunset}.xml` (4) | The old widget layout | Nothing. The new widget layouts use no per-prayer images (checked: only background and rule drawables) |
| `res/layout/custom_notification_{big,compact}.xml` (2) | HEAD's `AdhanAlarmService` | `adhan_notification_*` layouts |

Plus, staged in this phase: `PrayerCountdownService.kt` (§9) and
`res/raw/adhan4.mp3`, `adhan5.mp3` (§5).
