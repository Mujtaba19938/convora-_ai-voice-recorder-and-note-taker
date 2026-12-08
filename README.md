# Convora

UI prototype for an AI-powered recording and note-taking app, built in Flutter
from the Convora design concept (Home, Live Recording, Name This Recording).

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

**Not built yet:** AI transcripts and summaries (the AI tab is a placeholder).

Recording goes through `RecorderService`
(`lib/features/recording/recorder_service.dart`, using the `record` and
`permission_handler` packages); playback through `PlaybackService`
(`lib/core/audio/playback_service.dart`, `audioplayers`).

### Platform setup

- **Android:** CI adds `android.permission.RECORD_AUDIO` to the generated
  manifest. If you generate `android/` yourself, add
  `<uses-permission android:name="android.permission.RECORD_AUDIO"/>` to
  `android/app/src/main/AndroidManifest.xml`.
- **iOS:** add `NSMicrophoneUsageDescription` to `ios/Runner/Info.plist`, and
  enable `PERMISSION_MICROPHONE=1` for `permission_handler` in the Podfile.

## Getting started

The native platform folders (`android/`, `ios/`) are not committed; CI
generates `android/` on each build. To run locally, from the project root:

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
  main.dart, app.dart          ProviderScope, router (/ and /record)
  theme/                       tokens (palette, spacing, radii) + ThemeData
  core/widgets/                glass surfaces, gradient, waveforms, logo
  features/
    home/                      Record tab + app shell with floating nav pill
    recording/                 recording screen, controller, save sheet, audio source
    library/                   in-memory recordings repository + History tab
    ai/, settings/             placeholder tabs
test/                          controller unit tests + end-to-end widget flow
```

Font: Outfit (SIL Open Font License, `assets/fonts/OFL.txt`).
