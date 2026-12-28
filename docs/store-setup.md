# Selling Convora's plans: Google Play Console and RevenueCat

Follow these in order. The names in `code style` must be typed exactly: the
app and the server look for them.

| What | Value |
|---|---|
| App (package) id | `com.convora.convora` |
| Subscriptions | `pro`, `ultra` |
| Base plans (each subscription) | `monthly`, `yearly` |
| Free trial | 7 days, on `pro` → `yearly` |
| RevenueCat entitlements | `pro`, `ultra` |
| Webhook URL | `https://nrbuizsbenxauyujacmb.supabase.co/functions/v1/convora-ai/billing-webhook` |
| Privacy policy | `https://mujtaba19938.github.io/convora-_ai-voice-recorder-and-note-taker/privacy.html` |
| Account deletion | `https://mujtaba19938.github.io/convora-_ai-voice-recorder-and-note-taker/delete-account.html` |

The two web pages only work once GitHub Pages is on: repository Settings →
Pages → deploy from the branch that holds `legal/`. Open both links in a
browser to check before you give them to Google.

---

## A. Google Play Console (organization account)

### 1. Sign up (about 1–3 days)
1. Go to **play.google.com/console** and sign in with the Google account
   that should own Convora. A separate account just for the app is best.
2. Choose **Organization** and enter the company exactly as registered:
   `FORGE SYSTEMS (SMC-PRIVATE) LIMITED`. Google needs the company's **D-U-N-S number**, which
   is free from Dun & Bradstreet and must show the same name and address.
   Ask for it first; it can take a while.
3. Pay the one-time **$25** fee.
4. Verify the company, your identity (CNIC or passport) and your phone
   number. Google
   checks the documents; it can take a few days.

### 2. Payments profile (needed to sell subscriptions)
1. Settings → **Payments profile** → create an **organization** profile with
   the company's registered name and address. Google shows your address on the store page for apps that
   charge money.
2. Add the bank account payouts go to.
3. If Google says it can't take payments in your country, stop here and
   tell me: subscriptions can't be sold from this account until that is
   solved.

### 3. Create the app
**Create app** → name `Convora`, default language English, **App**, **Free**
(the plans are sold inside the app), tick the declarations.

### 4. App content (left menu → Policy → App content)
- **Privacy policy:** the link above.
- **Ads:** No ads.
- **App access:** "All or some functionality is restricted": give Google a
  test email and password so its reviewers can sign in.
