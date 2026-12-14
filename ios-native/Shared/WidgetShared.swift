import Foundation
import AppIntents

/// What the home-screen widget shows, written by the app into the shared
/// App Group folder. Texts come ready in the app's language, since the
/// widget has no copy of the app's strings.
nonisolated struct WidgetSnapshot: Codable, Equatable, Sendable {
    var openTodos: Int
    /// The next open to-dos, soonest first.
    var next: [String]
    var recordLabel: String
    var todosTitle: String
    /// "3 open to-dos".
    var countText: String
    var emptyText: String
    var rightToLeft: Bool

    static let placeholder = WidgetSnapshot(
        openTodos: 0, next: [], recordLabel: "Record", todosTitle: "To-dos",
        countText: "0 open to-dos", emptyText: "No to-dos yet.", rightToLeft: false
    )
}

/// The folder the app and the widget share.
nonisolated enum SharedFolder {
    static let group = "group.com.convora.convora"

    static var url: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
    }

    static var snapshotFile: URL? { url?.appending(path: "widget.json") }

    static func read() -> WidgetSnapshot? {
        guard let file = snapshotFile, let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    /// Saves [snapshot]; false when there's no shared folder or nothing changed.
    @discardableResult
    static func write(_ snapshot: WidgetSnapshot) -> Bool {
        guard let file = snapshotFile, read() != snapshot,
              let data = try? JSONEncoder().encode(snapshot) else { return false }
        return (try? data.write(to: file, options: .atomic)) != nil
    }
}

/// Links into the app: `convora://record` and `convora://todos`.
nonisolated enum DeepLink {
    static let record = URL(string: "convora://record")!
    static let todos = URL(string: "convora://todos")!
}

/// Opens Convora on the recorder: the Control Center and Lock Screen
/// button.
nonisolated struct StartRecordingIntent: AppIntent {
    static let title: LocalizedStringResource = "Start recording"
    static let description = IntentDescription("Opens Convora and starts a new recording.")
    static let openAppWhenRun = true

    init() {}

    func perform() async throws -> some IntentResult {
        await IntentInbox.post(DeepLink.record)
        return .result()
    }
}

/// Links that intents hand to the app, which opens them when its window
/// is ready.
@MainActor
enum IntentInbox {
    static var pending: URL?
    static let notification = Notification.Name("ConvoraIntentLink")

    static func post(_ url: URL) {
        pending = url
        NotificationCenter.default.post(name: notification, object: nil)
    }

    static func take() -> URL? {
        defer { pending = nil }
        return pending
    }
}
