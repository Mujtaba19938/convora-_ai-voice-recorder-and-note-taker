# Convora

An AI-powered recording and note-taking app, built in Flutter from the Convora
design concept (Home, Live Recording, Name This Recording).

![Convora screens](docs/screenshots.png)

## Download the APK

**[Download convora.apk](https://github.com/Mujtaba19938/convora-_ai-voice-recorder-and-note-taker/releases/latest/download/convora.apk)**
(latest build · [all releases](https://github.com/Mujtaba19938/convora-_ai-voice-recorder-and-note-taker/releases))

Every push to `main` is built by GitHub Actions (`.github/workflows/build-apk.yml`)
and published as a release. The APK is signed with the default debug key, so on
Android allow "Install unknown apps" for your browser or file manager to install it.

## What works

- **Real recording.** The first tap on the mic asks for microphone permission.
  If you deny it, the app explains why it's needed and asks again; if it is
  blocked, it links to system Settings and starts recording when you return.
- The waveform follows the live mic level; pause, resume and stop work.
- Audio is saved as AAC (`.m4a`) in the app's documents folder and listed in
  History, where you can play it back or swipe to delete. The list survives
  restarts (`recordings.json`).
- The save sheet plays the take back before you name it. Cancel deletes it;
  closing the sheet keeps it under a default name.
- Pick an input device from the mic chip when more than one is available.
- **AI transcripts and summaries.** After you save a recording, Convora
  uploads it to its backend, which transcribes it with Whisper (on Groq) and
  has Claude write a title, overview, key points and action items. Tap a
  recording in History or the AI tab to read the summary and transcript, copy
  either, or retry if a step failed. Progress is shown on each recording.
- **Settings.** Your name (shown on the Record tab), automatic AI on or off,
  audio quality (Standard or High), microphone access with a shortcut to
  system settings, storage used, Delete all recordings, and the app version.
  Settings are saved on the device (`shared_preferences`).

## Accounts (Firebase)

On first launch you see a welcome screen and three setup steps: what you
record most, how summaries should read, and microphone access. After that you
sign up or log in with email and password through Firebase Authentication
(project `convora-1f685`). Settings shows the account and has Sign out and
Delete account.

The Firebase config is in `lib/firebase_options.dart`. These values identify
the project; they are not secrets. To fill it in, run this in the repo:

```sh
dart pub global activate flutterfire_cli
flutterfire configure --project=convora-1f685 --platforms=android \
  --android-package-name=com.convora.convora --out=lib/firebase_options.dart
```

Until `apiKey` is set, the app runs without sign-in. Enable
**Authentication → Sign-in method → Email/Password** in the Firebase console.

When the `FIREBASE_PROJECT_ID` secret is set on the Supabase function, the AI
backend accepts only requests from signed-in users (sent as `X-User-Token`).

## AI backend

The app never holds an AI API key. It calls one Supabase Edge Function,
`supabase/functions/convora-ai`, which keeps the keys as server secrets:

| Route | Does |
|---|---|
| `POST /functions/v1/convora-ai/transcribe` | multipart `audio` → Groq `whisper-large-v3-turbo` → `{ text }` (25 MB max, about 50 min) |
| `POST /functions/v1/convora-ai/summarize` | `{ transcript, name }` → Claude → `{ title, overview, keyPoints, actionItems }` |

Setup:

1. The function is deployed to the Convora Supabase project, whose URL and
   publishable key are the defaults in `lib/core/config.dart`. To redeploy:
   `supabase functions deploy convora-ai --no-verify-jwt` (the function checks
   the publishable key itself).
2. In the Supabase dashboard, open **Edge Functions → Secrets** and add
   `GROQ_API_KEY` (free tier at console.groq.com) and `ANTHROPIC_API_KEY`
   (console.anthropic.com).
3. To use a different backend, build with
   `--dart-define=SUPABASE_URL=... --dart-define=SUPABASE_KEY=...`.

Until the secrets are set, the app still records; the AI step says it isn't
set up.

The publishable key ships inside the app, so anyone who extracts it can call
the function. The 25 MB cap limits the damage. Per-user limits would need
sign-in.

Recording goes through `RecorderService`
(`lib/features/recording/recorder_service.dart`, using the `record` and
`permission_handler` packages); playback through `PlaybackService`
(`lib/core/audio/playback_service.dart`, `audioplayers`).

### Platform setup

- **Android:** CI adds `android.permission.RECORD_AUDIO` and
  `android.permission.INTERNET` to the generated manifest. If you generate
  `android/` yourself, add both `<uses-permission>` lines to
  `android/app/src/main/AndroidManifest.xml`.
- **iOS:** after `flutter create` and `flutter build ios --config-only`, run
  `python3 tool/ios_setup.py ios`. It adds the permission texts to
  `Info.plist`, sets iOS 16 as the minimum, turns on `permission_handler`'s
  microphone, notification, camera and photo switches in the Podfile, and
  installs the app icon.
- **iPhone preview:** `.github/workflows/ios-preview.yml` builds the app for
  the iPhone simulator on a GitHub Mac runner. It walks through the screens
  (`integration_test/ios_tour_test.dart`) and saves the screenshots and a
  screen recording as the `iphone-preview` artifact. No Apple account is
  needed.

## Getting started

The native platform folders (`android/`, `ios/`) are not committed; CI
generates them on each build. To run locally, from the project root:

```sh
flutter create . --org com.convora --platforms android,ios
flutter pub get
flutter test
flutter run
```

`flutter create .` only adds the missing platform folders. It does not touch
`lib/`, `test/` or `pubspec.yaml`, though it may rewrite `README.md` or
`analysis_options.yaml` if they differ from its templates. Keep the versions
in this repo if it does.

Requires Flutter 3.50+ (Material comes from the `material_ui` package).

## Structure

```
lib/
  main.dart, app.dart          ProviderScope, router (/, /record, /recording/:id)
  theme/                       tokens (palette, spacing, radii) + ThemeData
  core/widgets/                glass surfaces, gradient, waveforms, logo
  features/
    home/                      Record tab + app shell with floating nav pill
    recording/                 recording screen, controller, save sheet, audio source
    library/                   recordings repository, History tab, detail screen
    ai/                        AI service, processor, AI tab
    settings/                  settings model + store, Settings tab
supabase/functions/convora-ai  Edge Function: transcription + summaries
test/                          unit tests + end-to-end widget flow
```

Font: Outfit (SIL Open Font License, `assets/fonts/OFL.txt`).