- **Content rating:** fill in the questionnaire (no violence, no gambling;
  users can't talk to each other).
- **Target audience:** 18 and over (or 13+).
- **Data safety:** copy the answers from `docs/play-data-safety.md`.
- **Data deletion:** the account-deletion link above.
- **Foreground service:** Microphone. Say it keeps recording when the screen
  is locked, and add a short screen recording of that. Also tick **Media
  projection**: the "Phone audio" switch on the recorder records what the
  phone plays, after the user taps Android's "Start now". Show that in the
  video too.
- **AI-generated content:** yes. Users can report AI content with the
  Report button under each answer, summary and note.

### 5. First upload (Internal testing)
1. Tell me "build". The build now makes **convora.aab** as well as the APK;
   it's on the GitHub Release.
2. Testing → **Internal testing** → Create release → accept **Play App
   Signing** → upload `convora.aab` → save and roll out to yourself.
3. Setup → **App signing** → copy the **App signing key certificate SHA-1**
   (and SHA-256).
4. Firebase console → project **convora-1f685** → Project settings → the
   Android app → **Add fingerprint** → paste them. Keep the existing one
   (`AC:BE:1B:…:F4`). Without this, Google sign-in fails for anyone who
   installs from Play.

### 6. Subscriptions (Monetize → Products → Subscriptions)
Make two subscriptions, `pro` and `ultra`. In each, add two **auto-renewing**
base plans, `monthly` (1 month) and `yearly` (1 year). Then on `pro` →
`yearly`, add an **offer**: free trial, 7 days, for new customers.

Prices: type the US-dollar price, let Google fill the other countries in,
then change Pakistan by hand:

| | Pro monthly | Pro yearly | Ultra monthly | Ultra yearly |
|---|---|---|---|---|
| US dollars | $4.99 | $39.99 | $12.99 | $99.99 |
| Pakistan (set by hand) | Rs 999 | Rs 7,999 | Rs 2,499 | Rs 19,999 |
| UAE and Saudi Arabia | Google's conversion | | | |

Activate all four base plans and the offer.

Keep an eye on costs: a very heavy Ultra user can use more AI than Rs 2,499
pays for. In the first month, look at the `usage` table in Supabase before
lowering prices further.

### 7. Testers and going public
- Settings → **License testing**: add your own email and your testers'.
  Their purchases are free test purchases.
- Testing → **Closed testing**: add a few testers (Google accounts) and
  share the opt-in link. Google's rule of 12 testers for 14 days in a row is
  for new **personal** accounts, so a company account shouldn't need it.

---

## B. RevenueCat

### 1. Account and app
1. Sign up at **app.revenuecat.com** (free until $2,500 a month in sales).
2. Create a project `Convora` → **Add app** → **Google Play** → package
   `com.convora.convora`.

### 2. Let RevenueCat see your Play sales
Follow RevenueCat's guide "Creating Play Service Credentials" (linked from
the app's setup page):
1. In Google Cloud console, create a **service account** and download a
   **JSON key**. Upload the JSON to RevenueCat.
2. Play Console → **Users and permissions** → invite the service account's
   email with **View financial data** and **Manage orders and
   subscriptions**.
3. In RevenueCat, turn on **Google real-time developer notifications** and
   paste the topic it shows into Play Console → Monetization setup.

New credentials can take up to 36 hours before RevenueCat accepts them.

### 3. Products, entitlements, offering
1. **Products** → Import → pick the four Play products
   (`pro:monthly`, `pro:yearly`, `ultra:monthly`, `ultra:yearly`).
2. **Entitlements** → create `pro` (attach the two `pro` products) and
   `ultra` (attach the two `ultra` products).
3. **Offerings** → the `default` offering, marked **current**, with four
   packages: Pro **Monthly**, Pro **Annual**, Ultra **Monthly**, Ultra
   **Annual** (custom ids `pro_monthly`, `pro_annual`, `ultra_monthly`,
   `ultra_annual`), each holding its product.

### 4. Webhook (keeps the server's plan records current)
1. Make up a long random password (for example from a password manager).
2. RevenueCat → **Integrations** → **Webhooks** → add:
   - URL: the webhook URL at the top
   - Authorization header value: that password
   - Environment: both
3. Supabase dashboard → project → **Edge Functions** → **Secrets** → add
   `REVENUECAT_WEBHOOK_SECRET` = the same password.
4. Back in RevenueCat, **Send test event**. It should answer **200**.

Never paste this password into a chat or the repository.

### 5. The app's key
RevenueCat → **API keys** → copy the public **Google Play** key (it starts
`goog_`). It is meant to ship inside apps, so it isn't a secret.

GitHub → the repository → Settings → **Secrets and variables** → Actions →
**Variables** tab → **New repository variable**: name `REVENUECAT_KEY`,
value the `goog_` key. Every build after this can sell plans.

---

## C. First real purchase test
1. Tell me "build", then upload the new `convora.aab` to Internal testing.
2. Install Convora from the Play testing link (a sideloaded APK can't buy).
3. Sign in, open Plans: Google's prices and "7 days free" should show.
4. Buy Pro as a license tester. Then check:
   - RevenueCat → Customers shows the purchase;
   - Supabase → Table editor → `entitlements` has a row for your user;
   - the app shows Pro.
5. Cancel in Play Store → Subscriptions. The plan stays until the period
   ends (test periods are minutes long), then goes back to Free.
