# Publishing Master Plan — Adhani (`com.ki1lux.adhani`)

The roadmap from today's tree to a verified Play Store listing. Related files:

| File | Holds |
|---|---|
| `PUBLISHING_RESEARCH.md` | Sources and evidence, labelled official, community or inference |
| `PUBLISHING_PROGRESS.md` | Dated log of what was done and verified |
| `RELEASE_CHECKLIST.md` | Go / no-go list with evidence per item |
| `REAL_DEVICE_TEST_PLAN.md` | Physical-device procedures and results |
| `PLAY_STORE_CHECKLIST.md` | The exact Console answers: Data safety, FGS text, content rating, invitation text |

**Status as of 5 December 2026:** Phases 1, 1b and 2 (release candidate) are
done locally. Decisions D1–D4 are made and implemented. The release tree is
committed on `release/1.0.0`, and its bundle is rebuilt from that commit and
verified (see PUBLISHING_PROGRESS). **Nothing is uploaded, declared or
merged.** Next: your trader declaration and the account checks (phase 2), then
Console setup (phases 3–4).

Status key: ✅ verified, with evidence in PUBLISHING_PROGRESS · 🟡 partly done ·
⏳ pending · ⛔ blocked on you · ❓ unknown, needs you

---

## Decisions

| # | Decision | Status |
|---|---|---|
| D1 | Commit strategy: `release/1.0.0`, three commits, `main` untouched until the release is verified and published | ✅ Approved and carried out (5 Dec) |
| D2 | Countdown: replace the `specialUse` service with a chronometer notification if that keeps the functionality | ✅ Done. Every state and transition kept, verified on the emulator incl. a real Adhan. **One cosmetic loss:** Android 16 draws the Iqamah caption grey instead of red (the old service very likely had the same loss). Your call whether that counts as "functionality"; I judged it doesn't (PUBLISHING_RESEARCH §9). `FOREGROUND_SERVICE_SPECIAL_USE` removed |
| D3 | Remove `adhan4` and `adhan5`; verify the rest | **RC2 (prepared 5 Dec, uncommitted):** all five replaced by two CC0 recordings (Asim Javed). See PUBLISHING_RESEARCH §5.8 and RELEASE_CHECKLIST's RC2 section. ✅ Removed. **Re-assessed 5 Dec with your thread-264 evidence:** the five shipped recordings have the distributor's written consent. They are **not** copyright-cleared or licensed: Islamic Network says the copyright is the reciters' and it can't authorise use. **Your decision (5 Dec):** keep the five in RC1 provisionally and exclude Jenkins and One TV, with the residual risk documented. That risk includes giving the DDA §11.2 rights warranty without rights-holder authorisation (PUBLISHING_RESEARCH §5.2, §5.4) |
| D4 | Store icon to 32-bit PNG with alpha | ✅ 512×512 RGBA, 16,958 bytes. Pixel-identical RGB, original kept |
| D5 | Trader status | ⛔ **Yours to submit.** Your preliminary choice is non-trader, and it is consistent with Google's page (PUBLISHING_RESEARCH §7) |
| D6 | Privacy policy URL while `main` lags (see phase 4) | ⛔ Yours. Recommendation: (a) |

---

## Commit strategy (approved as D1, carried out 5 Dec)

1. Branch from `main`: `git switch -c release/1.0.0`. Nothing goes on `main`
   until the uploaded build is final.
2. Three commits, each containing whole files:
   - **chore:** `.gitignore` (brag-output) and `ios/Podfile.lock` (catching up
     with the `connectivity_plus` removal in `d22ff23`).
   - **feature:** all app code, resources, assets and tests. This covers the
     Adhkar tab, the widget redesign, the Adhan notification, per-prayer
     offsets, and the 7 staged deletions of the replaced widget and
     notification resources (verified unreferenced). Several files
     (`SettingsScreen.dart`, `main.dart`, `MainActivity.kt`) mix features, so
     splitting further would mean staging hunks by hand. Not worth the risk.
   - **docs:** CLAUDE.md, DESIGN_IDENTITY.md, PLAY_STORE_CHECKLIST.md, the
     `PUBLISHING_*` files, `RELEASE_CHECKLIST.md`, `REAL_DEVICE_TEST_PLAN.md`,
     the store listing (`fastlane/`) and the screenshot generators
     (`test/visual/`).
3. **Not committed:** `AGENTS.md`, a stale copy of CLAUDE.md made for another
   tool. It still says only `test/widget_test.dart` exists. Leave it
   untracked or delete it: your call. `brag-output/` is now ignored.
