import Foundation
import Observation

/// What the chat backup still has to do, kept between launches.
struct ChatSyncFile: Codable, Equatable {
    /// The account these chats belong to, or nil before any sign-in.
    var owner: String?
    /// Chats changed here that the cloud doesn't have yet.
    var dirty: Set<String> = []
    /// Chats deleted here that the cloud still has.
    var pendingDeletes: Set<String> = []
}

/// A chat as the cloud holds it.
struct CloudChat: Sendable {
    var id: String
    /// The chat's JSON; empty for a deleted one.
    var json: Data
    var updatedAt: Date
    var deleted: Bool

    init(id: String, json: Data = Data(), updatedAt: Date, deleted: Bool = false) {
        self.id = id
        self.json = json
        self.updatedAt = updatedAt
        self.deleted = deleted
    }

    init(_ thread: ChatThread) {
        self.init(id: thread.id, json: ChatStore.data(thread.json), updatedAt: thread.changedAt)
    }

    var thread: ChatThread? {
        guard var j = (try? JSONSerialization.jsonObject(with: json)) as? [String: Any] else { return nil }
        j["id"] = id
        return ChatThread(json: j)
    }
}

/// The AI chat: the conversation, what it's about (all recordings or one),
/// the answer as it streams in, and the saved chats of the history. Saved
/// as `chats.json` next to the recordings.
@Observable
final class ChatStore {
    private(set) var messages: [ChatMessage] = []
    /// The recording the chat is about; nil for all of them.
    private(set) var scopeId: String?
    private(set) var streaming = false
    private(set) var error: String?

    /// The saved chats, in no order: the history sorts them.
    private(set) var threads: [ChatThread] = []
    /// The open chat's id in the history.
    private(set) var currentId = ChatStore.newId()
    /// What the chat backup still has to do.
    var sync = ChatSyncFile() {
        didSet { if sync != oldValue { saveSync() } }
    }

    /// Called when a chat changed, so the backup sends it shortly.
    var onChange: (() -> Void)?

    private let store: RecordingStore
    private let folder: URL
    private var task: Task<Void, Never>?

    init(store: RecordingStore, folder: URL? = nil) {
        self.store = store
        self.folder = folder ?? store.folder
        load()
    }

    static func newId() -> String { "c\(Int64(Date().timeIntervalSince1970 * 1_000_000))" }

    static func data(_ json: [String: Any]) -> Data {
        (try? JSONSerialization.data(withJSONObject: json, options: .sortedKeys)) ?? Data()
    }

    func byId(_ id: String) -> ChatThread? { threads.first { $0.id == id } }

    // MARK: The open chat

    /// Talks about [id] from now on, or about everything (nil).
    func focus(on id: String?) {
        guard id != scopeId else { return }
        scopeId = id
        commit()
    }

    /// Starts a new conversation; the last one stays in the history, and
    /// the scope stays.
    func newChat() {
        stop()
        currentId = Self.newId()
        messages = []
        error = nil
        commit()
    }

    /// Opens a saved chat; the one open now stays in the history.
    func open(_ id: String) {
        guard id != currentId, let t = byId(id) else { return }
        stop()
        currentId = id
        messages = t.messages
        // A recording deleted since: the chat goes back to all of them.
        scopeId = t.scopeId.flatMap { store.byId($0) == nil ? nil : $0 }
        error = nil
        commit()
    }

    /// Asks [question] and streams the answer into the last message.
    func send(_ question: String) {
        let text = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !streaming else { return }
        store.usage?.count(.questionAsked(withFiles: messages.last?.isUpload == true))
        messages.append(ChatMessage(role: .user, text: text))
        commit()
        answer()
    }

    /// Shows a voice note or video sent with "+" as a message of the
    /// person's naming it.
    func addUpload(_ name: String) {
        let upload = ChatMessage(role: .user, text: "", files: [name])
        // An answer streaming in writes into the last message: keep it last.
        messages.insert(upload, at: streaming && !messages.isEmpty ? messages.count - 1 : messages.count)
        commit()
    }

