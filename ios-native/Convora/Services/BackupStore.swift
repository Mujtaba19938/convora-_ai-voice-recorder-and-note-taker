import Foundation
import Observation
import CryptoKit

/// A recording as the cloud backup holds it.
struct CloudItem: Sendable {
    var id: String
    /// The recording's JSON, without the fields only this phone needs.
    var json: Data
    /// Whether the backup also holds the audio.
    var hasAudio: Bool
}

/// The signed-in person's cloud backup. Swapped for a fake in tests.
protocol CloudBackup {
    /// "none", "text" or "all".
    func backupLevel() async throws -> String
    func list() async throws -> [CloudItem]
    func put(id: String, json: Data, audio: URL?) async throws
    func downloadAudio(id: String, to file: URL) async throws
    func delete(ids: [String]) async throws
}

extension ConvoraAPI: CloudBackup {}

/// Keeps the library and the cloud backup in step, the same backup the
/// Android app uses, so recordings move between the two.
///
/// It remembers a fingerprint of each recording as last backed up: one
/// that changed goes up again, and one that's gone from this phone is
/// deleted from the backup.
@Observable
final class BackupStore {
    enum Status: Equatable { case off, syncing, synced, failed, notInPlan }

    private(set) var status: Status = .off
    /// What the plan backs up: "none", "text" or "all"; nil until known.
    private(set) var level: String?

    private let store: RecordingStore
    private let cloud: CloudBackup?
    private var state: SyncFile
    private var running = false
    private var again = false
    private var pullWanted = false
    private var pending: Task<Void, Never>?
    /// Who is signed in now; the backup only runs for its owner.
    private var user: String?

    struct SyncFile: Codable {
        /// The account these recordings belong to.
        var owner: String?
        /// Fingerprint of each recording's backed-up JSON, by id.
        var synced: [String: String] = [:]
    }

    init(store: RecordingStore, cloud: CloudBackup?) {
        self.store = store
        self.cloud = cloud
        state = (try? Data(contentsOf: store.folder.appending(path: "sync.json")))
            .flatMap { try? JSONDecoder().decode(SyncFile.self, from: $0) } ?? SyncFile()
    }

    private var file: URL { store.folder.appending(path: "sync.json") }

    private func saveState() {
        if let data = try? JSONEncoder().encode(state) { try? data.write(to: file, options: .atomic) }
    }

    // MARK: The recording's JSON in the backup

