# Bucket List Bingo (iOS)

A yearly 4×4 bingo card of personal goals. Mark goals in progress or done, log progress with
photos, get a bingo for four in a row and a blackout for all sixteen, then share the card as an
image. Native SwiftUI port of the self-hosted *Bucket List Bingo* web app, with **no server**:
data lives on the phone (Core Data) and syncs through the user's own iCloud. Families share
cards with CloudKit sharing (invites through Messages), with no server of ours in between.

## Status

Milestone 1 (solo card) is in progress:

- [x] 4×4 card, goal editor, categories, statuses, notes
- [x] Progress log with photos (re-encoded on device, EXIF/GPS stripped)
- [x] Bingo / blackout detection with celebration and haptics
- [x] Built-in goal ideas, "fill my card"
- [x] Share-card image (9:16, for stories)
- [x] Archive and "start next year's card" (optionally carrying unfinished goals)
- [x] iCloud sync (private database) with an on-device fallback
- [x] Backup export/import and a one-time import from the web version's JSON export
- [ ] TestFlight build

Milestone 3 (started early): Home Screen widgets (small, medium, large) and Lock Screen
widgets (circular, rectangular, inline), fed by a small JSON snapshot in the App Group.

Milestone 2 (family), first pass:

- [x] Create a family and invite people with Apple's share sheet (CloudKit `CKShare`)
- [x] Each person adds their own card; others' cards are read-only
- [x] Emoji reactions and a recent-activity feed
- [ ] Notifications when someone finishes a goal (CloudKit subscriptions)

Next: notifications, M4 paywall and App Store release.

## Layout

```
Bingo/
  App/        entry point, tabs
  Model/      Core Data entities, model built in code (CloudKit-compatible)
  Logic/      pure, tested: BingoRules, Stats, YearRollover, GoalIdeas, BackupFile, LegacyImport
  Store/      Persistence (private + shared iCloud stores, local fallback), BoardStore (all writes),
              Identity (who "me" is), ImageTools, WidgetSync
  Views/      SwiftUI
BingoWidgets/ WidgetKit extension (reads the snapshot the app writes; shares Logic and a few views)
BingoTests/   XCTest, placeholder data only
Config/       Base.xcconfig (public placeholder bundle ID) + Local.xcconfig (gitignored)
scripts/      personal-data scan, hook installer, export options
```

## Build

There is no local Mac requirement: GitHub Actions is the compiler.

- `project.yml` is the source of truth ([XcodeGen](https://github.com/yonaskolb/XcodeGen)).
  The `.xcodeproj`, `Info.plist` and entitlements are generated and gitignored.
- CI (`.github/workflows/ci.yml`) runs the personal-data scan, then builds and tests on a
  simulator for every PR and push to `main`.
- On a Mac: `brew install xcodegen && xcodegen generate && open Bingo.xcodeproj`.

The public repo uses the placeholder bundle ID prefix `com.example`. Put your own in
`Config/Local.xcconfig` (see `Config/Local.xcconfig.example`) for device builds; the release
workflow writes it from the `BUNDLE_ID_PREFIX` repository variable.

## Privacy rules for this repo

This repo is meant to go public. **No personal data, ever**: no real names, emails, hostnames,
IP addresses, file paths from personal machines or servers, secrets, or real cards/exports.
Tests and samples use obviously fake placeholder data.

```bash
scripts/install-hooks.sh          # pre-push hook that runs the scan
scripts/scan-personal-data.sh     # run it by hand
```

List extra private words (names, domains, hostnames) in `.personal-terms`, one per line; the
file is gitignored. CI reads the same list from the `PERSONAL_TERMS` repository secret.

## Releasing

See [docs/RELEASING.md](docs/RELEASING.md).