    /// Asks the last question again after a failure.
    func retry() {
        guard !streaming, let last = messages.last(where: { !$0.isUpload }), last.role == .user else { return }
        answer()
    }

    func stop() {
        task?.cancel()
        task = nil
        streaming = false
        // An answer cut off before any of it came is dropped.
        if messages.last?.role == .assistant, messages.last?.text.isEmpty == true {
            messages.removeLast()
        }
    }

    private func answer() {
        error = nil
        let recordings: [Recording]
        // A chat about one video sends its stills too.
        var frames: [VideoStill] = []
        if let scopeId, let r = store.byId(scopeId) {
            recordings = [r]
            frames = store.stills(of: r)
        } else {
            recordings = store.chatReady
        }
        let asked = messages.filter { !$0.isUpload }
        let id = currentId
        messages.append(ChatMessage(role: .assistant, text: ""))
        streaming = true
        task = Task {
            do {
                for try await piece in store.ai.chat(
                    messages: asked,
                    recordings: recordings,
                    focused: scopeId != nil,
                    frames: frames
                ) {
                    guard id == currentId, let last = messages.indices.last else { break }
                    messages[last].text += piece
                }
            } catch {
                if messages.last?.role == .assistant, messages.last?.text.isEmpty == true {
                    messages.removeLast()
                }
                self.error = (error as? APIError)?.message ?? tr("errAiFailed")
            }
            guard id == currentId else { return }
            streaming = false
            commit()
        }
    }

