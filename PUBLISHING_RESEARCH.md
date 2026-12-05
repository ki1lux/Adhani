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

## 5. Intellectual property: the Adhan recordings (re-assessed 5 Dec)

**Status:** the five shipped recordings are kept **provisionally**. They have
the **distributor's consent**. They are **not copyright-cleared and not
licensed**: the copyright holders (the mu'adhins, per Islamic Network's
staff) have given no authorisation. Karl Jenkins and Dubai One TV are
excluded. This is not legal advice. The evidence is archived in
`docs/evidence/islamic-network/`.

### 5.1 The evidence

**E1. Your permission request: [thread 264](https://community.islamic.network/d/264-permission-to-bundle-adhan-audio-in-a-published-free-android-app).**
- **Question** (you, 5 Aug 2026 20:35 UTC). It names Adhani and
  `com.ki1lux.adhani`, and describes the use:
  - a free app, no ads, no IAP;
  - all **seven** recordings bundled in the APK, not streamed;
  - offline playback via AlarmManager;
  - published on Google Play.

  It quotes the credits page ("own and retain their respective copyrights")
  and asks (a) whether you may include them and (b) what attribution is
  wanted.
- **Answer** (`gokboru`, forum groups **Admin + Staff**, 6 Aug 2026 10:06
  UTC): "The files are available anyone to use as they see fit, but yes, the
  reciters still retain their copyrights." And: "There are no attribution
  requirements per se."
- **Your follow-up** (5 Dec 2026 17:12 UTC) asks whether the permission
  covers redistribution, and whether any recording has its own restrictions.
  It was **unanswered** when this was written.
- Archived from the forum's public API on 5 Dec 2026 17:31 UTC, in
  `docs/evidence/islamic-network/raw/` (with SHA-256 manifest). Your
  screenshot of the reply is a second copy. *Its file location is still to
  be recorded (§5.5).*
- The same day as the reply, commit `498fac1` (6 Aug 2026, "get permision to
  use adhan audio") replaced `adhan1–3` and added `adhan4–7`.

**E2. Other staff answers in the same forum.** Read via the API on 5 Dec.
Staff = the Admin + Staff accounts `meezaan` and `gokboru`.

| Thread | Date | Staff statement (short quotes) |
|---|---|---|
| [232](https://community.islamic.network/d/232-request-to-use-your-adhan-audio-in-a-non-commercial-islamic-app) | 8–9 May 2026 | Bundling in a free app: "It is permitted and there are no conditions per se." Pressed on bundling and Play/App Store distribution, the "yes" stands; the CDN rate limit is irrelevant if bundled |
| [255](https://community.islamic.network/d/255-permission-to-bundle-an-adhan-audio-file-in-our-android-app-nurafiq) | 16 Jul 2026 | Bundle offline? / attribution? / redistribution restrictions? → "Yes." / "No." / "No." |
| [256](https://community.islamic.network/d/256-audio-licensing-query-for-azan-pro-app) | 17 Jul 2026 | "The files are public domain - the copyright, nonetheless, belongs to the mu'adhins." |
| [296](https://community.islamic.network/d/296-adhan-audio-licensing-inquiry-following-your-quran-recitation-licensing-model) | 30 Sep 2026 | "The Adhan files are also sourced from the public domain." "There is really no other information we can provide about them from a legal perspective." |
| [326](https://community.islamic.network/d/326-permission-to-bundle-four-adhan-recordings-in-a-free-app-quran-azkar) | 27 Oct 2026 | About a9, a1, a2, a11 (four of ours): "we cannot give any written confirmations"; "the adhans are not copyrighted to us, so there is no permission for us to grant." |
| [337](https://community.islamic.network/d/337-permission-and-credit-for-bundling-adhan-audio) | 9 Nov 2026 | "the copyrights for those files belong to the reciters - we cannot grant permission for their usage". "public domain files in theory, so you may do with them as you please", but the reciters "can come and ask you to remove them if they think your use is improper." |
| [340](https://community.islamic.network/d/340-permission-to-bundle-a-short-adhan-clip-a4mp3-in-the-fitdeen-android-app) | 9 Nov 2026 | About a4: "We cannot give permission as we are not copyright holders." "If you want express permission, you'll have to reach out to One TV or Mishary Al Afasy himself." |
| [319](https://community.islamic.network/d/319-adhan-recordings-who-are-the-muezzins-and-confirmation-of-use) | 26 Oct 2026 | Asked who the muezzins are and where the recordings were made: points to the list in aladhan.com's `/play` player. No provenance given |

No staff answer mentions a3 (Karl Jenkins) at all. Thread 335, which asks
about a1 and a4, has no staff reply.

**E3. The site.** The [credits and terms page](https://aladhan.com/credits-and-terms)
credits the reciters, and credits Karl Jenkins for "The adhan from *The Armed
Man: A Mass for Peace*". It says that all audio files "own and retain their
respective copyrights". There is no licence (CC or other) on any page.
Islamic Network's general T&C has no content-licensing clause.

**E4. The files themselves.** Verified 5 Dec.
- All seven files the app shipped are **byte-identical** to
  `cdn.aladhan.com/audio/adhans/*`: each CDN ETag equals the local MD5, and
  the sizes match (header requests).
- For the **five shipped in RC1**, SHA-256 matches at three points: the CDN
  original (streamed and hashed, not saved), the file in git at tag
  `v1.0.0+1`, and the entry inside RC1's bundle. The table is in
  `docs/evidence/islamic-network/README.md`. The mapping therefore rests on
  content, not on file names.
- Mapping: `adhan1`=a9, `adhan2`=a1, `adhan3`=a2, `adhan4`=a3, `adhan5`=a4,
  `adhan6`=a7, `adhan7`=a11.
- Embedded tags, by file:
  - `adhan4` (a3) is tagged album "The Armed Man: A Mass For Peace", title
    "Call To Prayers", track 02, year 2001, artist Karl Jenkins, with
    cover art. That is a track from a commercial CD release.
  - `adhan5` (a4) carries a `dash` container brand, typical of audio
    extracted from a streamed video.
  - `adhan6` (a7) was transcoded from an MP4 file dated 2011.
  - The others carry only encoder tags (no source).

### 5.2 Four different things, kept apart

| | Question | Answer for the five shipped recordings | Basis |
|---|---|---|---|
| **1. Islamic Network's consent** | Does the distributor object to our use? | **No objection, in writing.** Specific to Adhani and the use: bundled, offline, free, Google Play. No attribution condition | E1 (thread 264, post 1106); consistent with 232, 255 |
| **2. Copyright ownership** | Who owns the rights in each recording? | **The mu'adhins/reciters**, per the distributor's staff. **Not** Islamic Network. Who owns the sound recordings themselves (a producer or broadcaster?) isn't known, because no provenance is published | E1 ("reciters still retain their copyrights"); 256, 337, 340 |
| **3. Authorisation from the copyright holders** | Has any rights holder authorised the use? | **No.** None has been asked or has answered. Islamic Network says it cannot grant permission on their behalf ("there is no permission for us to grant") and won't give written confirmations | 326, 337, 340 |
| **4. Google Play's requirement** | What does Google require of us? | **Rights to distribute third-party material.** The developer warrants it in the Distribution Agreement. Items 1–3 don't fully meet it | See below |

**Google Play's requirement [Official].**
- [Developer Distribution Agreement](https://play.google/developer-distribution-agreement.html):
  - **§11.2:** you warrant that you have "the right to distribute the
    third-party material in the Product". You must not submit third-party IP
    unless you own the rights or have permission from their rightful owner.
  - **§14.1(b):** you indemnify Google against IP claims.
  - **§8.2:** you may remove a product over an infringement allegation, and
    must notify Google when you do.
- [Intellectual Property policy](https://support.google.com/googleplay/android-developer/answer/9888072):
  - Content must be your own, or you must have "the necessary licenses and/or
    permissions".
  - Developers "may be required to provide evidence of their rights".
  - Advice: obtain written documentation or a licence for any third-party IP.
- [Account page](https://support.google.com/googleplay/android-developer/answer/9023898):
  - App removals, suspensions and warnings all "count as strikes".
  - Multiple or egregious violations can terminate the account.
  - Google need not warn before suspending.

**What follows [inference].** Islamic Network's consent is real and
documented, but it is permission from the distributor, not from the
"rightful owner" named in §11.2. By publishing with these five recordings
you give the §11.2 warranty **without rights-holder authorisation behind
it**. That is the residual risk, stated plainly.
- How likely is a problem? Nothing indicates a complaint so far. These are
  widely circulated recordings. Staff describe the reciters' likely course
  as asking for removal.
- How bad would one be? An upheld complaint is a strike on a new account.

**Not to do:** submit Islamic Network's statement through Google's
[advance-notice form](https://support.google.com/googleplay/android-developer/answer/6320428)
as "documentation proving that you have permission". It doesn't prove
permission from the rights holders. Presenting it that way would overstate
it. Keep it ready to show **honestly for what it is**: the distributor's
consent, if Google asks.

**Other points the evidence leaves open**
- **"Public domain"**: staff use the phrase in the same sentences that say
  the reciters own the copyright. It has no legal weight here.
- **Provenance**: where each file was obtained isn't stated anywhere.
- **Layers of rights**: performance, sound recording and published work.
  None is addressed for any file.

### 5.3 Recording by recording

| id (CDN) | Recording | Evidence specific to it | Classification |
|---|---|---|---|
| `adhan1` (a9) | Alafasy, "Yet Another Adhan" | Distributor consent (E1, E2: 326 names a9). Source not stated. Alafasy's own app is "© Alafasy Berhad", a company, so the rights holder is active [inference] | **Distributor consent only.** Retained provisionally; not copyright-cleared |
| `adhan2` (a1) | Ahmad al-Nafees | Distributor consent (E1, E2: 326 names a1). Source not stated | **Distributor consent only.** Retained provisionally; not copyright-cleared |
| `adhan3` (a2) | Hafiz Mustafa Özcan | Distributor consent (E1, E2: 326 names a2). Source not stated | **Distributor consent only.** Retained provisionally; not copyright-cleared |
| `adhan4` (a3) | Karl Jenkins, *The Armed Man* | The file is a track from the 2001 commercial album (its own tags). Three layers: the label's sound recording (editions credited to Virgin / EMI Classics / Decca; sources conflict), the muezzin's performance (not named in any source found), and the work as published in Jenkins' score (Boosey & Hawkes publishes it). The adhan text and call are traditional, but the recording isn't. The distributor disclaims rights, and staff never addressed a3 | **Rights unclear / do not include** |
| `adhan5` (a4) | Alafasy, Dubai One TV | Staff, for this file: "reach out to One TV or Mishary Al Afasy himself". A broadcaster's recording, apparently extracted from video (E4) | **Rights unclear / do not include** |
| `adhan6` (a7) | Alafasy, "Another Adhan" | Distributor consent (E1). Transcoded from a 2011 MP4 (E4), so possibly from a video; origin unknown | **Distributor consent only.** Retained provisionally; not copyright-cleared. Provenance weakest of the five |
| `adhan7` (a11) | Mansour Al-Zahrani | Distributor consent (E1, E2: 326 names a11). Source not stated | **Distributor consent only.** Retained provisionally; not copyright-cleared |

All five also fall under **"additional confirmation required"** for full
clearance: only the reciter, or whoever holds the recording, can give it. You
have decided to ship them provisionally without it (5 Dec). §5.4 states the
risk.

### 5.4 Release decision (yours, 5 Dec): five provisionally, two excluded

- **Retained provisionally in RC1:** `adhan1, 2, 3, 6, 7`. The basis is the
  distributor's specific written consent and the absence of any sign of a
  label or broadcaster. They are **not** cleared: §5.2's warranty gap
  applies.
- **Excluded:** `adhan4` (Jenkins: a commercial album track by its own tags)
  and `adhan5` (One TV: staff point to One TV and Alafasy as the people to
  ask). Positive evidence of another rights holder, and no authorisation.
- **Residual risk, documented:** a rights holder (a reciter, or a producer
  unknown to us) can complain to Google at any time.
  - **Possible outcomes:** removal of the app or update until it's fixed;
    a strike on the account; with repetition, account termination.
  - **We could also be asked** for evidence we don't have: rights-holder
    authorisation.
- **Response plan, if a complaint or a removal request arrives:**
  1. Ship an update without the named recording, the same day if possible.
     `resolveAdhanSound` moves stored choices to `adhan1`. If `adhan1` is
     the one named, change the default first.
  2. Notify Google per DDA §8.2 if you remove it for that reason.
  3. Reply to the complainant. Don't argue ownership: we have none to argue.
  4. Log it in PUBLISHING_PROGRESS.
- **To reduce the risk later** (§5.7): replace the recordings with
  directly licensed or commissioned ones.

### 5.5 Evidence kept

- **`docs/evidence/islamic-network/README.md`:** every staff statement, with
  thread, post id, author role, UTC date and URL. Also the SHA-256 table
  linking each shipped file to its CDN original.
- **`docs/evidence/islamic-network/raw/`:** the unedited API responses for
  threads 264, 232, 255, 256, 296, 319, 326, 337 and 340, every post,
  retrieved 5 Dec 2026 17:31 UTC, with a SHA-256 manifest. It is
  **git-ignored**, because the posts are other people's and the repo is
  public. Back it up yourself.
- **Still to add (you):** the screenshot of post 1106 (6 Aug 2026 10:06 UTC);
  where to put it is in the evidence README. Also PDFs of the five key
  threads as rendered pages: the JSON is the record, the PDFs are easier to
  show someone.

### 5.6 In-app credits (future release, not RC1)

Islamic Network requires no attribution. Credit anyway: your request to them
said you would, and it's right towards the reciters. Requirements: name the
reciters, name the source, and don't imply that Adhani or Islamic Network
owns the recordings.

Proposed, for Settings → a «شكر وتقدير» section near «تصميم وتطوير»:

> **أصوات الأذان**
> مشاري راشد العفاسي · أحمد النفيس · حافظ مصطفى أوزجان · منصور الزهراني
> التسجيلات متاحة عبر موقع AlAdhan.com (Islamic Network).
> حقوق التسجيلات محفوظة لأصحابها.

English (README already similar): *Adhan recordings: Mishary Rashid
Alafasy, Ahmad al-Nafees, Hafiz Mustafa Özcan, Mansour Al-Zahrani. Made
available by AlAdhan.com (Islamic Network). All rights in the recordings
belong to their owners.*
- "Made available by" (متاحة عبر), not "licensed by" or "from our partner".
- No logo, and no wording suggesting endorsement.
- Keep the list in step with `adhan_sounds.dart`.

The prayer-time and Hijri credits that already exist stay.

### 5.7 Alternatives for future releases

Researched 5 Dec. Nothing here is decided.

| Option | What it gives | Effort and cost | Caveats |
|---|---|---|---|
| **A. Direct permission from the reciters** of the five, e.g. Alafasy, whose app is "© Alafasy Berhad" | Closes the §11.2 gap for the recordings we already ship | Letters or emails; unknown response | No public licensing channel was found for any of them. Get a written, signed grant that names the app, bundling, worldwide and perpetual use. A reply that only says "no objection" repeats today's position |
| **B. Commission original recordings** from a mu'adhin, e.g. a local mosque in Algeria | Full rights, under a contract you control. A Maghreb-style adhan suits the audience | A recording session (or a good home recording) plus a fee or donation; a written agreement | The agreement should cover: a licence or assignment of the recording; the performer's consent to use his voice and name; worldwide, perpetual use in apps; the right to edit and trim; credit. Moral rights can't be waived in some civil-law countries, Algeria likely among them [not verified]. Have it checked locally |
| **C. Freely licensed recordings** (Freesound CC0/CC BY; Wikimedia Commons CC BY-SA) | A licence on paper, today | Free | Mostly street or field recordings: traffic, air-con, PA systems, birds. Too noisy for an alarm. The uploader isn't always the performer, and one "CC0" Freesound file says it was taken from YouTube. BY-SA brings share-alike questions. Check each file's provenance. Low suitability |
| **D. Paid stock libraries** (Pond5, AudioJungle/Envato, Shutterstock, Artlist) | A commercial licence | Per-track fee | Their licence pages returned HTTP 403 to automated reading, so not verified. Stock licences often forbid **standalone redistribution** of audio, and an alarm app plays the file more or less standalone. Read the clause on "end products" and apps before buying |

**Recommendation for v1.1+:** B first (one or two commissioned recordings
with clean rights, made the default), and A in parallel for whichever of the
five matter most to users. C and D only after checking each specific file.

### 5.8 RC2 (1.0.0+2): the five replaced by CC0 recordings (prepared 5 Dec, uncommitted)

**Decision (yours, 5 Dec):** priority is speed, so stop pursuing the old
recordings, and commission a recording only if no suitable licensed one exists.
RC2 ships two recordings by **Asim Javed**, both CC0 1.0 on the Internet
Archive. They are the first and second Friday adhan of 17 May 2024, at
"ICR". The five aladhan.com recordings are gone from RC2. RC1 still has
them and is untouched. Evidence: `docs/evidence/rc2-audio/`.

| | Old five (RC1) | RC2 |
|---|---|---|
| Licence | None. The distributor consented but disclaims any rights | **CC0 1.0** on each item: worldwide waiver, commercial use, no attribution |
| Who granted it | Islamic Network, which says it holds no copyright | The uploading account. It has archived this mosque's services since 2017 |
| Performer | Commercially active reciters | Named on the item ("Called by: Asim Javed") |
| Performer's consent | Not obtained | **Not documented.** See below |
| Origin | Commercial or broadcast productions | The mosque's own recording (lossless WAV, identical channels: a mixer feed) |

**What remains uncertain.** We do not know that the uploader had the
authority to waive the performer's rights.

- CC0 waives only what the person applying it holds.
- The items name the muezzin but don't say who recorded them, or that he
  agreed to a CC0 release.
- That the mosque recorded its own service and released it with his name in
  the title is a reasonable inference. It is **not** a documented
  authorisation from him.
- "ICR" isn't expanded anywhere.

This uncertainty is **reduced, not eliminated**. It is much smaller than the
old five's: there is a formal waiver on the item itself, no commercial
producer is involved, and the performer is a mosque's own muezzin. A
one-line written confirmation from the mosque or from Asim Javed would close
it. That means contacting them, which needs your approval. If either objects,
remove the file in an update (§5.4's response plan applies).

**Other options checked.** Each was checked on its own page:

- Moazzam Mirza, Isha adhan (archive.org): apparently uploaded by the
  performer himself, but under the Public Domain Mark, which CC says is not
  for one's own works. Backup only.
- Freesound CC0 field recordings: unidentified muezzins, mostly recorded
  through loudspeakers.
- Wikimedia Commons: BY-SA, or provenance problems.
- Pixabay: no standalone redistribution allowed.
- Cambridge "Voices and Faces of the Adhan" and Green Field Recordings:
  BY-NC-ND.
- Archive.org copies of famous reciters, Makkah or Doha audio labelled
  CC0/PD: the uploaders can't hold those rights.

Details: `docs/evidence/rc2-audio/README.md`.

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
