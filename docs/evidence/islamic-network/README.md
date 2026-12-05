# Evidence: Islamic Network (AlAdhan) and the Adhan recordings

The record of what Islamic Network, the distributor of the Adhan recordings
that Adhani ships, has said about using them. Kept in case Google asks for
evidence of rights or a rights holder complains. The analysis is in
`PUBLISHING_RESEARCH.md` §5. This file is the evidence only.

**What this evidence is:** written consent to use the files, from the
distributor's staff. **What it is not:** a licence or authorisation from the
copyright holders. The same staff say the copyright belongs to the
mu'adhins and that Islamic Network can't grant permission on their behalf.

## Archive

`raw/` holds the forum's public API responses (JSON), unedited, one file per
thread and one per post. `raw/MANIFEST.txt` gives each file's source URL and
SHA-256, and the retrieval time (5 Dec 2026, 17:31 UTC, unauthenticated).
The full, exact wording of every statement below is in those files
(`contentHtml`). `raw/` is git-ignored on purpose: the posts are written by
other people, and this repo is public. Keep a copy of it, and of PDFs of the
pages, somewhere backed up.

**Still to add (you):** the screenshot of post 1106 that you took in August.
Suggested name: `2026-08-06-thread-264-post-1106.png`, kept alongside this
file. Its source is thread 264, post 1106, and its date 6 Aug 2026 10:06 UTC.

## Statements by Islamic Network staff

Staff = the forum accounts `meezaan` and `gokboru`, both in the forum's
**Admin** and **Staff** groups, per the API's `groups` data. Times are the
posts' `createdAt`, in UTC. Quotes are short extracts; see the archive for
the full text.

