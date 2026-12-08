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

**AI and audio are mocked.** The mic levels come from `FakeAudioLevelSource`
and transcripts/summaries are placeholders. Swap in real implementations
behind `AudioLevelSource` (`lib/features/recording/audio_level_source.dart`)
and `RecordingsRepository` (`lib/features/library/recordings_repository.dart`)
without touching the screens.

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
