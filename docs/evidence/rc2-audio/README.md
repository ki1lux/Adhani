# Evidence: the Adhan recordings shipped from 1.0.0+2

Adhani ships two recordings, both by the same muezzin from the same source.
Both are released under **CC0 1.0 Universal**, which waives all copyright and
related rights worldwide, so they may be copied, modified and distributed,
including commercially, without asking permission or giving credit.

| Ours | Source item (Internet Archive) | Performer | Licence (item page and metadata) |
|---|---|---|---|
| `adhan8.mp3` (full, 3:15; the source is 3:40, trimmed after the adhan's last phrase) | [icr-friday-prayer-1st-adhan-17th-may-2024-9th-dhul-qadah-1445-by-asim-javed](https://archive.org/details/icr-friday-prayer-1st-adhan-17th-may-2024-9th-dhul-qadah-1445-by-asim-javed) | Asim Javed ("Called by: Asim Javed") | CC0 1.0 Universal, `licenseurl` = https://creativecommons.org/publicdomain/zero/1.0/ |
| `adhan9.mp3` (short, 1:15) | [icr-friday-prayer-2nd-adhan-17th-may-2024-9th-dhul-qadah-1445-by-asim-javed](https://archive.org/details/icr-friday-prayer-2nd-adhan-17th-may-2024-9th-dhul-qadah-1445-by-asim-javed) | Asim Javed | same |

- **Recorded:** 17 May 2024, at a Friday prayer at "ICR".
- **Uploaded:** 18 May 2024.
- **Uploader:** the account that has archived that mosque's Friday services since 2017 (over 1,400 items: khutbahs, salahs and adhans).
- **Licence:** these two items carry CC0. The uploader's older adhan items carry no licence and are **not** used.

## Archive

`raw/` holds the items' metadata JSON (`archive.org/metadata/<id>`) and their
HTML pages, retrieved 5 Dec 2026 18:07 UTC. `raw/MANIFEST.txt` gives their
SHA-256. `raw/` is git-ignored on purpose, because the metadata contains the
uploader's e-mail address. Keep a backed-up copy of it, plus PDFs of both item pages.

## The files

| | Original (from the item) | SHA-1 (IA metadata = downloaded) | Shipped | SHA-256 of shipped file |
|---|---|---|---|---|
| full | `ICR_Friday_Prayer_1st_Adhan_…_by_Asim_Javed.wav`, 44.1 kHz, 32-bit, 2-ch (identical channels), 219.74 s | `0d251a22a12ad47999032426c4846ce78c8db542` | `res/raw/adhan8.mp3`: 195.20 s, 3,124,243 bytes | `2c50832dfccea5d62aae8ae8c5592395bbc783a02612ef8a349670e421ac1782` |
| short | `ICR_Friday_Prayer_2nd_Adhan_…_by_Asim_Javed.wav`, same format, 74.92 s | `1d39ec0c08c02a367e59098f0581ff3d74ccd913` | `res/raw/adhan9.mp3`: 74.92 s, 1,199,541 bytes | `06ae417959a27e10c448dfb39de9de80477c4279ff736d7e54adca86827fd02f` |

**Processing.** Down-mix to mono (the channels are bit-identical), a 30 ms
fade-in, then 128 kbps CBR MP3 with no tags. No level change.

- **`adhan8`** is cut at 195.2 s, with a 0.8 s fade-out from 194.4 s. The
  source runs on for 26 s after the adhan's last phrase (193.7 s), with
  non-adhan audio, and is itself cut off. You approved this trim on 5 Dec.
- **`adhan9`** is not trimmed; it has a 0.3 s fade-out at its own end.

Re-running the command below reproduces both hashes exactly.

```
ffmpeg -i <1st>.wav -t 195.2 -af "pan=mono|c0=c0,afade=t=in:d=0.03,afade=t=out:st=194.4:d=0.8" -ar 44100 -c:a libmp3lame -b:a 128k -id3v2_version 0 -map_metadata -1 adhan8.mp3
ffmpeg -i <2nd>.wav           -af "pan=mono|c0=c0,afade=t=in:d=0.03,afade=t=out:st=74.61:d=0.3"  -ar 44100 -c:a libmp3lame -b:a 128k -id3v2_version 0 -map_metadata -1 adhan9.mp3
```

**Measured levels (shipped):**

| File | Integrated loudness | True peak |
|---|---|---|
| `adhan8.mp3` | −14.6 LUFS | −2.8 dBTP |
| `adhan9.mp3` | −16.2 LUFS | −2.9 dBTP |

The recordings they replace ranged from −10.5 to −16.0 LUFS. In the originals,
the floor between phrases sits about 20 dB under the voice, which suggests a
mosque mixer feed: room reverb and low hum, but no street noise.

## Audio review (5 Dec 2026, machine analysis only)

Nobody has listened to these files yet. The review below is signal analysis:

- phrase segmentation;
- pitch per phrase (autocorrelation);
- matching of repeated phrases (MFCC + DTW);
- level, clipping and DC checks.

It can show structure. It can't understand words. A human listen is still
required.

| | `adhan8` (full) | `adhan9` (short) |
|---|---|---|
| Clipping / distortion | None: peak −2.6 dBFS in the 32-bit original, flat factor 0, DC ≈ 0 | None (same checks) |
| Start | Voice from 0.15 s, after room tone. Not cut in mid-word | Voice from 0.3 s. Clean |
| Sung phrases | **12, ending at 193.7 s.** Repeated phrases match their twins: 1 and 2 with 12 (the takbir), 4 with 13 (the shahada, which contains «لا إله إلا الله»), and the hayya pairs 8/10 and 9/11, which share one melodic pattern. A complete adhan | 11 segments, one apparently holding two phrases, so about 12. All sung, at 280–360 Hz, 86–100% voiced. 1 and 2 match 10 (takbir) |
| Other content | **193.7–219.7 s: about 26 s of something else.** A clearly lower voice (about 190–200 Hz against 290–400 Hz) that is only 58–78% voiced. Most likely the du'a after the adhan, or speech. **The recording is cut off during it** | None found |
| End | Abrupt: the file ends while that section is still sounding | Natural decay, then the 0.3 s fade |
| Silences | No gaps over 3.5 s. One quiet 0.5 s noise at 76.9 s (about 18 dB under the voice; a breath or rustle) | Pauses of 0.4–0.9 s between phrases |

**Verdict.** The table above describes the sources as received.

- **`adhan8`, before the trim:** not suitable as received, because of the
  extra audio and the cut ending.
- **`adhan8`, after the trim (approved and applied 5 Dec):**
  - It decodes sample-identical to the untrimmed file up to 194.3 s
    (correlation 1.000000), so nothing before the fade changed.
  - All 12 sung phrases are intact, and the last ends at 193.70 s.
  - The voice dies away on its own, before the fade begins: −14 dB at
    192.0 s, −31 dB at 193.5 s, −35 dB at 194.0 s.
  - Nothing after 193.7 s rises above −32.8 dB (room tone and reverb).
  - The fade ends at −83 dB.
  - The lower second voice is gone.
- **`adhan9`:** suitable as it stands.
- **Still needed:** a human listen of both, to confirm the words. This is on
  the device checklist.

## What this evidence is, and what it is not

- **It is:** a CC0 waiver applied by the uploading account, on the items
  themselves, which name the performer.
- **The open question:** whether the uploader had the authority to waive
  the **performer's** rights. CC0 waives only what the person applying it
  holds. This uncertainty is reduced, not eliminated.
- **It is not:** a written statement from Asim Javed. Neither item says who
  made the recording or that the performer agreed to the CC0 release. The
  inference that the mosque recorded its own service, and published it with
  the caller's name in the title, is reasonable but unconfirmed.
- **Not established:** "ICR" is not expanded anywhere in the items.
- **If the performer or the mosque objects:** remove the file in an update, as
  for any rights complaint (`PUBLISHING_RESEARCH.md` §5.4).

## Why these, and not the others checked

On 5 Dec 2026 these were the only adhan recordings found that met all of the
following:

- **Licence:** a formal free licence (CC0) on the item itself, not a "Public
  Domain Mark" or a site-wide term.
- **Performer:** named, with the recording made where he performs.
- **Origin:** not a broadcast, TV, CD or YouTube rip, and not a field
  recording of a loudspeaker.
- **Content:** complete, and usable as an alarm.

What else was checked and why it was set aside:

- **Isha adhan by Moazzam Mirza** (the performer apparently uploaded it
  himself). It is marked with the Public Domain Mark. Creative Commons says
  the PDM is for works already free of copyright, and that creators should use
  CC0. Kept as a backup.
- **Freesound CC0 field recordings** (e.g. 133832). The muezzin is
  unidentified, and most are recorded through a loudspeaker.
- **Wikimedia Commons files.** CC BY-SA, or provenance problems.
- **Pixabay.** Its licence bars standalone redistribution.
- **Cambridge "Voices and Faces of the Adhan"** and **Kroos/Green Field
  Recordings.** Both CC BY-NC-ND.
- **Archive.org items carrying famous reciters' or Makkah/Doha broadcast
  audio** under PDM or CC0. The uploaders cannot have had those rights.
