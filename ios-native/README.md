# Convora for iPhone (native SwiftUI)

The native iPhone app, next to the Flutter app that ships on Android. It
talks to the same `convora-ai` server and stores recordings in the same JSON
as the Android app, so cloud backups move between the two.

## Build and run

Open `Convora.xcodeproj` in Xcode 26 or later, pick an iPhone simulator, and
press Run. The first time, Xcode downloads the two packages the app uses.

VoiceGlowKit is from https://github.com/Jakubantalik/Libraries.dev (MIT): the
green glow in the AI chat during a voice message. It's pinned to a commit we've read; read the changes
before moving it.

PostHog is from https://github.com/PostHog/posthog-ios (MIT), for usage data.
It's pinned to 4.8.0. Before moving it, check that everything it can collect
by itself is still off in `PostHogSender.config()`, and update
`Resources/posthog_license.txt`.

From Terminal:

```sh
xcodebuild -project Convora.xcodeproj -scheme Convora \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= test
```

The signing settings sign the simulator build ad hoc, so the App Group the
widget reads from works without a developer account. On a real iPhone,
Xcode signs with your team instead (stage 5).

Launch with the `-demo` argument for sample recordings, no account, and
made-up AI answers (for screenshots). Add `-askUsage YES` for the usage data
question.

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
- `ConvoraWidget`: the home-screen, Lock Screen and Control Center widgets.
- `Shared`: code in both the app and the widget: the widget's data, which
  the app writes into the `group.com.convora.convora` App Group, and the
  "start recording" intent.
- `Support`: the Info.plist additions (the `convora://` links, opening audio
  files from other apps) and the App Group entitlements.
- `Convora/Resources/Strings`: copies of `lib/l10n/app_*.arb`. After changing
  the app's texts, copy them again:
  `for l in en ur ar; do cp lib/l10n/app_$l.arb ios-native/Convora/Resources/Strings/strings_$l.json; done`

## Usage data

The rules in `AGENTS.md` hold here too. The question (`UsageQuestionView`)
comes after "Get started" or "Log in", or at the next launch for people
already signed in. Everything is counted through `UsageData.count`, whose
events have no room for text a person wrote or said. After a no, PostHog is
shut down with `close()`, not `reset()`, which asks its server for feature
flags. Closing sends what was counted before the no, then nothing more.

## Stages

1. Sign-in, recorder, transcripts and summaries, History, details, Settings.
2. AI chat and note styles.
3. To-dos, reminders and the calendar.
4. Widget, sharing audio in, export, Face ID lock, backup (done).
5. App Store (needs an Apple Developer account). Publish the privacy policy
   that covers iPhone first, and declare usage data in the App Store's privacy
   answers: Product Interaction and Other Usage Data, for analytics, not linked
   to the person, no tracking.
