# Hablo

A personal Spanish app for Alex. It lives in TestFlight only.

Hablo is a calm place to practice. There are no streaks, points, badges, or reminders. Four modes share one progress record on the phone:

- **Cards** practice a pattern, then a new word. About 5–10 minutes.
- **Listen** plays a short story and pauses for tap-to-answer questions in Spanish.
- **Drive** is a large-button voice loop for the car, including a story and a conversation about it.
- **Chat** is typed Spanish with quiet corrections.

The curriculum is in the app: cognate rules, regular endings, *ir a* + infinitive, the imperfect, the preterite, the -g- group, and stem changes. Rote lists (animals, food, house, repairs) stay off until they are turned on. Spanish in the app is neutral Latin American, with ustedes and without regional slang.

Progress is stored with SwiftData. Cards are what mark a pattern solid or shaky. The other modes follow that list.

## Run it

There is no checked-in Xcode project. [XcodeGen](https://github.com/yonaskolb/XcodeGen) builds it from `project.yml`:

```bash
brew install xcodegen
xcodegen generate
open Hablo.xcodeproj
```

The app runs with nothing configured. Stories, speech, and the tutor on the phone are the offline path. Settings can point at the Cloudflare worker in `worker/` when live stories, the model, and an ElevenLabs voice are wanted. API keys stay on the worker.

## CI

`CI` builds and tests on every pull request and on `main`. `TestFlight` archives on `main` and uploads to App Store Connect when the signing secrets are present. Until those secrets are copied, that workflow skips the upload instead of failing.

See [SETUP.md](SETUP.md) for the steps that still need a person.
