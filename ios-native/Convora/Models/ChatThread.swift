import Foundation

/// One message in the chat.
struct ChatMessage: Identifiable, Hashable, Sendable {
    enum Role: String, Sendable { case user, assistant }

    let id = UUID()
    var role: Role
    var text: String
    /// When it was said, to the millisecond, as the Android app keeps it.
    var at: Date
    /// Names of the voice notes or videos the person sent with it.
    var files: [String]

    init(role: Role, text: String, at: Date = .nowMs, files: [String] = []) {
        self.role = role
        self.text = text
        self.at = at
        self.files = files
    }

    /// A voice note or video sent with "+": no text, so the AI skips it.
    var isUpload: Bool { role == .user && text.isEmpty && !files.isEmpty }

    // The same message whatever its in-memory id.
    static func == (a: ChatMessage, b: ChatMessage) -> Bool {
        a.role == b.role && a.text == b.text && a.at.ms == b.at.ms && a.files == b.files
    }

    func hash(into h: inout Hasher) {
        h.combine(role)
        h.combine(text)
        h.combine(at.ms)
        h.combine(files)
    }

    /// The Android app's `ChatMessage.toJson`.
    var json: [String: Any] {
        var j: [String: Any] = ["role": role.rawValue, "text": text, "atMs": at.ms]
        if !files.isEmpty { j["files"] = files }
        return j
    }

    init(json: [String: Any]) {
        role = Role(rawValue: json["role"] as? String ?? "") ?? .user
        text = json["text"] as? String ?? ""
        at = Date(ms: (json["atMs"] as? NSNumber)?.int64Value ?? 0)
        files = (json["files"] as? [Any])?.compactMap { $0 as? String } ?? []
    }
}

extension Date {
    /// Milliseconds since 1970, as both apps and the server count time.
    var ms: Int64 { Int64((timeIntervalSince1970 * 1000).rounded(.down)) }

    init(ms: Int64) { self.init(timeIntervalSince1970: TimeInterval(ms) / 1000) }

    /// Now, to the millisecond, so it reads back the same once saved.
    static var nowMs: Date { Date(ms: Date().ms) }
}

/// One saved conversation, for the chat history. Its JSON is the Android
/// app's `ChatThread.toJson`, so chats move between the two through the
/// cloud.
struct ChatThread: Identifiable, Hashable, Sendable {
    var id: String
    var createdAt: Date
    /// When something was last said, for sorting and grouping.
    var updatedAt: Date
    var messages: [ChatMessage] = []
    /// The recording it's about, or nil for all of them.
    var scopeId: String?
    /// The name the person gave it, if they renamed it.
    var customTitle: String?
    /// Pinned chats stay at the top of the history.
    var pinned = false
    /// When it was last changed in any way; the newer change wins between
    /// phones.
    var editedAt: Date?

    var changedAt: Date { editedAt ?? updatedAt }

    /// The name shown in the history: the person's, else their first
    /// question (or the first file they sent), cut to fit; nil when there
    /// is nothing to go by.
    var title: String? {
        if let customTitle { return customTitle }
        for m in messages where m.role == .user {
            let text = m.text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            if !text.isEmpty {
                guard text.count > 60 else { return text }
                return String(text.prefix(59)).trimmingCharacters(in: .whitespaces) + "…"
            }
            if let file = m.files.first { return file }
        }
        return nil
    }

    /// Whether every word of [query] is in its title or messages.
    func matches(_ query: String) -> Bool {
        let words = query.lowercased().split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return true }
        let haystack = ([customTitle ?? ""] + messages.flatMap { [$0.text] + $0.files })
            .joined(separator: " ").lowercased()
        return words.allSatisfy { haystack.contains($0) }
    }

    var json: [String: Any] {
        var j: [String: Any] = [
            "id": id,
            "createdAtMs": createdAt.ms,
            "updatedAtMs": updatedAt.ms,
            "messages": messages.map(\.json),
        ]
        if let scopeId { j["scopeId"] = scopeId }
        if let customTitle { j["title"] = customTitle }
        if pinned { j["pinned"] = true }
        if let editedAt { j["editedAtMs"] = editedAt.ms }
        return j
    }

    init(id: String, createdAt: Date, updatedAt: Date, messages: [ChatMessage] = [], scopeId: String? = nil,
         customTitle: String? = nil, pinned: Bool = false, editedAt: Date? = nil) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.messages = messages
        self.scopeId = scopeId
        self.customTitle = customTitle
        self.pinned = pinned
        self.editedAt = editedAt
    }

    /// Nil when [json] isn't a usable chat.
    init?(json: Any?) {
        guard let j = json as? [String: Any], let id = j["id"] as? String, !id.isEmpty else { return nil }
        func time(_ key: String) -> Date? { (j[key] as? NSNumber).map { Date(ms: $0.int64Value) } }
        self.id = id
        createdAt = time("createdAtMs") ?? Date(ms: 0)
        updatedAt = time("updatedAtMs") ?? Date(ms: 0)
        messages = (j["messages"] as? [Any] ?? []).compactMap { ($0 as? [String: Any]).map(ChatMessage.init(json:)) }
        scopeId = j["scopeId"] as? String
        if let t = (j["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty {
            customTitle = t
        }
        pinned = j["pinned"] as? Bool == true
        editedAt = time("editedAtMs")
    }
}

/// Where in the history a chat goes.
enum ChatGroup: CaseIterable, Sendable {
    case pinned, today, yesterday, week, older

    var titleKey: String {
        switch self {
        case .pinned: "chatsPinned"
        case .today: "chatsToday"
        case .yesterday: "chatsYesterday"
        case .week: "chatsWeek"
        case .older: "chatsOlder"
        }
    }

    /// [threads] grouped for the history, each group newest first; empty
    /// groups left out.
    static func group(_ threads: [ChatThread], now: Date = Date(), calendar: Calendar = .current) -> [(ChatGroup, [ChatThread])] {
        let today = calendar.startOfDay(for: now)
        func groupOf(_ t: ChatThread) -> ChatGroup {
            if t.pinned { return .pinned }
            let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: t.updatedAt), to: today).day ?? 0
            if days <= 0 { return .today }
            if days == 1 { return .yesterday }
            if days < 7 { return .week }
            return .older
        }
        let sorted = threads.sorted { $0.updatedAt > $1.updatedAt }
        return allCases.compactMap { g in
            let list = sorted.filter { groupOf($0) == g }
            return list.isEmpty ? nil : (g, list)
        }
    }
}
