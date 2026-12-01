# Privacy Policy — Adhani (أذاني)

**Last updated:** 1 December 2026
**Applies to:** Adhani for Android (`com.ki1lux.adhani`)

Adhani is a prayer-times, Adhan and Qibla app. This policy explains exactly
what the app does with your data. It is short because the app collects very
little.

---

## Summary

- Adhani has **no accounts, no sign-in, and no analytics or advertising SDKs.**
- The developer operates **no server** and therefore **stores nothing about you.**
- **Prayer times, the Hijri date and the Qibla direction are calculated on your
  device.** Your location is not sent anywhere to calculate them.
- **Your location is sent off the device for one thing only: finding the name
  of your city** — to OpenStreetMap, or to Android's built-in geocoder (operated
  by Google) when OpenStreetMap can't be reached.
- Everything else — your settings, chosen Adhan recording and today's prayer
  times — is stored **only on your device**.

---

## What the app collects, and why

### Location

**What:** Your device's latitude and longitude, while the app is in use.

**Why:** Prayer times and the Qibla direction are both functions of where you
are. Both are calculated on your device by the open-source
[Adhan](https://github.com/batoulapps/adhan-java) library; no coordinates leave
the device for that.

**When it leaves the device:** only to show the name of your city. Your
coordinates — and, if you search for a city by name, the text you type — are
sent to:

| Service | Operator | When | Policy |
|---|---|---|---|
| Nominatim (`nominatim.openstreetmap.org`) | OpenStreetMap Foundation | To name your city from your coordinates, and when you search for a city by name | <https://osmfoundation.org/wiki/Privacy_Policy> |
| Android's geocoder | Google (part of Android on devices with Google Play) | Only when Nominatim can't be reached, and when you set a city with the «بحث» button | <https://policies.google.com/privacy> |

These requests are made over HTTPS and contain only coordinates or a city name
— no device identifier, no account, nothing that identifies you personally. As
with any internet request, the service receiving it can see your device's IP
address.

**Location is never collected while the app is in the background.** Adhani does
not request the `ACCESS_BACKGROUND_LOCATION` permission.

**You can decline.** If you refuse the location permission, the app keeps
working: you can choose your city by hand on the prayer-times screen, and prayer
times are calculated from the last coordinates the app stored.

Your last known coordinates are stored on your device so prayer times can be
calculated with no connection at all. They are not transmitted anywhere else.

### Everything stored on your device only

Held in the app's private storage, readable by no other app, and deleted when
you uninstall Adhani:

- Today's prayer times, so alarms and the home-screen widget work while the
  app is closed
- The Hijri date, your city name and last known coordinates
- Your settings: calculation method, which prayers play the Adhan, which Adhan
  recording, and whether the countdown notification is shown

None of this is backed up to the cloud — the app sets `allowBackup="false"`.

---

## What the app does **not** do

- No advertising, no ad identifiers, no ad networks
- No analytics, crash-reporting or telemetry SDKs
- No contacts, photos, microphone, camera, files or SMS access
- No data sold or shared with anyone for any purpose
- No user accounts, so no email address, name or password is ever collected

---

## Permissions the app requests, and why

| Permission | Why it is needed |
|---|---|
| `ACCESS_FINE_LOCATION` / `ACCESS_COARSE_LOCATION` | Calculate prayer times and the Qibla bearing for your position |
| `INTERNET` | Look up the name of your city |
| `ACCESS_NETWORK_STATE` | Required by Android's WorkManager library, which the app uses to refresh prayer times once a day |
| `POST_NOTIFICATIONS` | Show prayer alerts and the countdown notification |
| `SCHEDULE_EXACT_ALARM` | Sound the Adhan at the exact minute of each prayer. Without it you are still alerted, but possibly a few minutes late, and on recent Android versions possibly with a notification and vibration instead of the Adhan recording |
| `RECEIVE_BOOT_COMPLETED` | Re-arm your prayer alarms after the device restarts |
| `WAKE_LOCK`, `VIBRATE` | Wake the device to play the Adhan; vibrate for reminders |
| `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK` | Play the Adhan reliably when the app is closed |
| `FOREGROUND_SERVICE_SPECIAL_USE` | Keep the live countdown notification accurate. You can switch this off in Settings |

---

## Children

Adhani is suitable for all ages and does not knowingly collect any data from
children. It has no accounts, no user-generated content and no advertising.

---

## Your choices

- **Decline location** at the disclosure prompt, or revoke it later in Android
  Settings → Apps → Adhani → Permissions. Choose your city manually instead.
- **Turn off the countdown notification** in the app's Settings screen.
- **Delete everything** by uninstalling the app; all stored data goes with it.

---

## Changes to this policy

If this policy changes, the "Last updated" date above changes with it and the
new version is published at this address before the change takes effect.

---

## Contact

Questions about this policy or your data:

**Ahmed Khalil Benfiala** — khalilbenfiala001@gmail.com
<https://github.com/ki1lux>
