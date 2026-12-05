# Real-Device Test Plan — Adhani

Emulators can't reproduce Doze timing, OEM battery killers, real audio
routing, a vibration motor or the volume keys (see CLAUDE.md and the
build-env notes). These tests are the evidence that the background behaviour
works on the hardware users have. **None of them has been run on a physical
device yet** (status column, 5 Dec 2026).

Record every run in the results log at the bottom: device, Android version,
build and result. A test passes only when its expected result is observed.
Having run it is not enough.

---

## 0. Setup

| | |
|---|---|
| Devices | At least one stock-ish phone (Pixel or Android One) **and** one OEM phone with an aggressive battery manager (Samsung, Xiaomi/Redmi/POCO, Oppo/Realme, Huawei/Honor), at least one of them on Android 14 or newer |
| Build | The release build signed with the upload key: `flutter build apk --release`, then `adb install -r build/app/outputs/flutter-apk/app-release.apk`. Once the closed track exists, repeat the key tests on the **Play-installed** build |
| Fresh state | Uninstall any older build first (`adb uninstall com.ki1lux.adhani`, and `com.example.myadhan` if present) |
| Package | `P=com.ki1lux.adhani` in the commands below |

How to read the armed alarms at any point:

```bash
adb shell dumpsys alarm | grep -B2 -A8 "$P" | grep -E "type=|when|PrayerAlarmReceiver|AdhkarReminder|PrayerWidget|alarmClock"
```

To run a test on demand rather than waiting for a real prayer, set a prayer
offset (Settings → «تعديل المواقيت يدويًا», ±30 min) so the next prayer is a few
minutes away. **Put the offsets back to 0 afterwards.** Moving the clock with
`cmd alarm set-time` also works on an emulator, but on a real phone keep the
real clock for the Doze tests: a changed clock sends `TIME_SET`, which re-arms
everything and invalidates what you were testing.

**Kill vs force-stop.** "Kill the app" below means swipe it away from Recents.
**Force stop** (Settings → App info) is different: Android itself cancels all
of a force-stopped app's alarms until the user opens it again. Silence after a
force stop is platform behaviour, not an app bug. Test it once (N4) so you know
what users who force-stop will see.

---

## 1. Notifications and permissions

| ID | Procedure | Expected result | Status |
|---|---|---|---|
| N1 | Fresh install, open the app, go through onboarding | Notification permission prompt (Android 13+), **then** the in-app location disclosure, **then** the system location prompt with foreground-only options. No system location prompt before the disclosure | ⏳ |
| N2 | Deny notifications at N1 | The app still works. Alarms are armed (`dumpsys alarm`). At prayer time the Adhan still **plays** (alarm audio stream), but no notification is shown. Note exactly what happens | ⏳ |
| N3 | Settings → «إشعار العدّاد الدائم» off, then on | Off: the countdown notification disappears and stays gone after a reboot and after the next prayer. On: it reappears within a second | ⏳ |
| N4 | Force stop from App info, wait past one prayer, then open the app | No Adhan while force-stopped (platform behaviour). Opening the app re-arms everything: `dumpsys alarm` shows the alarms again | ⏳ |
| N5 | Lock-screen notification while the Adhan plays | Visible on the lock screen, and Stop works without unlocking | ⏳ |

## 2. Exact alarms

| ID | Procedure | Expected result | Status |
|---|---|---|---|
| E1 | Android 14+: check Settings → Apps → Adhani → «Alarms & reminders» on a fresh install | Off by default on Android 14+ for new installs. The app's «حالة التنبيهات» shows the exact-alarm warning and «إصلاح مشاكل التنبيه» opens the system toggle | ⏳ |
| E2 | Grant «Alarms & reminders», then `dumpsys alarm` | One `alarmClock` alarm per enabled prayer → `PrayerAlarmReceiver`. The status bar alarm icon shows the next Adhan | ⏳ |
| E3 | Adhan on time (granted) | Adhan starts within **±5 s** of the calculated time. Record the actual second | ⏳ |
| E4 | Revoke «Alarms & reminders» (Android kills the app when this is revoked), open the app, let a prayer pass | Inexact alarm: it may be minutes late. Because the inexact alarm can't start a foreground service, expect **a vibration and a notification, not the Adhan audio**. Record the delay and what fired | ⏳ |

## 3. Doze and battery restrictions

