# Google Play submission

What you have to do to get Red Panda onto Google Play. Counterpart of `appstore/README.md`.
Port status: `ANDROID.md`, issue #21. Don't submit before phases 2–4 are in: a store build with
no tiles, widget or reminders would only be the list.

Same promise as on iOS: **no data collected, no analytics, no tracking, no server.**

## 1. Developer account (once, takes days)

- [ ] Create a Play Console account at <https://play.google.com/console/signup> as an **organisation**
      (Mas Datos GmbH), not as a personal account. US$ 25, once.
  - Organisation accounts need a **D-U-N-S number** for the GmbH (free at dnb.com; can take up to
    ~30 days if Mas Datos isn't listed yet; check first, it often already is).
  - Why organisation: new *personal* accounts must run a closed test with at least 12 testers for
    14 days in a row before they may publish to production. Organisation accounts don't.
  - Google verifies identity, address and a phone number; keep an official document and a
    company email ready (a `@masdatos.ch` address, not a private one, shows as the contact).
- [ ] **Trader status** (EU Digital Services Act): Play Console > Account details > declare as trader.
      Address, phone and email are then shown on the listing in the EU, as on the App Store.
- [ ] Payments profile: not needed, the app is free with no purchases.
- [ ] Android developer verification: Google is rolling out identity checks for all Android apps.
      Play Console accounts are verified through step 1; check under Play Console > Settings that
      the package name `ch.masdatos.redpanda` is listed as registered to you.

## 2. Create the app

Play Console > Create app:

| Field | Value |
| --- | --- |
| App name | Red Panda (max 30 characters per language) |
| Default language | English (United Kingdom), en-GB |
| App or game | App |
| Free or paid | Free (can't be changed to paid later) |
| Declarations | Developer Program Policies, US export laws: accept |

The package name is fixed by the first upload: `ch.masdatos.redpanda` (same as the iOS bundle id).
It can never change.

## 3. Upload key (on your Mac, once)

```sh
keytool -genkeypair -v -keystore ~/keys/red_panda_upload.jks \
  -keyalg RSA -keysize 2048 -validity 10000 -alias upload
cp android/key.properties.example android/key.properties   # fill in path + passwords
```

- `android/key.properties` and `*.jks` are git-ignored. **Never commit them.**
- Back up the `.jks` and its passwords in your password manager. With Play App Signing (mandatory,
  step 4) Google holds the real signing key; if you lose the upload key you can ask Google to reset
  it, but that takes days.

## 4. First build and internal test

```sh
make check          # analyze + tests
make aab            # build/app/outputs/bundle/release/app-release.aab
```

- `pubspec.yaml` `version: x.y.z+N`: Play needs a **higher N (versionCode) for every upload**, even
  across tracks. iOS and Android may share it.
- Play Console > Test and release > **Internal testing** > Create release > upload the `.aab`.
  Accept **Play App Signing** when asked.
- Testers: an email list (up to 100); they join via the opt-in link. Internal builds are available
  within minutes, without review.
- In the App bundle explorer check: **16 KB page size: supported** (required for apps targeting
  Android 15+; the Rive native library is the one to watch). Target API level must be 36 (it is).
- Test on a real Pixel and a Samsung before going further.

## 5. App content (Policy > App content)

All must be green before any review.

| Section | Answer |
| --- | --- |
| Privacy policy | `https://goosalex.github.io/red_panda/en/privacy/` (needs GitHub Pages, see `appstore/README.md` §1). **Add an Android section first**, see §8 |
| App access | All functionality is available without special access (no login) |
| Ads | No, the app contains no ads |
| Content rating | IARC questionnaire: category *Utility, Productivity, Communication or Other*; answer No to everything (no violence, sexuality, gambling, user-to-user communication, location *sharing*). Expected: PEGI 3 / Everyone |
| Target audience | 13+ (any choice including under-13s pulls the app into the Families policy; not worth it) |
| News app | No |
| Government app | No |
| Financial features | None |
| Health | None |
| Data safety | See §6 |
| Foreground service permissions | Once phase 5 (voice notes) ships: declare type **microphone**, "records a voice note the user started", with a short screen recording |
| Location permissions | Once phase 6 (leave basket by place) ships: declare **background location**, see §7 |
| Exact alarms | Not used (reminders are inexact on purpose); nothing to declare |

## 6. Data safety form

- Does the app collect or share any of the required user data types? **No.**
- Is all user data encrypted in transit? Answer only appears if you collect data; with "No" above
  the form ends.
- Why "No" is honest, per type:

| Data | Where it goes | Collected? |
| --- | --- | --- |
| Notes, voice notes, categories, bamboo | App's private storage on the phone | No, never leaves the device |
| Same, in Android's own backup | The user's Google account, via the system backup the user turned on | No: handled by Android for the user, not by us. Check Google's Data safety help ("data collection" definition) again when filling in |
| Location (leave basket, phase 6) | Geofence in Google Play services on the phone; not sent by the app | No, processed on the device only |
| Voice for transcription (phase 5) | The phone's speech recogniser; on-device where available | No, if on-device only. **If the implementation ever falls back to a cloud recogniser, this changes to "Audio: voice recordings, collected, not shared, processed ephemerally"** |

No third-party SDKs: dependencies are Flutter, path_provider, intl, rive (all local).

## 7. Background location (only when phase 6 ships)

Google reviews this strictly. Needed, or the update is rejected:
- [ ] An **in-app disclosure screen** before the permission prompt: what (location in the
      background), why (remind you of the basket when you leave), that nothing leaves the phone.
      Wording must start with the purpose, not with "Allow".
- [ ] The permission is asked in two steps: "While using the app" first, then a button to
      "Allow all the time" in system settings.
- [ ] Play Console declaration: description of the feature and a **video** (≤ 30 s, YouTube unlisted
      link) showing disclosure → prompt → leaving the place → notification.
- [ ] Plan B if rejected: ship the leave basket with Wi-Fi only and remove the permission.

## 8. Texts, translations, privacy pages

- [ ] **Store listing** per language (Grow > Store presence > Main store listing, + Translations):
  - Short description: max 80 characters (no App Store equivalent; write new).
  - Full description: max 4000 characters. Start from `appstore/metadata/<locale>/description.txt`
    but **rewrite every iOS term**: no Lock Screen controls, Control Centre, Action Button, Siri,
    iCloud. Android hooks: Quick Settings tiles, Home Screen widget, share, launcher shortcuts,
    the Wi-Fi leave basket.
  - No "best", "#1", "free" or emoji spam in the name or short description (policy).
  - Play locales: en-GB, en-US, fr-FR, de-DE, es-419, it-IT, ja-JP, ar.
- [ ] **Privacy policy** (`docs/<lang>/privacy.md`, 7 languages): add Android: no iCloud; Android's
      own backup; location via Google Play services geofencing on the device; speech via the phone's
      recogniser. Remove nothing from the iOS part.
- [ ] **Support page**: Android tips (battery optimisation on Xiaomi/Oppo/Samsung can delay
      reminders; how to add the tiles and widget).

## 9. Graphics

| Asset | Size | Source |
| --- | --- | --- |
| App icon | 512 × 512 PNG, 32-bit, ≤ 1 MB, square (Play rounds the corners itself) | `marketing/app_store/icon/app_icon_happy_1024.png`, scaled |
| Feature graphic | 1024 × 500 JPG or 24-bit PNG (no transparency), required | the sleeping-panda banner, recropped (`tool/store_art/make_store_art.py`) |
| Phone screenshots | 2–8 per language, 9:16, at least 1080 px wide for featuring | to make: Android screenshots (status bar and navigation are Android's) |
| Tablet screenshots | 7" and 10", optional; without them the app looks unoptimised on tablets | to make |

Don't reuse the iPhone screenshots: Play rejects or demotes listings showing another platform's UI.

## 10. Release

- [ ] Countries: all (EU needs trader status, §1).
- [ ] Promote the internal build to **Production** (or first a closed/open test if you want public
      feedback). First review: a few days; later updates usually hours to a day.
- [ ] Use a **staged rollout** (for example 20 % → 100 %) for updates; it can be halted if crash
      reports (Android vitals) spike.
- [ ] Later: automate uploads with fastlane `supply` and a Play Developer API service account, like
      `make upload` on iOS.

## Recurring

- Each August Google raises the minimum target API level for updates (one year behind the newest
  Android). Bump `targetSdk` in `android/app/build.gradle.kts` before then.
- Re-check Data safety whenever a dependency or a feature touches data.
