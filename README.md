# Red Panda

Repo: https://github.com/goosalex/red_panda

Quick-capture notes for iPhone (Lock Screen control, Control Center, Action Button, Siri)
with a cheerful red panda mascot. Design doc: https://claude.ai/artifact/Lqv8riwdN7aw2CBStJLu8q

## Layout

| Path | What |
| --- | --- |
| `lib/` | Flutter app: note list, ticking off, streak/XP, bamboo, categories, deadlines |
| `lib/ui/panda/` | Panda stage: drawn placeholder poses (sleeping, curious, excited, sad); swap in image frames via `assets/panda/`. Ticking an item off plays the clips `assets/panda/wake.webp` (only when the panda was asleep) and `cheer.webp` back to back (made from `marketing/mascot/red_panda_{wake,cheer}.mp4` by `tool/panda_art/make_cheer.py`) |
| `lib/ui/mascot.dart` | Old face painter (the app icon now comes from `marketing/`, `make icon`) |
| `marketing/`, `tool/store_art/` | Mascot artwork, App Store icon and screenshots in every language (see `marketing/README.md`) |
| `lib/logic/`, `lib/gamification/` | List order and filters, bamboo stash (pure Dart, unit-tested) |
| `ios/Shared/` | Swift shared by app + extension: storage, App Intents, voice recorder |
| `ios/RedPandaControls/` | Widget extension: Lock Screen / Control Center controls, Live Activity |
| `ios/RedPandaShare/` | Share extension: shared text becomes items (`ios/Shared/SharedText.swift` splits it; check with `tool/share_text_check`) |
| `ios/Runner/LeaveBasket.swift` | Leave basket reminder: geofence (CLMonitor) and Wi-Fi drop, plus a Shortcuts action |
| `ios/Runner/` | Flutter host app; `AppDelegate.swift` exposes the App Group path to Dart |
| `scripts/setup_xcode_targets.rb` | Re-applies the Xcode target setup (already applied) |
| `ios/*/PrivacyInfo.xcprivacy` | Privacy manifests: no tracking, no collected data |
| `docs/` | Privacy policy and support pages per language (GitHub Pages: main, /docs) |
| `appstore/` | App Store texts (`metadata/`), screenshots and the submission guide (`README.md`) |
| `tool/appstore/store_texts.py` | Writes `appstore/metadata/` |
| `tool/screenshots/shoot.sh` | Records the App Store screenshots (iPhone 6.9", iPad 13", every language) |

Bundle ids: `ch.masdatos.redpanda`, `ch.masdatos.redpanda.controls`, `ch.masdatos.redpanda.share`; App Group `group.ch.masdatos.redpanda`.
Minimum iOS 18.

## First build on the Mac

```sh
make setup          # creates ios/Flutter/Signing.xcconfig -> set DEVELOPMENT_TEAM
make check          # analyze + tests
make sim            # simulator build, no signing
make run-device     # iPhone 17 Pro over USB/Wi-Fi
```

The first signed build registers the App IDs and App Group on the team automatically
(automatic signing). If Xcode complains, open `ios/Runner.xcworkspace` once, select the
Runner and RedPandaControls targets > Signing & Capabilities, and pick the team.

## Release

`make ipa` then `make upload` (App Store Connect API key, see Makefile), or open the ipa in Transporter.

## Data files (App Group container)

`notes/<id>.json` (schema shared with `ios/Shared/NoteStore.swift`), `categories.json`,
`settings.json` (per device), `shared_settings.json` (morning tidy-up choice, synced),
`panda_state.json` (bamboo, and `retiredTicks`: ticks of deleted items, so deleting keeps the score).

## Rive mascot contract (v0.1, unused since v0.2's panda stage)

State machine `Panda`; triggers `greet`, `celebrate`, `sad`; number `streak`.
Save the file as `assets/rive/red_panda.riv`.
