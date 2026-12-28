<!-- posthog:setup:start -->
## PostHog

This folder sends data to PostHog project 420775 on https://eu.posthog.com, set in `posthog.json`. Start PostHog tasks with these commands:

- Adding tracking for a new feature: `hog skills read instrument-product-analytics`
- Feature flags and experiments: `hog skills read instrument-feature-flags`, `hog skills read instrument-experiments`
- Debugging errors (error tracking): `hog skills read instrument-error-tracking`
- Logs, metrics, and tracing (APM): `hog skills read instrument-logs`, `hog skills search metrics`, `hog skills read instrument-tracing`
- Querying data from other tools (data warehouse): `hog skills read instrument-data-warehouse`
- Tracking how agents use an MCP server (MCP analytics): `hog skills read instrument-mcp-analytics`
- Checking metrics or answering product questions: `hog query run "<HogQL>"` (see `hog skills search query data` for how to write HogQL)
- Sending PostHog's browser requests through the app's own domain (reverse proxy): `hog skills read instrument-reverse-proxy`
- Anything else: `hog skills search <keywords>`
<!-- posthog:setup:end -->

## Usage data rules

What people are told in the app and the privacy policy comes before
PostHog's general advice:

- Nothing starts or is sent before the person said yes.
- Count only through `UsageEvent` (`lib/features/usage/usage_data.dart`; on
  iPhone `ios-native/Convora/Services/UsageData.swift`, with the same names),
  whose details never hold text a person wrote or said.
- A random ID only: no `identify()`, no person profiles.
- No session replay, surveys, automatic events or data imports, unless the
  question in the app and `legal/privacy.html` are changed first.
