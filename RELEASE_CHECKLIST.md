# Release Checklist — Adhani (go / no-go)

Tick an item only after it has been **verified**, and record the evidence or
where it is logged. Running a command is not verification. Its result is.
The exact Console answers are in `PLAY_STORE_CHECKLIST.md` (§ below).

## RC2 (1.0.0+2), prepared 5 Dec. Uncommitted, in `../Adhanuk-rc2`

The RC1 items below stay as they were. RC2 has to pass these before closed
testing:

- [ ] **You** listen to `adhan8` and `adhan9` end to end (device checklist E)
- [x] `adhan8` trimmed to 195.2 s with a 0.8 s fade-out: you approved it 5 Dec, and it is applied.
      SHA-256 `2c50832d…1782`, 195.20 s. Analysis: all 12 phrases intact, natural decay before the fade
- [x] AAB rebuilt after the trim. Signer, versionCode 2 and the `res/raw` hashes re-verified
      (PUBLISHING_PROGRESS, RC2 entry)
- [x] `flutter analyze` clean, `flutter test` and Kotlin tests pass on the
      RC2 tree (PUBLISHING_PROGRESS, RC2 entry)
- [x] Signed AAB verified: `com.ki1lux.adhani`, vc 2, target 36, RC1's signer.
      (the first build had the untrimmed `adhan8`; superseded by the rebuild)
- [x] Emulator: upgrade from RC1, locked-screen Adhan, retired-id fallback,
      power-button and notification Stop, natural end, reboot re-arm
- [ ] Physical device: `RC2_PLAN.md` checklist
- [ ] Your approval to commit on `release/1.0.0-rc2` and tag `v1.0.0+2`
- [x] CC0 evidence archived; performer-authority uncertainty documented
      (PUBLISHING_RESEARCH §5.8). **Not resolved**

## A. Build

- [x] `flutter analyze` clean: "No issues found!" (5 Dec 2026)
- [x] `flutter test`: "+109: All tests passed!" after D2–D4 (5 Dec 2026; was 104)
- [x] Kotlin unit tests: 35/35 incl. 6 new `CountdownNotificationTest` (5 Dec, `build/app/test-results`)
- [x] Bundle identity: aapt2 shows `com.ki1lux.adhani`, versionCode 1, versionName 1.0.0, target SDK 36 (5 Dec)
- [x] 16 KB: every `.so` LOAD segment aligned to ≥0x4000 (llvm-readelf, 5 Dec)
- [x] Signed with the upload key: `jarsigner` "jar verified", SHA-256 matches the keystore's `upload` entry (5 Dec)
- [x] Bundle matches the current source: in-place clean rebuild identical on 479/480 entries (5 Dec, Phase 1b; superseded by the RC1 build below)
- [x] No secrets in changed or untracked files; key files gitignored (5 Dec)
- [ ] Keystore and `key.properties` backed up off this Mac (§1)
- [x] Release branch and commits made: `release/1.0.0`, three commits, tag `v1.0.0+1` (local). `git status` clean except the untracked `AGENTS.md`, which isn't part of the release
- [x] Bundle rebuilt from the release code, signature re-checked: SHA-256 `73c1a06f…70ef`, upload key, target 36, 11 permissions, 16 KB OK (PUBLISHING_PROGRESS, Phase 2)
- [x] versionCode higher than any build already uploaded: 1, nothing uploaded yet
- [x] Release smoke test on the **current** build: Android 16 emulator, 5 Dec, incl. a real Adhan, stop, the countdown's transitions and the Settings switch (PUBLISHING_PROGRESS, Phase 2). Emulator only, not a device test

## B. Decisions (PUBLISHING_MASTER_PLAN)

- [x] D1 commit strategy (approved 5 Dec)
- [x] D2 countdown: chronometer notification, `FOREGROUND_SERVICE_SPECIAL_USE` removed; the emulator APK requests no SPECIAL_USE (`dumpsys package`, 5 Dec)
- [x] D3 `adhan4`/`adhan5` removed; picker shows 5 on the emulator; `test/adhan_sounds_test.dart` (5 Dec)
- [x] D4 icon 512×512 RGBA 16,958 B; RGB unchanged, alpha opaque (pixel compare, 5 Dec)
- [ ] D5 trader status (you submit; analysis in PUBLISHING_RESEARCH §7)
- [ ] D6 privacy policy URL while `main` lags (master plan phase 4)

## C. Device testing (`REAL_DEVICE_TEST_PLAN.md`)

- [ ] §1 Notifications and permissions
- [ ] §2 Exact alarms, granted and denied
- [ ] §3 Doze, standby buckets, background restriction, OEM battery manager
- [ ] §4 Reboot and package update
- [ ] §5 Time and time-zone changes
- [ ] §6 Adhan audio and every stop method
- [ ] §7 Widget at three sizes
- [ ] §8 Adhkar reminders, Qibla, offline, TalkBack
- [ ] §9 Countdown notification (C1–C8: transitions, late re-post, swipe-away, reboot, OEM skins, battery)

## D. Account (new personal account)

- [x] Account type and creation date recorded: personal, about Aug 2026 (from you, 5 Dec) → 12-tester rule applies
- [ ] Identity verified — **seen in the Console**, not assumed
- [ ] Device verified (Play Console app on a physical Android 10+ phone) — seen in the Console
- [ ] Contact email and phone verified — seen in the Console
- [ ] Trader status declared (by you)

## E. Store listing and App content

- [ ] App created: Arabic default, App, Free
- [ ] Listing assets uploaded (§6). Icon, graphic and screenshots accepted by the Console
- [ ] Privacy policy URL entered; opens signed out (§2)
- [ ] Data safety matches PRIVACY_POLICY.md (§3)
- [ ] FGS declaration: `mediaPlayback` only, with a **re-recorded** video showing the user enabling the Adhan (§4). No `specialUse` since D2
- [ ] App access, Ads, Ad ID, Content rating, Target audience 13+, News, Government, Financial (§5)
- [ ] **Health apps declaration**: "My app doesn't provide any health features"
- [x] Adhan recordings: five kept **provisionally** on the distributor's consent (not copyright-cleared), Jenkins and One TV excluded. Your decision, 5 Dec. Residual risk and response plan: PUBLISHING_RESEARCH §5.4. Evidence and SHA-256 chain: `docs/evidence/islamic-network/`
- [ ] Adhan evidence complete: screenshot of post 1106 added; `raw/` archive backed up
- [ ] Category Lifestyle, contact details
- [ ] Countries: Algeria only on the closed track (and production); no EEA country, no UK; list read back after saving
- [ ] Adhkar texts proofread (§9)

## F. Closed test (personal accounts created after 13 Nov 2023)

- [ ] **Not before:** RC ready (section A), account checks seen (D), App content done (E) — your instruction
- [ ] Google Group created and attached to the closed track
- [ ] Closed release published, opt-in link live
- [ ] 15–20 real testers recruited; ≥12 opted in, start date logged
- [ ] Feedback logged; at least one update shipped in response
- [ ] Pre-launch report read, nothing blocking
- [ ] ≥12 testers opted in for 14 consecutive days (Console count, logged)
- [ ] Production access applied for **and granted**

## G. Production (needs your explicit go-ahead)

- [ ] Production release, staged rollout 10–20%
- [ ] Approved by Google review
- [ ] Listing opens signed out and installs on a phone
- [ ] Adhan, widget and reboot verified on the Play-signed build
- [ ] Vitals and crashes checked after one week; rollout raised to 100%
