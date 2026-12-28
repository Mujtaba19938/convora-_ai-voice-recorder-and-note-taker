import Foundation
import Observation

/// One thing worth counting, named as in the Android app's
/// `lib/features/usage/usage_data.dart`.
///
/// Details are only ever yes or no, a rough length or a fixed word. There's
/// deliberately no way to pass text: a title, a transcript or an email
/// address must never end up here.
nonisolated struct UsageEvent: Equatable, Sendable {
    nonisolated enum Detail: Equatable, Sendable {
        case flag(Bool)
        case word(String)
    }

    let name: String
    let details: [String: Detail]

    private init(_ name: String, _ details: [String: Detail] = [:]) {
        self.name = name
        self.details = details
    }

    /// Said yes to sharing on the way to signing up.
    static let setupFinished = UsageEvent("setup_finished")
    static let appOpened = UsageEvent("app_opened")
    static let signedUp = UsageEvent("signed_up")
    static let summaryOpened = UsageEvent("summary_opened")
    /// This app only has email accounts.
    static let signedIn = UsageEvent("signed_in", ["google": .flag(false)])
    /// This app only transcribes on the server.
    static let transcriptDone = UsageEvent("transcript_done", ["on_phone": .flag(false)])

    static func recordingSaved(_ length: TimeInterval, video: Bool) -> UsageEvent {
        UsageEvent("recording_saved", ["length": .word(roughLength(length)), "video": .flag(video)])
    }

    static func transcriptFailed(_ reason: UsageFailure) -> UsageEvent {
        UsageEvent("transcript_failed", ["reason": .word(reason.rawValue)])
    }

    static func questionAsked(withFiles: Bool) -> UsageEvent {
        UsageEvent("question_asked", ["with_files": .flag(withFiles)])
    }

    static func exported(_ what: UsageExport) -> UsageEvent {
        UsageEvent("exported", ["what": .word(what.rawValue)])
    }

    /// A range rather than the exact length.
    static func roughLength(_ seconds: TimeInterval) -> String {
        switch seconds / 60 {
        case ..<1: "under 1 min"
        case ..<5: "1-5 min"
        case ..<15: "5-15 min"
        case ..<30: "15-30 min"
        case ..<60: "30-60 min"
        default: "over 60 min"
        }
    }
}

/// Why a transcript or summary wasn't made.
nonisolated enum UsageFailure: String, Sendable {
    case noSpeech, connection, service, other
}

/// What was exported.
nonisolated enum UsageExport: String, Sendable {
    case document, sharedAudio
}

/// Where usage data goes: PostHog, or a stand-in for tests.
protocol UsageSending {
    func start()
    func stop()
    func send(_ event: UsageEvent)
}

/// Asks to be shown and answered: takes everything, sends nothing.
struct SilentUsageSender: UsageSending {
    func start() {}
    func stop() {}
    func send(_ event: UsageEvent) {}
}

/// Counts what people do in the app, if they said yes to it. Nothing is
/// started before that, and it's shut down again when they change their mind.
@Observable
final class UsageData {
    /// Coming back after this long counts as opening the app again.
    static let reopenAfter: TimeInterval = 30 * 60

    private let settings: AppSettings
    /// Nil in builds and demos without usage data, which never ask.
    private let sender: (any UsageSending)?
    private let now: () -> Date
    private var leftAt: Date?

    init(settings: AppSettings, sender: (any UsageSending)?, now: @escaping () -> Date = Date.init) {
        self.settings = settings
        self.sender = sender
        self.now = now
        if settings.shareUsage == true { sender?.start() }
    }

    var isSupported: Bool { sender != nil }

    /// Not asked yet.
    var shouldAsk: Bool { isSupported && settings.shareUsage == nil }

    /// Whether the person shares usage data.
    var isSharing: Bool { isSupported && settings.shareUsage == true }

    /// The person's answer, from the question or from Settings.
    func setSharing(_ on: Bool) {
        let was = isSharing
        settings.shareUsage = on
        guard on != was else { return }
        if on { sender?.start() } else { sender?.stop() }
    }

    /// Counts [event]; does nothing while sharing is off.
    func count(_ event: UsageEvent) {
        guard isSharing else { return }
        sender?.send(event)
    }

    /// The app went to the background.
    func left() {
        leftAt = now()
    }

    /// The app came back: not counted after a moment in another app or a
    /// permission prompt.
    func returned() {
        guard let left = leftAt else { return }
        leftAt = nil
        if now().timeIntervalSince(left) >= Self.reopenAfter { count(.appOpened) }
    }
}