4. At the tip: `flutter analyze`, `flutter test`, then
   `flutter build appbundle --release`, and check that `git status` is clean.
5. Tag the exact commit the uploaded bundle is built from: `v1.0.0+1`. Each
   later upload gets its own tag (`v1.0.1+2`, …).
6. `main` stays where it is until the release is verified and published (your
   instruction). Then fast-forward it to the release branch, so the GitHub
   README and the privacy policy URL follow. Until then the public policy
   still lists the removed permission (see phase 4, D6).
7. Never force-push or rewrite history. If a fix is needed, make a new commit
   and a new versionCode.

---

## Critical path

```
Decisions D1–D4 ✅ → commit + tag ✅ → account checks (identity, device, contact, trader D5)
→ Console: app + App content + listing → closed release (internal track optional, for you only)
→ ≥12 real testers opted in → 14 consecutive days, with ≥1 update shipped from feedback
→ apply for production (Google: "usually seven days or less")
→ production, staged rollout → verify
```

Duration: the 14 days and Google's ≤7-day review are fixed. Recruiting and
the closed release's first publish ("can take several hours") vary. **About
4–6 weeks is our estimate, not a Google figure.**

---

## Phases

### 1. Project audit and release readiness — 🟡

| Item | Status | Evidence / action |
|---|---|---|
| Static analysis and tests | ✅ | `flutter analyze`: no issues. `flutter test`: 109/109. Kotlin unit tests: 35/35 (5 Dec, after D2–D4) |
| Bundle identity | ✅ | aapt2 on the bundle: `com.ki1lux.adhani`, versionCode 1, versionName 1.0.0, minSdk 24, target and compile SDK 36 |
| Bundle = current source | ✅ | A clean in-place rebuild matches the 3 Dec bundle on 479/480 entries. The 480th is dependency metadata with the same 118 libraries in a different order |
| Reproducible from a clean checkout | ✅ (as a commit-equivalent copy) | A copy of exactly the files a commit would hold built successfully with no ignored file but `key.properties`. Every entry matched except `libapp.so`, which embeds the absolute build path. Same size, and proven path-only by the in-place rebuild. **Re-check from the real commit once it exists** |
| Signing | ✅ | `jarsigner -verify`: "jar verified". Certificate `CN=Adhani`, SHA-256 `BC:06:56:…:24:1B`, the same as the `upload` entry in `~/adhani-upload.jks` |
| Permissions | ✅ | 11 declared (was 12: `FOREGROUND_SERVICE_SPECIAL_USE` removed) plus AndroidX's internal `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`. No restricted permission. Each one reviewed: PUBLISHING_RESEARCH §11 |
| Exported components | ✅ | Ours: MainActivity, Boot, TimeChange and Widget receivers. The new `CountdownNotificationReceiver` is not exported. Library ones are permission-guarded (WorkManager, ProfileInstaller) |
| 16 KB alignment, symbols, mapping | ✅ | All `.so` files are aligned to ≥0x4000. `libflutter.so.sym` ×3 and `proguard.map` are in `BUNDLE-METADATA` |
| Secrets | ✅ | None in the changed or untracked files. `key.properties` and `*.jks` are gitignored, mode 600 |
| Release tree committed | ✅ | Three commits on `release/1.0.0`, tag `v1.0.0+1` (local only). Hashes in PUBLISHING_PROGRESS |
| Release smoke test of the **current** build | ✅ emulator | Android 16 emulator, release build, 5 Dec: onboarding, times, countdown notification, alarms, sound picker, a real Adhan. Results in PUBLISHING_PROGRESS. Not a substitute for the device tests |
| Physical-device tests | ⏳ | `REAL_DEVICE_TEST_PLAN.md`: 0 of about 50 run |
| Adhkar proofreading | ⏳ | PLAY_STORE_CHECKLIST §9. Blocks production, not the closed test |
| Adhan recordings rights | 🟡 D3 | SHA-256 chain CDN → tag → RC1 verified for all five. Five kept provisionally on the distributor's consent (not copyright-cleared); two excluded. Evidence archived in `docs/evidence/islamic-network/`. Open: file the screenshot and a PDF of the threads; your 5 Dec follow-up in thread 264 is unanswered (PUBLISHING_RESEARCH §5.5) |

### 2. Developer account — 🟡

**Your account (from you, 5 Dec):** personal; created about August 2026; one
app, Adhani; free, no ads, no in-app purchases; no EEA/UK distribution
planned. Personal and created after 13 Nov 2023, so **the 12-tester / 14-day
closed test applies**.