For each test, arm a prayer about 10 minutes ahead, then apply the condition.

| ID | Procedure | Expected result | Status |
|---|---|---|---|
| D1 | **Real Doze:** screen off, unplugged, stationary, for at least 1 h before a prayer (overnight before Fajr is ideal) | Adhan on time (±5 s), the screen does not wake if it was dark, and the countdown has advanced correctly when you look | ⏳ |
| D2 | **Forced Doze:** `adb shell dumpsys battery unplug; adb shell dumpsys deviceidle force-idle`, wait for the prayer, then `adb shell dumpsys deviceidle unforce; adb shell dumpsys battery reset` | Adhan on time. `setAlarmClock` is exempt from Doze | ⏳ |
| D3 | **Standby bucket:** `adb shell am set-standby-bucket $P rare` (then `restricted`) | Adhan on time in both. Check with `adb shell am get-standby-bucket $P` | ⏳ |
| D4 | **Background restricted:** App info → Battery → «Restricted» (or `adb shell cmd appops set $P RUN_ANY_IN_BACKGROUND ignore`) | **Find out and record.** Exact alarms should still fire, but the countdown's re-posts and the widget refreshes may arrive late. Revert with `allow` | ⏳ |
| D5 | **OEM battery manager** on the OEM phone, default settings, app killed, for 24 h | Every Adhan in those 24 h fires. If not, does «تعطيل تحسين البطارية» / «التشغيل التلقائي» in the app fix it? Record the OEM and the version | ⏳ |
| D6 | **Battery saver** on | Adhan on time. The countdown's header timer still ticks (SystemUI draws it), and its re-posts may arrive late | ⏳ |

## 4. Reboot and updates

| ID | Procedure | Expected result | Status |
|---|---|---|---|
| R1 | Reboot with a prayer about 10 min away, unlock **immediately** | `dumpsys alarm` shows the alarms re-armed. The Adhan fires on time. The countdown notification comes back if it is enabled | ⏳ |
| R2 | Reboot and **don't unlock** until after the next prayer | **Known limitation:** the app is not direct-boot aware, so `BOOT_COMPLETED` arrives only after the first unlock. No Adhan before the first unlock. Confirm and record | ⏳ |
| R3 | Install a newer build over the old one (`adb install -r`) and don't open it | `MY_PACKAGE_REPLACED` re-arms the alarms: `dumpsys alarm` shows them without opening the app | ⏳ |

## 5. Time and time zone

| ID | Procedure | Expected result | Status |
|---|---|---|---|
| T1 | Settings → Date & time → turn automatic time zone off → choose a zone at least 3 h away | Within seconds `dumpsys alarm` shows the triggers re-derived to the same **wall-clock** HH:mm in the new zone (TimeChangeReceiver). The times are still for the old city until the app is opened | ⏳ |
| T2 | Open the app after T1 | If location is granted, times recalculate for the actual position. Otherwise they stay on the chosen city | ⏳ |
| T3 | Move the manual clock 1 h forward and back | Alarms re-derived. No Adhan fires for a prayer that was skipped over, and no duplicates | ⏳ |
| T4 | A DST change (or a zone with DST, crossing the change date) | Prayer times follow the local clock after the change. **Record:** no DST change happens in Algeria, so test this with a European zone | ⏳ |
| T5 | Restore automatic date & time and the zone | Everything returns to normal | ⏳ |

## 6. Adhan audio

| ID | Procedure | Expected result | Status |
|---|---|---|---|
| A1 | Media volume 0, alarm volume mid | The Adhan is audible. It plays on the **alarm** stream | ⏳ |
| A2 | Ringer **silent / vibrate** | **Record:** the Adhan still plays, because the alarm stream ignores the ringer mode. This is by design (like an alarm clock). Users who want silence choose vibrate mode per prayer. Confirm this is the behaviour you want for release | ⏳ |
| A3 | Do Not Disturb on, with default exceptions (alarms allowed) | Plays. With alarms blocked in DND: record | ⏳ |
| A4 | Bluetooth headphones connected | **Record** where it plays (headset or speaker) | ⏳ |
| A5 | During a phone call | **Record:** does the Adhan interrupt, duck or wait? | ⏳ |
| A6 | Stop it with the notification Stop button, the lock-screen Stop button, a swipe, the power button (screen on and screen off), and volume up and down (mid-range) | Each one stops it within 1 s. A volume press at the end of the range doesn't stop it (Android doesn't report it) | ⏳ |
| A7 | Let it play to the end | The service stops, the notification is removed, the countdown continues | ⏳ |
| A8 | Per-prayer vibrate mode | Vibration and a notification, no audio | ⏳ |
| A9 | Each of the bundled Adhan sounds selected | Each one plays the selected recording | ⏳ |

