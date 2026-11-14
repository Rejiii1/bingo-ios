# Releasing to TestFlight

Everything that builds and signs runs on GitHub's macOS runners, so no Mac is required.

## One-time setup

1. **Bundle ID.** Pick a reverse-DNS prefix you own (for example `com.yourname`). Register the
   explicit App ID `<prefix>.goalbingo` at developer.apple.com → Identifiers, with the
   **iCloud** capability (CloudKit) and **Push Notifications** enabled.
2. **iCloud container.** Identifiers → iCloud Containers → **+** → `iCloud.<prefix>.goalbingo`,
   then assign it to the App ID's iCloud capability.
   Also register the App Group `group.<prefix>.goalbingo`, enable **App Groups** on the App ID and
   on a second explicit App ID `<prefix>.goalbingo.widgets` (the widget extension), and assign the
   group to both. (Automatic signing in the release workflow may create these itself.)
3. **App Store Connect app.** New App → iOS → name "Goal Bingo" (or the store name you choose),
   bundle ID from step 1.
4. **API key.** App Store Connect → Users and Access → Integrations → Team Keys → **+**, access
   Admin. Download the `.p8` once and note the Key ID and Issuer ID.
5. **GitHub settings** (Settings → Secrets and variables → Actions):

   | Kind | Name | Value |
   |---|---|---|
   | Variable | `BUNDLE_ID_PREFIX` | your prefix from step 1 |
   | Secret | `APPLE_TEAM_ID` | Team ID (Membership page) |
   | Secret | `ASC_KEY_ID` | Key ID |
   | Secret | `ASC_ISSUER_ID` | Issuer ID |
   | Secret | `ASC_KEY_P8_BASE64` | the `.p8`, base64-encoded |
   | Secret | `PERSONAL_TERMS` | private words for the CI privacy scan, comma separated |

   Then Settings → Environments → `release` → add yourself as a required reviewer.
6. **CloudKit schema (open item).** TestFlight and App Store builds use CloudKit's Production
   environment, which only gets a schema after one is created in Development and deployed from
   the CloudKit Console (Schema → Deploy Schema Changes). Creating it needs a development-signed
   build run once on a device signed in to iCloud. Until then, TestFlight builds
   save on device but won't sync. A follow-up will add a development-signed CI build for this.

## Every release

Actions → **TestFlight** → Run workflow (enter a version like `0.2.0`, or leave blank) → approve
the `release` environment. The build number is the workflow run number.
