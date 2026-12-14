# Convora for iPhone (native SwiftUI)

The native iPhone app, next to the Flutter app that ships on Android. It
talks to the same `convora-ai` server and stores recordings in the same JSON
as the Android app, so cloud backups move between the two.

## Build and run

Open `Convora.xcodeproj` in Xcode 26 or later, pick an iPhone simulator, and
press Run. No package installs: the project uses only Apple's frameworks.

From Terminal:

```sh
xcodebuild -project Convora.xcodeproj -scheme Convora \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test
```

Launch with the `-demo` argument for sample recordings, no account, and
made-up AI answers (for screenshots).

## Layout

- `Convora/App`: the app, root view and demo data.
- `Convora/Design`: Convora's colours and fonts (`Theme.swift`) and texts
  (`Localizer.swift`).
- `Convora/Models`: `Recording` and the AI summary, matching
  `lib/features/library/recordings_repository.dart`.
- `Convora/Services`: the server (`ConvoraAPI`), sign-in (`AuthService`,
  Firebase email accounts through its REST API), the library
  (`RecordingStore`), and the recorder and player.
- `Convora/Features`: the screens.
- `Convora/Resources/Strings`: copies of `lib/l10n/app_*.arb`. After changing
  the app's texts, copy them again:
  `for l in en ur ar; do cp lib/l10n/app_$l.arb ios-native/Convora/Resources/Strings/strings_$l.json; done`

## Stages

1. Sign-in, recorder, transcripts and summaries, History, details, Settings
   (this stage).
2. AI chat and note styles.
3. To-dos, reminders and the calendar.
4. Widget, sharing audio in, export, Face ID lock, backup.
5. App Store (needs an Apple Developer account).