**Verification checklist.** You believe identity, contact and device are done.
Each still needs to be seen in the Console, not assumed. Tick only from what
the screen shows, and note the date.

| Check | Where to look in Play Console | What "done" looks like | Status |
|---|---|---|---|
| Identity | Home (task list); Settings → Developer account → Account details | No "Verify your identity" task; identity shown as verified | ❓ not yet inspected |
| Device | Home task list; the Play Console **mobile app** on your Android 10+ phone | No "Verify you have access to a real Android device" task | ❓ not yet inspected |
| Contact email | Settings → Developer account → Account details → Contact details | Email marked verified | ❓ not yet inspected |
| Contact phone | Same place | Phone marked verified (only possible after identity and device) | ❓ not yet inspected |
| Trader status (D5) | Settings → Developer account → Account details → About you | A status recorded. Submit it yourself | ⛔ you |
| Android developer verification | Home, once an app exists | No package-registration warning | ⏳ after the app is created |
| Public profile | The developer page preview | Legal name, country and email as you expect them public | ❓ |

The menu paths are from Google's help pages, not from your console. If a
label differs, note what you saw.

**Trader declaration (D5), before you submit:**
- **Account-level** only for a non-trader: one answer in *About you*. The
  app-level confirmation in App content exists only for traders.
- Public with **non-trader**: your legal name, country and developer email (as
  for every personal account). EEA/UK users would see a notice that EU
  consumer rights don't apply. Public with **trader**: also your phone number
  and address.
- Your facts match non-trader on every signal Google lists. The remaining
  uncertainties (a legal test Google doesn't define; whether a non-trader may
  later add EEA countries) are in PUBLISHING_RESEARCH §7.
- Re-open [17594752](https://support.google.com/googleplay/android-developer/answer/17594752)
  just before you submit, in case it has changed.

### 3. App configuration and listing — 🟡

- **Verified in the repo:** titles 29/28 of 30 characters, short descriptions
  69/71 of 80, full descriptions 1,300/1,759 of 4,000. Feature graphic
  1024×500, 24-bit with no alpha. Six phone screenshots at 1080×1920, no
  alpha. All within spec.
- ✅ **Icon:** 512×512 32-bit RGBA (D4). Screenshots 1, 2 and 4 regenerated
  5 Dec (five reciters; 1 and 2 show the real clock).
- en-US has no graphics of its own and will show the Arabic ones. That's
  acceptable: the app is Arabic-first.
- ⏳ In the Console: create the app (Arabic default, App, Free; free can't be
  changed to paid later), store listing, category Lifestyle, contact details.
- ⏳ **Countries: Algeria only** for the closed track and later production.
  Don't tick any EEA country or the UK. Check that Algeria is offered at all
  (PUBLISHING_RESEARCH §10). Testers must have Play accounts registered in a
  targeted country.

### 4. Privacy policy and App content — 🟡

- 🟡 Policy live at `https://github.com/ki1lux/Adhani/blob/main/PRIVACY_POLICY.md`
  (checked signed out on 1 Dec). It is served from `main`, which stays
  unmerged until release. So the public copy still lists
  `FOREGROUND_SERVICE_SPECIAL_USE`, which the app no longer requests. That
  over-discloses. It doesn't hide anything, and the data practices are the
  same. **D6 options:** (a) keep the `main` URL and let the policy catch up
  when `main` is fast-forwarded at release (recommended; nothing misleading);
  (b) push the `v1.0.0+1` tag and use its URL (needs your approval to push);
  (c) update `main`'s policy alone now (a commit on `main`, which you asked
  not to touch).
- ⏳ In the Console: privacy policy, App access, Ads, Ad ID, content rating,
  target audience, Data safety, news, government, financial features,
  **Health apps declaration** (required for every app, including closed
  tests; answer "no health features", PUBLISHING_RESEARCH §8), and the
  **one** FGS declaration left (`mediaPlayback`). Answers are in
  PLAY_STORE_CHECKLIST §2–5.
