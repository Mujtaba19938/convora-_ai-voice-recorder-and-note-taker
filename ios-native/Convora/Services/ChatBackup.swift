import Foundation
import Observation

/// The signed-in person's chats in the cloud. Swapped for a fake in tests.
protocol ChatCloud {
    func chatList() async throws -> [CloudChat]
    /// Backs up [chats]; returns the ids the cloud already had newer.
    func chatPut(_ chats: [CloudChat]) async throws -> Set<String>
    func chatDelete(ids: [String]) async throws
}

extension ConvoraAPI: ChatCloud {}

/// Keeps the chat history and the cloud in step, on every plan, the same
/// chats the Android app keeps (its `ChatController` sync): the newer edit
/// wins, deletions spread, and another account signing in clears this
/// phone's chats first.
@Observable
final class ChatBackup {
    private let chat: ChatStore
    private let cloud: ChatCloud?
    private var running = false
    private var again = false
    private var pullWanted = false
    private var pending: Task<Void, Never>?
    /// Who is signed in now; the backup only runs for its owner.
    private var user: String?

    /// The most chats one call sends.
    static let batch = 50
    /// A chat longer than this isn't backed up: the server refuses it.
    static let maxChatBytes = 390_000

    init(chat: ChatStore, cloud: ChatCloud?) {
        self.chat = chat
        self.cloud = cloud
        chat.onChange = { [weak self] in self?.changed() }
    }

    /// Adopts the signed-in account's chats.
    func signedIn(as userId: String?) async {
        user = userId
        guard let userId, cloud != nil else {
            pending?.cancel()
            return
        }
        if chat.sync.owner != userId {
            if chat.sync.owner != nil {
                chat.wipe()
                chat.sync.owner = userId
            } else {
                chat.adopt(owner: userId)
            }
        }
        await sync(pull: true)
    }

    /// Backs up about two seconds after a change, once per burst.
    func changed() {
        guard user != nil, user == chat.sync.owner, cloud != nil else { return }
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            await sync()
        }
    }

    /// Backs up what changed, and with [pull] fetches the cloud's chats
    /// first. Failures wait for the next change, sign-in or launch.
    func sync(pull: Bool = false) async {
        pullWanted = pullWanted || pull
        if running {
            again = true
            return
        }
        running = true
        defer { running = false }
        repeat {
            again = false
            do {
                try await syncOnce()
            } catch {
                return
            }
        } while again
    }

    private func syncOnce() async throws {
        guard let cloud, let me = user, me == chat.sync.owner else { return }
        if pullWanted {
            let remote = try await cloud.chatList()
            guard user == me else { return }
            chat.applyCloud(remote)
            pullWanted = false
        }
        if !chat.sync.pendingDeletes.isEmpty {
            let ids = Array(chat.sync.pendingDeletes)
            try await cloud.chatDelete(ids: ids)
            guard user == me else { return }
            chat.sync.pendingDeletes.subtract(ids)
        }
        let dirty = Array(chat.sync.dirty)
        for start in stride(from: 0, to: dirty.count, by: Self.batch) {
            var batch: [CloudChat] = []
            for id in dirty[start..<min(start + Self.batch, dirty.count)] {
                guard let t = chat.byId(id) else {
                    chat.sync.dirty.remove(id)
                    continue
                }
                let c = CloudChat(t)
                guard c.json.count <= Self.maxChatBytes else {
                    chat.sync.dirty.remove(id)
                    continue
                }
                batch.append(c)
            }
            guard !batch.isEmpty else { continue }
            let kept = try await cloud.chatPut(batch)
            guard user == me else { return }
            // Done, unless it changed again while it went up.
            for c in batch where chat.byId(c.id)?.changedAt.ms == c.updatedAt.ms {
                chat.sync.dirty.remove(c.id)
            }
            // The cloud has newer: fetch it.
            if !kept.isEmpty {
                pullWanted = true
                again = true
            }
        }
    }
}
