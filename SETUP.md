# Getting Hablo onto the phone

The app compiles in GitHub Actions without any secrets. TestFlight upload does not run until the signing secrets exist. The phone can use Hablo with no worker and no model key. Live stories and the ElevenLabs voice come later.

Bundle id: `com.zenithworkspaces.hablo`
On-device name: Hablo
App Store record: **Hablo de Alex**, Apple ID `6842952348`. The name Hablo was already taken on the store. The workflow uses this existing record and does not create another one.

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

Do **not** copy `IOS_APPSTORE_PROFILE_BASE64`. That profile is pinned to the TV remote bundle id. Hablo's TestFlight workflow creates its own App Store profile through the API, then signs with the shared certificate. The bundle id and the app record already exist.

The API key has to be allowed to manage profiles. The key that uploads tv-remote can upload Hablo, and it can read apps, but it cannot create a new app record. That is already done. If the workflow log shows `403` from `scripts/prepare_asc.py` while creating the profile, the key cannot manage profiles. Make an Admin key in App Store Connect → Users and Access → Integrations, replace `ASC_KEY_ID`, `ASC_ISSUER_ID`, and `ASC_KEY_P8`, and re-run.

## 2. Let main upload

Merge this branch to `main`, or run the **TestFlight** workflow by hand after the secrets exist. The workflow runs on every push to `main`.

What it does:

1. If a required secret is missing, it prints the list and stops successfully. Nothing is uploaded.
2. It selects Xcode 26 or newer. App Store Connect rejects builds made with the iOS 18 SDK.
3. It installs the distribution certificate into a temporary keychain.
4. It calls `scripts/prepare_asc.py`, which finds the existing app **Hablo de Alex** and creates a profile named `Hablo App Store CI` if it is not there yet.
5. It archives and uploads. The build number is the GitHub Actions run number.

`ITSAppUsesNonExemptEncryption` is false, so the export-compliance question should not block the build. Hablo only uses ordinary HTTPS.

## 3. Install from TestFlight

1. Open [App Store Connect](https://appstoreconnect.apple.com) and select **Hablo de Alex**.
2. If Apple asks for age rating, export compliance, or a contact, answer them. The app is for one adult. It does not use encryption beyond HTTPS.
3. Under Users and Access, make sure the Apple ID that should receive the build is on the Zenith Workspaces team.
4. Open TestFlight → Internal Testing, and add that Apple ID to the internal group.
5. On the iPhone, install Apple's TestFlight app and accept the invite.

The first build can take a while to finish processing. Internal testers do not need a Beta App Review.

## 4. Optional: live tutor and ElevenLabs

Until this is done, the app is fully usable. Cards, four bundled stories, the iPhone's Spanish voice, on-device speech recognition, and a scripted tutor all work with no account.

When you want the model and an ElevenLabs voice, deploy `worker/` and follow [worker/README.md](worker/README.md). TestFlight builds read `HABLO_WORKER_URL` and `HABLO_ACCESS_TOKEN` from GitHub Actions secrets and bake them in at archive time. They are not stored in git. Settings can still replace them. The health check sends the token.

Secrets that belong only on Cloudflare, never in the app and never in git:

| Secret | Purpose |
| --- | --- |
| `LLM_API_KEY` | OpenAI-compatible chat key. |
| `ELEVENLABS_API_KEY` | ElevenLabs speech. |
| `ELEVENLABS_VOICE_ID` | A Spanish-capable ElevenLabs voice id. |
| `HABLO_ACCESS_TOKEN` | Shared password between the phone and the worker. |

GitHub Actions can deploy the worker when `CLOUDFLARE_API_TOKEN` and `CLOUDFLARE_ACCOUNT_ID` are set. If they are missing, that workflow skips. The four secrets above can live as Wrangler secrets or as GitHub Actions secrets of the same name. If speech is not configured, the app keeps using the Spanish voice on the phone.

Drive mode listens with on-device recognition, asks the worker for a reply, and speaks it. That loop is what plays over car Bluetooth. It is turn by turn, not an open ElevenLabs agent socket.
