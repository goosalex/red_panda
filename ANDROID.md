# Red Panda on Android — port plan

Target: **minSdk 35 (Android 15)**, targetSdk 36 (Android 16). Based on v0.9.1 (iOS).

The Flutter half (everything in `lib/` except `lib/platform/`) is Material and platform-neutral and
carries over. Almost all the work is the native half: everything in `ios/` is Swift against Apple-only
frameworks (WidgetKit, App Intents, ActivityKit, CLMonitor, Speech, iCloud) and has to be rewritten in
Kotlin behind the same `red_panda/app_group` method channel and `red_panda/motion` event channel.

Legend: ✅ works as on iOS · 🟡 works, but differently or with limits · ❌ no Android equivalent

## Feature by feature

| Feature (iOS) | Android 15+ | How |
| --- | --- | --- |
| Note list, ticking, re-order, long-press edit, swipe actions | ✅ | Flutter, unchanged |
| Deadlines, days dial, alarm-clock glyph | ✅ | Flutter, unchanged |
| Bamboo, snooze, streak/XP, tick log, morning tidy-up | ✅ | Pure Dart, unchanged |
| Category clouds, drag to classify, sun/moon filter | ✅ | Flutter, unchanged |
| Panda stage, poses, confetti, twinkling stars | ✅ | Flutter, unchanged |
| Ear wiggle with motion sensor | ✅ | `SensorManager` (game rotation vector) on `red_panda/motion`; drop the iOS-only guard in `lib/platform/motion.dart` |
| 7 languages incl. Arabic RTL | ✅ | ARB as is; native strings (widget, tiles, notifications) move from `.xcstrings` to `res/values-*/strings.xml`; add `locales_config` for per-app language |
| Storage (`notes/*.json`, `categories.json`, …) | ✅ | App's `filesDir` instead of the App Group; widgets/tiles are the same process, so no group container and no `WidgetCache` lock-state workaround |
| Share sheet → items | ✅ | `ACTION_SEND text/plain` intent filter. `SharedText.swift` splitting must be ported (do it in Dart so Android uses the Flutter path; keep the Swift for the iOS extension) |
| Share an item as text | ✅ | `Intent.ACTION_SEND` chooser |
| Nagging notifications, escalation, quiet hours, intensity | 🟡 | See *Notifications* below: needs POST_NOTIFICATIONS, inexact alarms, re-schedule on boot |
| "Remind me later today" | 🟡 | Same, inexact (±minutes) unless exact-alarm permission |
| Home Screen widget (small, medium) with mood panda + buttons | ✅ | Jetpack Glance `AppWidget`; buttons = `actionStartActivity`. Panda = pre-rendered PNG per pose (Glance can't run the Flutter painter) |
| Lock Screen widgets (inline, circular, rectangular) | 🟡 | None on Android 15/16. From Android 16 QPR2 / 17 (AOSP), ordinary home-screen widgets can be placed on the lock screen (opt-out, not opt-in), so the Glance widget gets this for free. But on Pixel they live on a separate page swiped in from the lock screen, three per page, not under the clock; Samsung/Oppo/Vivo do their own thing, and Xiaomi HyperOS 4 has none. No equivalent of the inline line above the clock or the small round slots. Lay the widget out for small sizes and test it locked (no data protection issue: same process). Quick Settings tiles stay the main lock-screen path |
| Control Center controls (Text note, Voice note, Basket) | ✅ | Three `TileService` Quick Settings tiles; open the app via `startActivityAndCollapse(PendingIntent)` (mandatory since 14). In-app "Add tile" button via `StatusBarManager.requestAddTileService` |
| Action Button | ❌ | No such hardware. Substitutes: launcher app shortcuts (long-press icon: Text note / Voice note / Basket, pinnable), Pixel Quick Tap and Samsung side-key can only "open app" |
| Siri phrases (App Shortcuts) | 🟡/❌ | Assistant App Actions are on the way out and Gemini's app integration (App Functions) is not open to all apps. Ship static shortcuts with `capability` declarations and don't promise voice |
| Shortcuts app automation ("Wi-Fi leaves → remind basket") | 🟡 | No stock automation app. Expose an exported, permission-less activity/shortcut that Samsung Modes & Routines, Tasker, etc. can run. Mostly unnecessary, see Wi-Fi below |
| Voice note recording in the app | ✅ | `MediaRecorder` AAC/m4a, foreground service type `microphone` |
| Voice note from tile/shortcut while app closed | 🟡 | Background mic FGS starts are forbidden. Tile/shortcut opens a small translucent activity that starts the FGS and finishes; recording continues with the screen off. Same compromise you made for iOS 26 (#18) |
| Live Activity while recording | 🟡 | The FGS notification with a chronometer and a Stop action. On 16 it can be a promoted "Live Update" (status-bar chip) |
| Speech-to-text of voice notes | 🟡 | **Highest risk.** `SpeechRecognizer.createOnDeviceSpeechRecognizer` + `EXTRA_AUDIO_SOURCE` takes raw PCM, not m4a: either record PCM/WAV alongside, or decode with `MediaCodec`. Language packs vary by OEM (`checkRecognitionSupport` / `triggerModelDownload`); Japanese/Arabic may be missing on non-Pixels. Fallback: bundle Whisper/Vosk (+40–150 MB) or leave untranscribed |
| Leave basket: leave a place | 🟡 | Play Services Geofencing API, exit transition. Needs `ACCESS_BACKGROUND_LOCATION`, granted only in system settings ("Allow all the time"), and a Play Console declaration with a video. Reliable radius is ≥100–150 m: the 50 m default won't fire reliably. Exit latency is minutes. Geofences die on reboot, location toggle, Play Services data clear: re-register on `BOOT_COMPLETED`. No Play Services (Huawei, GrapheneOS without sandboxed GMS) = no geofence |
| Leave basket: Wi-Fi drops | ✅ (better) | `ConnectivityManager.registerNetworkCallback(request, PendingIntent)` fires with the app closed, no Shortcuts automation needed. "Lost Wi-Fi" needs no location permission (only the SSID would) |
| iCloud sync (notes, voice, categories, bamboo) | ❌ | No iCloud. See *Sync* below |
| iPad layout | 🟡 | Tablets/foldables: targetSdk 36 ignores orientation and resizability locks on ≥600 dp, so the app must resize freely. Readable column already helps; test split screen and fold/unfold |
| Blue links into Settings + recorded walkthroughs | 🟡 | Drop most walkthroughs: Android can deep-link straight to the right screen (app details, notification settings, location permission, exact alarms), and `AppWidgetManager.requestPinAppWidget` / `requestAddTileService` add the widget and tiles from inside the app. OEM Settings differ (Pixel vs One UI), so recorded screenshots would be wrong for half the users anyway |
| Quick capture page with previews | 🟡 | Redo for Android spots: tiles, launcher shortcuts, widget, share |
| Glyphs (SF Symbols templates) | 🟡 | Vector drawables for tiles and notification small icon (monochrome); adaptive app icon with monochrome layer for themed icons |
| Privacy manifests, App Store texts/screens | 🟡 | Play Data safety form, Play listing texts, 1024×500 feature graphic; `tool/store_art` can produce Play sizes |

## Things that need a decision

### Sync
The Dart merge (`lib/storage/cloud_sync.dart`) syncs two **folders**; iCloud gives a folder, Android gives none.

1. **v1: no live sync.** Android Auto Backup (≤25 MB, daily, restores on a new phone) covers losing a phone. Cheap.
2. **Google Drive `appDataFolder`** via REST: needs Google sign-in, OAuth consent screen and a transport that downloads into a local mirror folder so `CloudSync` can stay. Android↔Android only.
3. **iPhone↔Android sync**: neither iCloud nor Drive serves both without adding Google sign-in to the iOS app too, or running your own backend — which contradicts "no collected data" in the privacy policy.

**Decided (issue #21): option 1.** iPhone and Android are separate worlds; Android ships without sync.
Later: option 2 for Android↔Android, issue #22 (fast polling while the app is open, background sync only for the widgets).

### Notifications
- `POST_NOTIFICATIONS` is a runtime prompt; refused = no nagging at all. Ask at a meaningful moment (first deadline set), not at launch.
- Exact alarms: `SCHEDULE_EXACT_ALARM` is denied by default for new installs, and Play only allows `USE_EXACT_ALARM` for alarm/calendar apps. Use inexact `setWindow`/`setAndAllowWhileIdle`; nagging doesn't need minute precision. Quiet-hours shifting stays, it's just arithmetic.
- No 64-pending limit, but alarms don't survive reboot or app update: reschedule on `BOOT_COMPLETED` / `MY_PACKAGE_REPLACED` from the stored notes (Kotlin, without starting Flutter), or with WorkManager.
- One channel per escalation level, so users can silence "persistent" without losing "gentle". Android users kill apps that over-notify; keep the default at *gentle*.
- OEM battery killers (Xiaomi, Oppo, some Samsung) delay or drop alarms and geofences. Nothing to fix in code; mention in support pages.

### Reuse native code via plugins or write Kotlin?
Write Kotlin behind the existing channel; the Dart side already treats native as a black box with `MissingPluginException` fallbacks. Packages worth using instead of hand-rolling: `home_widget` (widget ↔ Flutter data, can render a Flutter widget to PNG for the panda), `flutter_local_notifications` (if you'd rather schedule from Dart on Android). Keep the method names (`scheduleReminders`, `leaveBasketSync`, `startRecording`, …) identical so Dart doesn't change.

## Phases

1. **Skeleton** — `flutter create --platforms=android .`, package `ch.masdatos.redpanda`, minSdk 35, edge-to-edge (forced on 15) and predictive back checked, storage path, `isPad` → "is large screen". Result: the app runs, everything native no-ops. *(small)*
   - Done: `android/` with id `ch.masdatos.redpanda`, minSdk 35 / targetSdk 36, release signing from `android/key.properties`, predictive back, `MainActivity.kt` answering `containerPath`, `isPad`, `openAppSettings`, `openUrl`, `share`, `takeCompose`/`takeBasket`; `make apk` builds.
   - Done: iOS-only parts hidden behind `Device` flags in `lib/platform/device.dart` (`cloudSync`, `reminders`, `voiceNotes`, `leaveReminder`; each turns on when its phase lands); blue Settings links open Android's app settings instead of iOS walkthroughs; adaptive launcher icon (`tool/app_icon/make_android_icons.py`, part of `make icon`); ear wiggle from the gravity sensor (`Motion.kt`); per-app language (`locales_config.xml`).
   - Open: run on a device (edge-to-edge insets, back gesture, tablet layout); monochrome icon layer for themed icons; texts that still mention iCloud (tidy-up note, privacy page) — phase 7.
2. **Capture paths** — share target, launcher shortcuts, three Quick Settings tiles, `takeCompose`/`takeBasket`. *(small)*
   - Done: Quick Settings tiles Text note and Panda's basket (`Tiles.kt`), with "Add tile" buttons on the Android Quick capture page; launcher shortcuts (`res/xml/shortcuts.xml`); share target (text and links) with an "Add to Red Panda" sheet to untick items (`lib/ui/share_sheet.dart`); share splitting ported to Dart (`lib/logic/shared_text.dart`, same cases as `tool/share_text_check`); glyphs from `tool/glyphs/make_glyphs.py --android`; native texts in 7 languages (`res/values-*/strings.xml`).
   - Moved: the Voice note tile and shortcut come with phase 5. Sharing into the leave basket (iOS share sheet switch) comes with phase 6.
   - Open: try on a device: tile from the lock screen (asks to unlock), shortcut pinning, sharing from Chrome / Keep / WhatsApp.
3. **Notifications** — reminders, channels, quiet hours, boot reschedule. *(medium)*
4. **Home Screen widget** — Glance, small + medium, mood panda images, open count, buttons, in-app "Add widget". *(medium)*
5. **Voice notes** — recorder FGS, translucent start activity, notification with Stop; then transcription spike on a Pixel and a Samsung in all 7 languages before committing to an approach. *(large, risky)*
6. **Leave basket** — Wi-Fi callback first (easy, reliable), then geofence + background-location flow + Play declaration. *(medium, review risk)*
7. **Polish & store** — Android Quick capture page, replace walkthroughs with deep links, strings.xml in 7 languages, icons, Data safety, listing, screenshots, internal testing track. *(medium)*

Sync is out of scope until the decision above.

## Open risks
- Transcription quality and language coverage across OEMs (phase 5 spike decides).
- Play review of background location: if rejected, ship Wi-Fi-only leave basket.
- Lock-screen presence is much weaker than on iOS; the "Lock screen" selling point in the store texts must change.
- Testing needs real devices: at least a Pixel (stock) and a Samsung (One UI, battery management).
