# Usage data with PostHog (approved 2026-12-27)

**Why:** see where people stop and which features they use, before a wider
launch, without breaking the promise that recordings and notes stay private.

**Approaches**
- *Ask once* (picked): fewer people counted, but honest after promising no
  tracking, and the safer choice where consent is needed (EU, UK).
- *On by default with a switch*: more data, but surprises people.

**Design**
- One screen, "Help improve Convora?", with Yes and No of equal weight. New
  users see it after setup, before signing up; others once after the update.
  It never comes before a one-tap recording. A switch in Settings changes it.
- PostHog isn't started, and nothing is sent, before a Yes.
- A fixed list of events (`UsageEvent`), whose details are yes/no, a rough
  length or a fixed word. No text a person wrote or said can be passed.
- A random ID, no person profiles, no country lookup, PostHog's EU region.
- No screen recording, surveys, feature flags or automatic events.
- Android first. Builds without `POSTHOG_KEY` have no question and no switch.
- Privacy policy, website, Settings text and Play answers change with it.

**Not covered:** steps before the question (setup itself) can't be counted.
