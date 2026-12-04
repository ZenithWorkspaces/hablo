# Getting Hablo onto the phone

The app compiles in GitHub Actions without any secrets. TestFlight upload does not run until the signing secrets exist. The phone can use Hablo with no worker and no model key. Live stories and the ElevenLabs voice come later.

Bundle id: `com.zenithworkspaces.hablo`
On-device name: Hablo
App Store record name: Hablo Zenith, so it does not collide with another app named Hablo. Override it with the Actions variable `ASC_APP_NAME` if that name is taken.

## 1. Copy the signing secrets

In GitHub, open **ZenithWorkspaces/hablo → Settings → Secrets and variables → Actions**.

Copy these secrets from the private `ZenithWorkspaces/tv-remote` repository. They are the shared team credentials. They are not set on hablo yet.

| Secret | Used for |
| --- | --- |
| `APPLE_TEAM_ID` | Must be `938ZF88Q6G` (Zenith Workspaces LLC). |
| `ASC_ISSUER_ID` | App Store Connect API issuer. |
| `ASC_KEY_ID` | App Store Connect API key id. |
| `ASC_KEY_P8` | The `.p8` key, raw PEM or base64. |
| `IOS_DIST_CERT_P12_BASE64` | The Apple Distribution certificate, base64. |
| `IOS_DIST_CERT_PASSWORD` | Password for that p12. |

Do **not** copy `IOS_APPSTORE_PROFILE_BASE64`. That profile is pinned to the TV remote bundle id. Hablo's TestFlight workflow creates its own bundle id, app record, and App Store profile through the API, then signs with the shared certificate.

The API key has to be allowed to manage identifiers, profiles, and apps, not only to upload a build. The key that already uploads tv-remote can upload Hablo. If the workflow log shows `403` from `scripts/prepare_asc.py`, that key cannot create records. Make an Admin key in App Store Connect → Users and Access → Integrations, replace `ASC_KEY_ID`, `ASC_ISSUER_ID`, and `ASC_KEY_P8`, and re-run.

## 2. Let main upload

Merge this branch to `main`, or run the **TestFlight** workflow by hand after the secrets exist. The workflow runs on every push to `main`.

What it does:

1. If a required secret is missing, it prints the list and stops successfully. Nothing is uploaded.
2. It selects Xcode 26 or newer. App Store Connect rejects builds made with the iOS 18 SDK.
3. It installs the distribution certificate into a temporary keychain.
4. It calls `scripts/prepare_asc.py`, which creates `com.zenithworkspaces.hablo`, the app record, and a profile named `Hablo App Store CI` if they are not there yet.
5. It archives and uploads. The build number is the GitHub Actions run number.

`ITSAppUsesNonExemptEncryption` is false, so the export-compliance question should not block the build. Hablo only uses ordinary HTTPS.

## 3. Install from TestFlight

1. Open [App Store Connect](https://appstoreconnect.apple.com) and select **Hablo Zenith**.
2. If Apple asks for age rating, export compliance, or a contact, answer them. The app is for one adult. It does not use encryption beyond HTTPS.
3. Under Users and Access, make sure the Apple ID that should receive the build is on the Zenith Workspaces team.
4. Open TestFlight → Internal Testing, and add that Apple ID to the internal group.
5. On the iPhone, install Apple's TestFlight app and accept the invite.

The first build can take a while to finish processing. Internal testers do not need a Beta App Review.

## 4. Optional: live tutor and ElevenLabs

Until this is done, the app is fully usable. Cards, four bundled stories, the iPhone's Spanish voice, on-device speech recognition, and a scripted tutor all work with no account.

When you want the model and an ElevenLabs voice, deploy `worker/` and follow [worker/README.md](worker/README.md). Then in the app open Settings, paste the worker URL and the access token, and tap Save and check.

Secrets that belong only on Cloudflare, never in the app and never in git:

| Secret | Purpose |
| --- | --- |
| `LLM_API_KEY` | OpenAI-compatible chat key. |
| `ELEVENLABS_API_KEY` | ElevenLabs speech. |
| `HABLO_ACCESS_TOKEN` | Shared password between the phone and the worker. |

Also set `ELEVENLABS_VOICE_ID` in `worker/wrangler.jsonc` to a voice that sounds right in Spanish, then deploy again. If speech is not configured, the app keeps using the Spanish voice on the phone.

Drive mode listens with on-device recognition, asks the worker for a reply, and speaks it. That loop is what plays over car Bluetooth. It is turn by turn, not an open ElevenLabs agent socket.