    /// Keeps the open chat in the history once something has been said.
    private func commit() {
        let kept = messages.filter { $0.role == .user || !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard kept.contains(where: { $0.role == .user }) else { return save() }
        let existing = byId(currentId)
        // Nothing new: opening a chat doesn't count as an edit.
        if let existing, existing.messages == kept, existing.scopeId == scopeId { return save() }
        let now = Date.nowMs
        var t = existing ?? ChatThread(id: currentId, createdAt: kept[0].at, updatedAt: kept[kept.count - 1].at)
        t.messages = kept
        t.scopeId = scopeId
        t.updatedAt = kept[kept.count - 1].at
        t.editedAt = now
        upsert(t)
        changed(t.id)
        save()
    }

    private func upsert(_ t: ChatThread) {
        if let i = threads.firstIndex(where: { $0.id == t.id }) { threads[i] = t } else { threads.append(t) }
    }

    // MARK: The history

    /// Renames chat [id]; an empty [title] goes back to its first question.
    func rename(_ id: String, to title: String) {
        guard var t = byId(id) else { return }
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        t.customTitle = name.isEmpty ? nil : name
        t.editedAt = .nowMs
        upsert(t)
        changed(id)
        save()
    }

    func togglePin(_ id: String) {
        guard var t = byId(id) else { return }
        t.pinned.toggle()
        t.editedAt = .nowMs
        upsert(t)
        changed(id)
        save()
    }

    /// Deletes chat [id] and returns it, for Undo. Deleting the open chat
    /// starts a new one.
    @discardableResult
    func delete(_ id: String) -> ChatThread? {
        guard let t = byId(id) else { return nil }
        threads.removeAll { $0.id == id }
        sync.dirty.remove(id)
        sync.pendingDeletes.insert(id)
        if id == currentId {
            stop()
            currentId = Self.newId()
            messages = []
            error = nil
        }
        save()
        onChange?()
        return t
    }

    /// Puts back a chat [delete] took out. Once the deletion has reached
    /// the cloud it comes back as a new chat there, so the deleted one
    /// stays deleted on every phone.
    func restore(_ thread: ChatThread) {
        var back = thread
        if !sync.pendingDeletes.contains(thread.id) {
            back.id = Self.newId()
            back.editedAt = .nowMs
        }
        upsert(back)
        changed(back.id)
        save()
    }

    private func changed(_ id: String) {
        sync.dirty.insert(id)
        sync.pendingDeletes.remove(id)
        onChange?()
    }

    // MARK: The cloud

    /// The result of [merge].
    struct Merge {
        var threads: [ChatThread]
        /// Chats this phone has newer, or the cloud lacks: to back up.
        var push: Set<String> = []
        /// Chats here that were deleted on another phone.
        var removed: Set<String> = []
        /// Chats another phone added or changed.
        var replaced: Set<String> = []
    }

    /// Merges what the cloud holds into the chats here, as the Android
    /// app's `mergeCloudChats`: the newer edit wins; a deleted marker
    /// removes a chat unless it was edited here after the deletion; a chat
    /// deleted here and not yet in the cloud stays deleted.
    static func merge(_ local: [ChatThread], _ remote: [CloudChat], pendingDeletes: Set<String> = []) -> Merge {
        var byId = Dictionary(local.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var m = Merge(threads: [])
        var seen = Set<String>()
        for c in remote {
            seen.insert(c.id)
            if pendingDeletes.contains(c.id) { continue }
            let here = byId[c.id]
            if c.deleted {
                guard let here else { continue }
                if here.changedAt.ms > c.updatedAt.ms {
                    m.push.insert(c.id)
                } else {
                    byId[c.id] = nil
                    m.removed.insert(c.id)
                }
                continue
            }
            guard let there = c.thread else { continue }
            if let here {
                if here.changedAt.ms < c.updatedAt.ms {
                    if here != there {
                        byId[c.id] = there
                        m.replaced.insert(c.id)
                    }
                } else if here.changedAt.ms > c.updatedAt.ms {
                    m.push.insert(c.id)
                }
            } else {
                byId[c.id] = there
                m.replaced.insert(c.id)
            }
        }
        for id in byId.keys where !seen.contains(id) { m.push.insert(id) }
        let localIds = Set(local.map(\.id))
        m.threads = local.compactMap { byId[$0.id] } + byId.values.filter { !localIds.contains($0.id) }
        return m
    }

    /// Takes in the cloud's chats, and the open chat with them.
    func applyCloud(_ remote: [CloudChat]) {
        let m = Self.merge(threads, remote, pendingDeletes: sync.pendingDeletes)
        threads = m.threads
        sync.dirty.formUnion(m.push)
        if m.removed.contains(currentId) {
            // Deleted on another phone: start a new chat.
            stop()
            currentId = Self.newId()
            messages = []
            error = nil
        } else if m.replaced.contains(currentId), !streaming, let t = byId(currentId) {
            messages = t.messages
            error = nil
        }
        save()
    }

    /// Takes every chat off this phone, for another account signing in.
    func wipe() {
        stop()
        threads = []
        currentId = Self.newId()
        messages = []
        error = nil
        sync = ChatSyncFile()
        save()
    }

    /// Chats from before any sign-in join [owner]'s account.
    func adopt(owner: String) {
        sync.owner = owner
        sync.dirty.formUnion(threads.map(\.id))
    }

    // MARK: Saving

    private var file: URL { folder.appending(path: "chats.json") }
    private var syncFile: URL { folder.appending(path: "chat-sync.json") }

    private func load() {
        if let data = try? Data(contentsOf: syncFile),
           let s = try? JSONDecoder().decode(ChatSyncFile.self, from: data) {
            sync = s
        }
        guard let data = try? Data(contentsOf: file),
              let j = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return }
        threads = (j["threads"] as? [Any] ?? []).compactMap { ChatThread(json: $0) }
        if let id = j["currentId"] as? String {
            currentId = id
            if let t = byId(id) {
                messages = t.messages
                scopeId = t.scopeId.flatMap { store.byId($0) == nil ? nil : $0 }
            }
        }
    }

    private func save() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let j: [String: Any] = ["currentId": currentId, "threads": threads.map(\.json)]
        try? Self.data(j).write(to: file, options: .atomic)
    }

    private func saveSync() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(sync) { try? data.write(to: syncFile, options: .atomic) }
    }
}
