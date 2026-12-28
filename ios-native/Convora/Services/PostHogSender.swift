import Foundation
import PostHog

/// Sends usage data to PostHog, in its EU region. `UsageData` only starts
/// this after a yes.
struct PostHogSender: UsageSending {
    /// PostHog's project key, which can only send events: public by design,
    /// and the same one the Android app ships.
    static let key = "phc_qAx8EJqthHNRmQZzfXa2XsjSHJPmAnfsG3UyB2Jw7kZZ"

    /// Only what `send` is given goes out: everything PostHog can collect
    /// by itself is off. Check this list when updating the package.
    static func config() -> PostHogConfig {
        let c = PostHogConfig(projectToken: key, host: "https://eu.i.posthog.com")
        c.personProfiles = .never
        c.setDefaultPersonProperties = false
        c.disableGeoIp = true
        c.captureApplicationLifecycleEvents = false
        c.captureScreenViews = false
        c.captureElementInteractions = false
        c.captureSwiftUIElementInteractions = false
        c.rageClickConfig.enabled = false
        c.errorTrackingConfig.autoCapture = false
        c.capturePushNotificationSubscriptions = false
        c.capturePushNotificationOpened = false
        c.enableSwizzling = false
        c.sessionReplay = false
        c.surveys = false
        c.preloadFeatureFlags = false
        c.sendFeatureFlagEvent = false
        return c
    }

    func start() {
        PostHogSDK.shared.setup(Self.config())
        // Still marked from `stop`: a yes after a no gets a new random ID.
        if PostHogSDK.shared.isOptOut() {
            PostHogSDK.shared.reset()
            PostHogSDK.shared.optIn()
        }
    }

    /// Shuts PostHog down. Not with `reset()`: that asks PostHog's server
    /// for feature flags. Closing sends what was counted before the no,
    /// then nothing more.
    func stop() {
        PostHogSDK.shared.optOut()
        PostHogSDK.shared.close()
    }

    func send(_ event: UsageEvent) {
        PostHogSDK.shared.capture(event.name, properties: event.details.mapValues { detail -> Any in
            switch detail {
            case .flag(let value): value
            case .word(let value): value
            }
        })
    }
}
