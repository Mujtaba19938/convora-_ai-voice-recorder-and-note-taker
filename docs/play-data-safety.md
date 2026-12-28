# Google Play Data safety form: Convora answers

These answers match the Privacy Policy (`legal/privacy.html`). Use them in
Play Console → App content → Data safety. If the app starts collecting
something new, change this file and the Privacy Policy first.

## Overview questions

| Question | Answer |
|---|---|
| Does your app collect or share any of the required user data types? | **Yes** |
| Is all of the user data collected by your app encrypted in transit? | **Yes** (HTTPS only) |
| Do you provide a way for users to request that their data is deleted? | **Yes**: in the app (Settings → Delete account), and at the delete-account web page |
| Account deletion URL | `https://<your GitHub Pages site>/delete-account.html` |
| Privacy policy URL | `https://<your GitHub Pages site>/privacy.html` |

"Shared" means sent to a third party for its own use. Service providers
that process data for Convora (Groq, Anthropic, Firebase, Supabase,
RevenueCat, Google Play) count as **collected, not shared**, under Google's
definition.

## Data types

For every type below:
- **Collected**: yes.
- **Shared**: no.
- **Processed ephemerally**: no, unless it says "Yes".
- **Required or optional**: as listed.

| Category → type | Ephemeral? | Required? | Purposes |
|---|---|---|---|
| Personal info → **Name** | No | Optional (Google sign-in only) | App functionality, Account management |
| Personal info → **Email address** | No | Required | App functionality, Account management |
| Personal info → **User IDs** | No | Required | App functionality, Account management, Fraud prevention/security |
| Financial info → **Purchase history** | No | Optional (paid plans only) | App functionality, Account management |
| Audio → **Voice or sound recordings** | No (kept in backup on Ultra) | Optional | App functionality |
| Photos and videos → **Photos** | Yes (sent to AI only, kept on the phone) | Optional | App functionality |
| Files and docs → **Files and docs** | Yes (sent to AI only, kept on the phone) | Optional | App functionality |
| Messages → **Other in-app messages** (AI chat questions) | Yes | Optional | App functionality |
| App activity → **Other user-generated content** (transcripts, summaries, notes, to-dos, AI reports) | No | Optional | App functionality |
| App activity → **App interactions** (monthly usage counts; with a yes, which features are used, through PostHog) | No | Required | App functionality, Fraud prevention/security, Analytics |
| Device or other IDs → **Device or other IDs** (RevenueCat's purchase identifiers; Crashlytics' random installation ID; PostHog's random ID) | No | Optional (paid plans; crash reports can be turned off; usage data only with a yes) | App functionality, Analytics |
| App info and performance → **Crash logs** (Firebase Crashlytics) | No | Optional (can be turned off in Settings) | Analytics |
| App info and performance → **Diagnostics** (phone model, Android version, free memory and storage, sent with a crash; phone model, Android version and network type, sent with usage data) | No | Optional (crash reports can be turned off; usage data only with a yes) | Analytics |

## Not collected

- Location
- Contacts
- Calendar
- SMS or call logs
- Health
- Web browsing
- Installed apps
- Advertising ID

The app has no ads. It counts which features are used only after the person
said yes. Google's form puts that, and finding and fixing crashes, under the
purpose "Analytics".

## Other Play Console declarations

- **Ads**: the app contains no ads.
- **Target audience**: 13+, not designed for children.
- **AI-generated content**: the app makes text with generative AI. Users can report AI content in the app (the flag button under chat answers, summaries and notes); reports are stored in the `ai_reports` table.
- **Foreground service (microphone)**: used to keep recording while the phone is locked or the app is in the background, with a visible notification.
- **Financial features**: none. Subscriptions are sold through Google Play Billing.
