# RC2 (1.0.0+2): replace the Adhan recordings

**Status (5 Dec 2026):** trim applied, final AAB built and verified. Nothing
committed, tagged, pushed or uploaded. **Waiting for your final approval**
(§ Gates).

| | Where |
|---|---|
| RC2 worktree | `../Adhanuk-rc2` |
| RC2 branch | `release/1.0.0-rc2`, created from tag `v1.0.0+1` |
| RC1 (tag, branch and AAB) | Untouched |
| Main checkout `../Adhanuk` | Untouched |
| Old recordings | Still in the main checkout, in git history and in RC1 |
| Signing config | `android/key.properties` here is a git-ignored **symlink** to the main checkout's file. It was never printed and is never to be committed |

## What changed (uncommitted)

| Area | Files |
|---|---|
| Audio | Removed from this worktree: `android/app/src/main/res/raw/adhan{1,2,3,6,7}.mp3`. Added: `adhan8.mp3` (full, 3:15: trimmed after the adhan's last phrase, as you approved) and `adhan9.mp3` (short, 1:15). Asim Javed, CC0 1.0 |
| Dart | `lib/services/adhan_sounds.dart`: the list, `defaultAdhanSound = 'adhan8'`, the doc comment |
| Kotlin | `AdhdanPlayer.kt`: new `DEFAULT_SOUND`, the id map and its fallback. `AdhanAlarmService.kt`, `MainActivity.kt` and `PrayerAlarmReceiver.kt` use `DEFAULT_SOUND` instead of `"adhan1"` |
| Tests | `test/adhan_sounds_test.dart`: all 7 retired ids fall back; the Kotlin default equals the Dart default; no hard-coded defaults |
| Store and README | `fastlane/metadata/android/{ar,en-US}/full_description.txt` (one line each: two recordings, full and short). `README.md` (feature line and credits) |
| Version | `pubspec.yaml` 1.0.0+2 |
| Docs | `CLAUDE.md`, plus this file |
| Docs brought over unchanged | `PUBLISHING_MASTER_PLAN.md`, `PUBLISHING_PROGRESS.md`, `PUBLISHING_RESEARCH.md` and `RELEASE_CHECKLIST.md`, copied from the main checkout, then given RC2 additions. `AGENTS.md` and `docs/evidence/islamic-network/` (39 files) are byte-identical copies |
| Evidence | New `docs/evidence/rc2-audio/` (README in git; `raw/` git-ignored) |

## Gates (yours) before closed testing

1. ~~The `adhan8` trim~~: you approved it; applied (195.2 s, 0.8 s fade-out).
2. ~~Rebuild and re-verify~~: done. The final AAB is below.
3. **Your final approval** to commit on `release/1.0.0-rc2` and to tag
   `v1.0.0+2` locally. Nothing is pushed or uploaded until you say so.
4. **The physical-device checklist** below, including a human listen of both
   recordings (E). It can run in the first days of the closed test.

## Physical-device checklist (RC2, release build)

Install over an RC1 install first (the upgrade path), then repeat A on a
fresh install.

- **A. Upgrade from RC1**
  - [ ] With RC1 installed, set one prayer to a non-default voice
        (e.g. Al-Zahrani).
  - [ ] Install RC2 over RC1 **without opening it**.
  - [ ] Let that prayer's Adhan fire. It plays the full Asim Javed recording,
        not silence.
  - [ ] Then open the picker: two entries, «عاصم جاويد» selected.
- **B. Locked screen**
  - [ ] Lock the phone and let an Adhan fire. It is audible at alarm volume
        and the notification has a Stop button.
  - [ ] Stop it once each with **volume key**, **power button** and the
        notification's **Stop**.
  - [ ] Let the short one play to the end: the notification clears.
- **C. Reboot**
  - [ ] Arm an Adhan 5–10 min ahead, reboot, and don't open the app.
  - [ ] It fires on time, and the countdown notification is back.
- **D. Battery optimisation**
  - [ ] With the app **left optimised** (the default), lock the phone for
        30+ min until it dozes. The Adhan still fires on time, or at worst
        the vibration-plus-notification fallback. Never silence.
  - [ ] Repeat with "Alarms & reminders" switched **off**: the inexact
        fallback still alerts.
- **E. Content**
  - [ ] Preview both recordings from the picker on the phone speaker. No
        distortion, no speech or iqama, no cut ending (after the trim).

To fire on demand, set a prayer's offset (Settings → manual adjustment) so it
falls 2–3 minutes ahead. Reset it afterwards.

## Results (final tree)

**Static checks and tests**

| Check | Result |
|---|---|
| `flutter analyze` | No issues |
| `flutter test` | 111/111 |
| Kotlin unit tests | 35/35 (`--rerun`) |

**Final signed AAB:** `build/app/outputs/bundle/release/app-release.aab`.

| Property | Value |
|---|---|
| Size | 50,626,749 bytes |
| SHA-256 | `8722e8962596f1911eadd0bb0f420f1e09bdef0fbfc8a5f9ff3907b8b044b13f` |
| Package | `com.ki1lux.adhani` |
| versionCode / versionName | 2 / 1.0.0 |
| targetSdk / minSdk | 36 / 24 |
| Signer | RC1's: `BC:06:56:…:24:1B` |
| Permissions | 12, as RC1 |
| FGS type | `mediaPlayback` only |
| `adhan8.mp3` | `2c50832d…1782` (195.20 s) |
| `adhan9.mp3` | `06ae4179…fd02f` (74.92 s) |

**Same code as the build that was smoke-tested.** The dex files, native
libraries, manifest and resources are identical. Only `adhan8.mp3`, the
signatures and build metadata differ.

**Release APK for device testing:** `build/app/outputs/flutter-apk/app-release.apk`.

| Property | Value |
|---|---|
| Size | 61,309,761 bytes |
| SHA-256 | `eb82f6de…5a45e90d` |
| Signer | Same as above |
| Audio | Both recordings, by hash |

**Emulator** (Android 16, release APK of the same code; the APK had the
untrimmed `adhan8`), all passed:

- the upgrade from RC1, including the retired-id fallback (mono playback past
  93 s, so `adhan8`);
- a locked-screen Adhan;
- power-button and notification Stop;
- preview and save;
- the short Adhan ending by itself, with its notification cleared;
- reboot re-arm and the countdown coming back.

**Not testable there:** real audio output, the volume-key stop, Doze and
battery optimisation, OEM skins.

## Known issues (pre-existing, not RC2 regressions)

- **A large forward clock jump fires every skipped Adhan at once.** The
  receiver doesn't ignore overdue alarms. Candidate for v1.1: skip an Adhan
  that fires more than a few minutes late.
- **The Dart fallback notification channel** (`adhan_sound_channel`, used only
  when native scheduling fails) keeps the sound it was created with. On an
  RC1 tester's phone it may point at the removed `adhan1`, and Android then
  plays its default sound.