## 7. Home-screen widget

| ID | Procedure | Expected result | Status |
|---|---|---|---|
| W1 | Add it at 4x2, 4x1 and 2x2 (and a resize) | Each size shows its own layout with nothing clipped. A tap anywhere opens the app | ⏳ |
| W2 | Watch a prayer time pass with the app killed | It flips to the next prayer within about 1 min. During Iqamah (30 min, 15 after Maghrib) it **counts up in red** | ⏳ |
| W3 | Isha + 35 min | The day strip switches to tomorrow | ⏳ |
| W4 | After reboot (R1) and after a time-zone change (T1) | Correct without opening the app | ⏳ |
| W5 | Change the city or the offsets in the app | The widget follows within seconds | ⏳ |

## 8. Other features

| ID | Procedure | Expected result | Status |
|---|---|---|---|
| O1 | Morning and evening adhkar reminders on, app killed | A quiet notification at Fajr + 20 / Asr + 20. A tap opens the matching category. The next day's reminder is armed | ⏳ |
| O2 | Tasbih and reader counter | A light tick per tap, a stronger one at the end of a round | ⏳ |
| O3 | Location denied → manual city | Times for the chosen city. No location prompt on resume | ⏳ |
| O4 | City search | Results only after pressing search, never while typing | ⏳ |
| O5 | Qibla | The instruction turns you **toward** the Kaaba marker. The bearing matches a reference (for example, Algiers ≈ 105°) | ⏳ |
| O6 | Airplane mode | Prayer times, Adhan, widget, adhkar and Qibla all work. Only city names need the network | ⏳ |
| O7 | TalkBack across all five tabs, and the largest font on a small phone | Every control is labelled. No clipped text | ⏳ |

## 9. Countdown notification

Since 5 December 2026 this is a plain notification, not a service. Android
draws the timer in the notification's header (`setUsesChronometer`). The app
re-posts only when the content changes: at the Adhan, at the end of the Iqamah
window, and at Isha + 35 min. See `CountdownNotification.kt`. These checks
cover what the emulator can't show.

| ID | Procedure | Expected result | Status |
|---|---|---|---|
| C1 | Watch the shade across an Adhan with the app killed | Header counts down to 00:00. Within about a second of the Adhan it re-posts as «حان وقت صلاة …», counting **up**, with the caption in red. At Adhan + 30 (15 for Maghrib) it counts down to the next prayer | ⏳ |
| C2 | Same, with the exact-alarm permission revoked | Record how far past zero the timer runs before the re-post. It counts up as "-0:xx" or similar until then. Record what this OEM shows | ⏳ |
| C3 | Isha + 35 min with the app killed | It switches to tomorrow's Fajr. Prayer times in the app and the widget move to tomorrow without opening the app | ⏳ |
| C4 | Android 14+: swipe the notification away on an unlocked phone | It goes. It comes back at the next change (the next Adhan), not before. Settings → countdown off keeps it gone | ⏳ |
| C5 | Reboot; change the time zone; change the clock by hand | It is re-posted with the right prayer and time after each one | ⏳ |
| C6 | Lock screen | It is shown in full (public visibility) with the ticking timer | ⏳ |
| C7 | Leave the phone 24 h, then Settings → Battery → App battery usage | Adhani's share should be close to nil: there is no per-second work any more. Record it | ⏳ |
| C8 | OEM skins (Samsung One UI, Xiaomi HyperOS, …) | The header timer is visible and ticks. Some skins hide the header `when`. If so, record it: the title still gives the prayer and its time | ⏳ |
| C9 | Shade, collapsed, during an Iqamah window and outside one | Record whether the caption line is clipped at the bottom (seen on the Android 16 emulator), and whether it is red (the emulator showed grey). Neither blocks the release. Both decide whether a custom layout is worth it in v1.1 | ⏳ |

---

## Results log

| Date | Device / Android | Build (versionCode, commit) | Tests | Result and notes |
|---|---|---|---|---|
| | | | | |