- ⏳ **Re-record the Adhan FGS video** to show the user enabling the Adhan and
  choosing a sound before it plays (Google: the video must show "a user
  starting … audio playback"). The current video doesn't, and it predates the
  notification redesign.
- Drafted declaration text is not approval. The declaration is reviewed.

### 5. Signing and the bundle — 🟡

- ✅ Upload key wired and verified (phase 1 table).
- ✅ Rebuilt from the tagged commit and re-verified (PUBLISHING_PROGRESS). On the first
  upload keep **"Use a Google-generated key"** (Play App Signing).
- ⛔ Back up `~/adhani-upload.jks` and `android/key.properties` off this Mac.
- Common errors: "signed with the wrong key" means a debug-signed bundle.
  "Version code … already used" means bump `pubspec.yaml` and
  `AppConfig.version` together.

### 6. Internal testing — optional

For **your own** account only: it installs the Play-delivered build within
minutes and produces a pre-launch report. Testers who join internal testing
can't receive the closed test.

### 7. Closed testing and recruitment — ⏳ (not started, on your instruction, until the RC is ready and the account checks are done)

1. Create a Google Group that anyone can join.
2. Closed testing → create a track → add the group → upload the bundle →
   release notes → send for review.
3. When it shows *Published*, send the opt-in link and the group link (the
   invitation is in PLAY_STORE_CHECKLIST §7) to **15–20 real people**, each on
   their own phone and Google account.
4. Check the opted-in count in the Console daily, and log it in
   PUBLISHING_PROGRESS.

Not used: emulators or extra accounts to make up the number (PUBLISHING_RESEARCH §2).

### 8. Testing period — ⏳

- **Formal requirement [Official]:** at least 12 testers opted in for the 14
  consecutive days before you apply.
- **Not a formal requirement:** daily use or a minimum amount of use. Google
  doesn't define one. But "insufficient tester engagement" can lead to more
  testing, so:
  - ask testers to try the main features (Adhan, widget, adhkar, Qibla) and
    send feedback through Play's tester feedback or by email;
  - log each piece of feedback and the build that addressed it;
  - ship **at least one update** in response;
  - run REAL_DEVICE_TEST_PLAN on your own phones in this window;
  - read the pre-launch report for each build.

### 9. Production access — ⏳

Apply from the Dashboard and answer the three sections from the progress
log. Review "usually takes seven days or less". If Google asks for more
testing, keep the test running, ship an update, and reapply once a further
14 days have passed.

### 10. Production release — ⛔ needs your explicit approval

Bump the versionCode and tag. Staged rollout of 10–20%. Countries: Algeria
(add others only after re-reading PUBLISHING_RESEARCH §7, §10). Submit.

### 11. Review and rejection handling — ⏳

The likeliest problems are the Adhan declaration video (`specialUse` is
gone since D2), a mismatch between Data safety and the app, and the
location disclosure. Read the rejection email and the Policy status page,
fix, and resubmit. Appeal only on a factual error.

### 12. Post-publication — ⏳

Open the listing signed out. Install from Play. Repeat REAL_DEVICE_TEST_PLAN
§2, §4 and §6 on the Play-signed build. Watch vitals for a week, then roll out
to 100%.

Follow-ups for v1.1, not blocking v1:
- Before targeting API 37: re-test the Adhan under Android 17's background
  audio hardening (PUBLISHING_RESEARCH §3).
- If device tests C8/C9 show it's needed: a custom countdown layout (red
  caption, no clipping), as the Adhan notification already has.
- **In-app credits** for the reciters and AlAdhan.com, wording in
  PUBLISHING_RESEARCH §5.6 (no implied ownership or endorsement).
- **Adhan recordings with clean rights:** commission one or two (default
  sound), and ask the reciters of the five for direct written permission
  (PUBLISHING_RESEARCH §5.7).

---

## Blockers

| # | Blocker | Owner | Blocks |
|---|---|---|---|
| B1 | Inspect the verification status in the Console (phase 2 table) | you, or me read-only with your browser | 3–4 |
| B3 | Keystore backup off this Mac | you | nothing directly; losing the key costs days |
| B5 | Trader declaration (D5) | you | 2 |
| B6 | 15–20 real testers, registered in a targeted country | you | 7–9 |
| B7 | Physical-device run (REAL_DEVICE_TEST_PLAN, incl. the new §9) | you, with your phones | 10 |
| B8 | Adhkar proofreading | a qualified reader | 10 |
| B9 | Re-recorded Adhan FGS video | you (needs a phone with audio) | 4 |
| B10 | Privacy policy URL choice (D6) | you | 4 |
| B11 | Algeria availability in the Countries picker | you, in the Console | 7 |

| B12 | Licensing evidence: API archive ✅ done (`docs/evidence/islamic-network/`). Still yours: add the screenshot of post 1106 and PDFs of the key threads, and back up `raw/` (git-ignored) | you | nothing technically; it's what you'd show Google after an IP complaint |

Resolved 5 Dec: B2 (D1, commits), B4 (D2–D4, build changes).