    /// [r] as the backup holds it: the Android app's `toCloudJson`.
    static func cloudJSON(_ r: Recording) -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(r),
              var dict = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return Data() }
        for key in ["filePath", "attachments", "frames", "audioInCloud", "id"] { dict.removeValue(forKey: key) }
        // Nulls are left out, as Android writes them.
        dict = dict.filter { !($0.value is NSNull) }
        return (try? JSONSerialization.data(withJSONObject: dict, options: .sortedKeys)) ?? Data()
    }

    static func fingerprint(_ r: Recording) -> String {
        SHA256.hash(data: cloudJSON(r)).map { String(format: "%02x", $0) }.joined()
    }

    /// The recording a backup entry holds; nil when it can't be read.
    static func recording(from item: CloudItem) -> Recording? {
        guard var dict = (try? JSONSerialization.jsonObject(with: item.json)) as? [String: Any] else { return nil }
        dict["id"] = item.id
        dict["audioInCloud"] = item.hasAudio
        dict.removeValue(forKey: "filePath")
        dict.removeValue(forKey: "frames")
        guard let data = try? JSONSerialization.data(withJSONObject: dict),
              var r = try? JSONDecoder().decode(Recording.self, from: data) else { return nil }
        // Work that was running when it was backed up won't resume.
        if r.aiStatus.isProcessing {
            r.aiStatus = .failed
            r.aiError = nil
        }
        return r
    }

    /// Recordings that changed since they were last backed up.
    var dirty: [Recording] {
        store.recordings.filter { state.synced[$0.id] != Self.fingerprint($0) }
    }

    // MARK: Syncing

    /// Adopts the signed-in account's backup: another account's recordings
    /// leave this phone first, and ones from before any sign-in join it.
    func signedIn(as userId: String?) async {
        user = userId
        guard let userId, cloud != nil else {
            pending?.cancel()
            status = .off
            return
        }
        if state.owner != userId {
            if state.owner != nil { store.deleteAll() }
            state = SyncFile(owner: userId)
            saveState()
        }
        await sync(pull: true)
    }

    /// Forgets the backup, for a deleted account.
    func reset() {
        pending?.cancel()
        state = SyncFile()
        saveState()
        status = .off
    }

    /// Backs up soon after the library changes, once per burst of changes.
    func changed() {
        guard user != nil, user == state.owner, cloud != nil else { return }
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            await sync()
        }
    }

    /// Backs up what changed, and with [pull] fetches the backup first.
    /// Failures wait for the next change, sign-in or launch.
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
            await syncOnce()
        } while again
    }

    private func syncOnce() async {
        guard let cloud, user != nil, user == state.owner else {
            status = .off
            return
        }
        status = .syncing
        do {
            if level == nil { level = try? await cloud.backupLevel() }
            if pullWanted {
                try await pull(cloud)
                pullWanted = false
            }
            // Gone from this phone: delete from the backup. The one Undo
            // can still bring back waits.
            let here = Set(store.recordings.map(\.id))
            let gone = state.synced.keys.filter { !here.contains($0) && $0 != store.lastDeleted?.id }
            if !gone.isEmpty {
                try await cloud.delete(ids: gone)
                for id in gone { state.synced.removeValue(forKey: id) }
                saveState()
            }
            // Restoring and deleting work on every plan; backing up needs
            // one that includes it. While the plan isn't known, the
            // server decides.
            if level == "none" {
                status = .notInPlan
                return
            }
            for r in dirty where !r.aiStatus.isProcessing {
                let audio = (level ?? "all") == "all" && !r.audioInCloud ? store.audioURL(r) : nil
                try await cloud.put(id: r.id, json: Self.cloudJSON(r), audio: audio)
                if audio != nil { store.update(r.id) { $0.audioInCloud = true } }
                state.synced[r.id] = Self.fingerprint(r)
                saveState()
            }
            status = dirty.contains { !$0.aiStatus.isProcessing } ? .syncing : .synced
        } catch APIError.planLimit(_) {
            status = .notInPlan
            level = nil
        } catch {
            status = .failed
        }
    }

    /// Adds recordings only the backup has, and marks what it lacks to go
    /// (back) up.
    private func pull(_ cloud: CloudBackup) async throws {
        let remote = try await cloud.list()
        var added: [Recording] = []
        var ids = Set<String>()
        for item in remote {
            ids.insert(item.id)
            if let mine = store.byId(item.id) {
                if mine.audioInCloud != item.hasAudio {
                    store.update(item.id) { $0.audioInCloud = item.hasAudio }
                }
                if state.synced[item.id] == nil, let theirs = Self.recording(from: item),
                   Self.fingerprint(theirs) == Self.fingerprint(mine) {
                    state.synced[item.id] = Self.fingerprint(mine)
                }
            } else if state.synced[item.id] == nil, let r = Self.recording(from: item) {
                added.append(r)
                state.synced[item.id] = Self.fingerprint(r)
            }
        }
        // Backed up once but missing now: send again, audio too.
        for r in store.recordings where !ids.contains(r.id) {
            state.synced.removeValue(forKey: r.id)
            if r.audioInCloud { store.update(r.id) { $0.audioInCloud = false } }
        }
        if !added.isEmpty { store.restore(added) }
        saveState()
    }

    /// The playable audio of [id], downloaded from the backup when it isn't
    /// on this phone; nil when there's none.
    func ensureAudio(_ id: String) async throws -> URL? {
        guard let r = store.byId(id) else { return nil }
        if let url = store.audioURL(r) { return url }
        guard r.audioInCloud, let cloud else { return nil }
        let name = "restored-\(id).m4a"
        try await cloud.downloadAudio(id: id, to: store.audioFolder.appending(path: name))
        store.update(id) { $0.filePath = name }
        return store.byId(id).flatMap(store.audioURL)
    }
}