| Thread | Post (id) | Author | Date (UTC) | Key statement (extract) | Concerns |
|---|---|---|---|---|---|
| [264](https://community.islamic.network/d/264-permission-to-bundle-adhan-audio-in-a-published-free-android-app) — **ours** | #2 (1106) | gokboru | 2026-08-06 10:06 | "available anyone to use as they see fit" · "the reciters still retain their copyrights" · "no attribution requirements per se" | Our question (#1, id 1103, 2026-08-05 20:35): all 7 recordings, bundled in the APK, offline via AlarmManager, free app on Google Play |
| 264 | #3 (1426) | us | 2026-12-05 17:12 | Follow-up: asks whether this covers bundling and redistribution through Google Play, and whether any recording has its own restrictions | **Unanswered** at retrieval |
| [232](https://community.islamic.network/d/232-request-to-use-your-adhan-audio-in-a-non-commercial-islamic-app) | #2 (1010) | meezaan | 2026-05-08 11:24 | "It is permitted and there are no conditions per se." | Another developer bundling the files in a free app |
| 232 | #6 (1017) | meezaan | 2026-05-09 03:49 (edited 03:51) | Repeats the "yes"; bundling makes the CDN rate limit irrelevant | Same developer, after asking explicitly about bundling plus store distribution |
| [255](https://community.islamic.network/d/255-permission-to-bundle-an-adhan-audio-file-in-our-android-app-nurafiq) | #2 (1088) | gokboru | 2026-07-16 03:02 | "Yes. No. No." | Answers: bundle offline? / attribution required? / redistribution restrictions? |
| [256](https://community.islamic.network/d/256-audio-licensing-query-for-azan-pro-app) | #2 (1090) | gokboru | 2026-07-17 13:12 | "the copyright, nonetheless, belongs to the mu'adhins" | Also calls the files "public domain", in the same sentence |
| [296](https://community.islamic.network/d/296-adhan-audio-licensing-inquiry-following-your-quran-recitation-licensing-model) | #2 (1208) | meezaan | 2026-09-30 02:44 | "The Adhan files are also sourced from the public domain." | Also says that's all the legal information they can provide |
| [319](https://community.islamic.network/d/319-adhan-recordings-who-are-the-muezzins-and-confirmation-of-use) | #2 (1263) | gokboru | 2026-10-26 10:31 | The muezzins are listed in the player on aladhan.com's `/play` page | No provenance given |
| [326](https://community.islamic.network/d/326-permission-to-bundle-four-adhan-recordings-in-a-free-app-quran-azkar) | #2 (1274) | meezaan | 2026-10-27 20:27 | "we cannot give any written confirmations" · "there is no permission for us to grant" | The question named a9, a1, a2, a11, four of the five we ship |
| [337](https://community.islamic.network/d/337-permission-and-credit-for-bundling-adhan-audio) | #2 (1296) | meezaan | 2026-11-09 18:20 | "we cannot grant permission for their usage" · reciters "can come and ask you to remove them" | Says the copyright belongs to the reciters |
| [340](https://community.islamic.network/d/340-permission-to-bundle-a-short-adhan-clip-a4mp3-in-the-fitdeen-android-app) | #2 (1299) | meezaan | 2026-11-09 18:27 | "We cannot give permission as we are not copyright holders." | a4 (One TV): directs the asker to One TV or Alafasy for express permission |

## Site statements

- [aladhan.com/credits-and-terms](https://aladhan.com/credits-and-terms) (read
  5 Dec 2026): it credits the reciters, and credits Karl Jenkins for the adhan
  from *The Armed Man*. It says the audio files "own and retain their
  respective copyrights". No licence is given.
- [aladhan.com/download-adhans](https://aladhan.com/download-adhans) (read
  5 Dec 2026): lists the seven files on `cdn.aladhan.com/audio/adhans/`, with
  no usage terms.

## The files: what we ship is what they serve

SHA-256 of each recording at three points: the CDN original (streamed and
hashed on 5 Dec 2026; nothing saved), the file in git at tag `v1.0.0+1`, and
the entry inside RC1's bundle (`app-release.aab`, SHA-256 `73c1a06f…70ef`).

| Ours | CDN original | SHA-256 | CDN = tag = RC1 |
|---|---|---|---|
| `adhan1.mp3` | `a9.mp3`: Alafasy, "Yet Another Adhan" | `f75249b8ebd4ec8c31cacbdf8ea9dc9dd3bbbf992cb9e10903e0c0a5fe486abf` | ✅ |
| `adhan2.mp3` | `a1.mp3`: Ahmad al-Nafees | `68c460c82eb977d914738917069d714d3e94eecc648c38e038683b40c79e98ae` | ✅ |
| `adhan3.mp3` | `a2.mp3`: Hafiz Mustafa Özcan | `b0cb4f5d0f1b1e7f0c44112b168ba7c8274ef6a127f2955d335a869f93540c05` | ✅ |
| `adhan6.mp3` | `a7.mp3`: Alafasy, "Another Adhan" | `c9ae6f1f750a5f6c7248e64ba9364ce327d3fe2671a4aec6043b1fc4c8f37db2` | ✅ |
| `adhan7.mp3` | `a11-mansour-al-zahrani.mp3`: Mansour Al-Zahrani | `aa900fd91c1a25a195951c4b7a8c094e06e94cab2664777cb1b3e9993a7e79da` | ✅ |

Method: each CDN file was streamed through `shasum`/`hashlib` without being
saved. A first pass with a 120 s timeout cut off two streams (a1, a7) and
gave false mismatches. Re-run without a timeout, the byte counts were exact
(3,418,938 and 3,881,483) and curl exited 0. Both matched, and so did their
MD5 against the CDN's ETag. The git file is `git show v1.0.0+1:<path>`; the
RC1 entry is `base/res/raw/<file>` inside the bundle.

Not shipped (removed for v1; still in git history before `24a0990`):
`adhan4.mp3` = `a3.mp3` (Karl Jenkins, *The Armed Man*; its ID3 tags name the
2001 album, track 02 "Call To Prayers") and `adhan5.mp3` = `a4.mp3` (Alafasy,
Dubai One TV).
