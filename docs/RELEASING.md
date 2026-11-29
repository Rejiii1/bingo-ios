# Releasing to TestFlight

Everything that builds and signs runs on GitHub's macOS runners, so no Mac is required.

## One-time setup

1. **Bundle ID.** Pick a reverse-DNS prefix you own (for example `com.yourname`). Register the
   explicit App ID `<prefix>.goalbingo` at developer.apple.com → Identifiers, with the
   **iCloud** capability (CloudKit) and **Push Notifications** enabled.
2. **iCloud container.** Identifiers → iCloud Containers → **+** → `iCloud.<prefix>.bucketlistbingo`,
   then assign it to the App ID's iCloud capability.
   Also register the App Group `group.<prefix>.goalbingo`, enable **App Groups** on the App ID and
   on a second explicit App ID `<prefix>.goalbingo.widgets` (the widget extension), and assign the
   group to both. (Automatic signing in the release workflow may create these itself.)
3. **App Store Connect app.** New App → iOS → name "Bucket List Bingo",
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
6. **CloudKit schema (once, and after any model change).** TestFlight and App Store builds use
   CloudKit's Production environment, which needs a schema deployed from Development:
   1. Actions → **TestFlight** → Run workflow with **cloudkit_env = Development**.
   2. Install that build from TestFlight on an iPhone signed in to iCloud and open the app once
      (it uploads the schema in the background; give it a minute on Wi-Fi).
   3. [CloudKit Console](https://icloud.developer.apple.com) → your container → **Deploy Schema
      Changes** → Deploy.
   4. Run the workflow again with **Production** and use that build from then on. Data made in the
      Development build stays in Development and won't appear in Production builds.

## Every release

Actions → **TestFlight** → Run workflow (enter a version like `0.2.0`, or leave blank) → approve
the `release` environment. The build number is the workflow run number.
