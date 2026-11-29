# Bucket List Bingo (iOS) — Project Guide for Claude

Native SwiftUI iPhone app: a yearly 4×4 bingo card of goals. Ported from a self-hosted web app,
but with **no server**: Core Data on device, mirrored to iCloud by `NSPersistentCloudKitContainer`
(private store for my data and families I own, shared store for families shared with me).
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

- **Models must stay CloudKit-compatible**: every attribute optional or defaulted, every
  relationship optional with an inverse, no unique constraints, no Deny delete rules.
  The model is built in code (`CoreDataModel.model`), one shared instance. Adding a
  model or property is fine; renaming or removing one breaks sync for existing users.
- All writes go through `BoardStore`. New objects must be assigned to the same store as the
  objects they relate to (`insert(_:near:)`); objects can't span the private and shared stores.
- Ownership is `Board.ownerID` (iCloud user record name, local stand-in until resolved). Only
  the owner edits a card; anyone in the family can add reactions. Export only exports my cards.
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

M1 solo card ✓ → M2 family sharing (done: CKShare families, reactions, feed; next: notifications)
→ M3 widgets ✓ → M4 paywall, store listing, ship before New Year.
