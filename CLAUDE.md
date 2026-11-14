# Goal Bingo (iOS) — Project Guide for Claude

Native SwiftUI iPhone app: a yearly 4×4 bingo card of goals. Ported from a self-hosted web app,
but with **no server**: SwiftData on device, synced through the user's private iCloud database.
Read README.md first.

## Hard rule: no personal data in this repo

The repo will be public. Never commit real names, emails, hostnames, IPs, paths from personal
machines/servers, secrets, real cards, exports or databases, or git history from other repos.
Use placeholder data (`Sample goal`, `Sample Person A`, `com.example`). Run
`scripts/scan-personal-data.sh` before every push (the pre-push hook does it; CI does it too).
Commit with a GitHub noreply email.

## Build

- No local Swift toolchain on the dev machine: **CI is the compiler.** Push and check
  `gh run list -w CI` / `gh run view <id> --log-failed`. Keep changes compiling.
- `project.yml` is the source of truth (XcodeGen). `Bingo.xcodeproj`, `Bingo/Info.plist` and
  `Bingo/Bingo.entitlements` are generated and gitignored. Info.plist keys and entitlements go in
  `project.yml`.
- Bundle ID is `$(BUNDLE_ID_PREFIX).goalbingo`; the prefix comes from `Config/Base.xcconfig`
  (placeholder) overridden by gitignored `Config/Local.xcconfig`.
- Swift 5 language mode, minimal concurrency checking. iOS 17+.

## Invariants

- **Models must stay CloudKit-compatible**: every stored property has a default or is
  optional, relationships are optional, no `@Attribute(.unique)`, no required ordering. Adding a
  model or property is fine; renaming or removing one breaks sync for existing users.
- All writes go through `BoardStore`. Pure rules live in `Logic/` and get tests.
- Bingo lines are rows, columns and both diagonals of a 4×4 card; empty squares never count.
- Everything from a file goes through `BackupFile.sanitized()` / `LegacyImport` and photos
  through `ImageTools.encode` (re-encode, strip metadata, cap size). New fields need the same.
- Widgets never touch SwiftData. The app writes `WidgetSnapshot` to the App Group from
  `CardTab`; the extension compiles only `Logic/Enums`, `BingoRules`, `Stats`, `WidgetSnapshot` and
  `Views/Theme`, `SquareView`, `MiniGrid`. Keep those files free of SwiftData and app-only code.
- Bump `BackupFile.currentVersion` for incompatible backup format changes.
- No third-party dependencies, no network calls besides CloudKit, no analytics. If that changes,
  update `PrivacyInfo.xcprivacy` and the App Privacy answers.

## Roadmap

M1 solo card (this) → M2 family sharing over CloudKit shared zones (`CKSyncEngine`; SwiftData's
built-in sync can't do shared zones), reactions, CloudKit-subscription notifications → M3
archive polish + widgets → M4 paywall, store listing, ship before New Year.
