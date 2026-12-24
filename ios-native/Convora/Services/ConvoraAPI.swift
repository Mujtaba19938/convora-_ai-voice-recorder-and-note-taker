import Foundation

/// What went wrong talking to Convora's server.
enum APIError: Error, Equatable {
    /// The sign-in expired; sign in again.
    case signedOut
    /// The plan's monthly allowance is used up; which limit, as the server
    /// names it (`transcriptions`, `summaries`, …), when it says.
    case planLimit(String?)
    /// The recording is too long or too big to send.
    case tooLarge(String?)
    /// No connection, or the server didn't answer in time.
    case network
    /// The server answered with an error.
    case server(String)

    /// The string that says which limit ran out, like the Android app's
    /// `PlanLimitKind`: an unknown or missing kind reads as AI messages.
    static func limitKey(_ kind: String?) -> String {
        switch kind {
        case "transcriptions": "limitTranscriptions"
        case "minutes": "limitMinutes"
        case "length": "limitLength"
        case "files": "limitFiles"
        case "backup": "limitBackup"
        case "summaries": "limitSummaries"
        case "rewrites": "limitRewrites"
        default: "limitMessages"
        }
    }

    @MainActor var message: String {
        switch self {
        case .signedOut: tr("authUnknown", ["detail": ""])
        case .planLimit(let kind): tr(Self.limitKey(kind))
        case .tooLarge(let detail): detail ?? tr("errTranscribeFailed")
        case .network: tr("authNetwork")
        case .server(let text): text
        }
    }
}

/// Talks to the `convora-ai` Supabase Edge Function, the same server and
/// requests as the Android app's `HttpAiService` (`lib/features/ai/ai_service.dart`).
struct ConvoraAPI {
    static let baseURL = URL(string: "https://nrbuizsbenxauyujacmb.supabase.co/functions/v1/convora-ai/")!

    /// Supabase's publishable key: public by design, as in the Android app.
    static let publishableKey = "sb_publishable_oyUGNe4Vhlnxsg5gSOF-Cg_TjH3xkvh"

    /// The signed-in person's Firebase ID token; the server rejects requests
    /// without one.
    var token: () async -> String?
    var session: URLSession = .shared

    private func request(_ route: String, timeout: TimeInterval = 140) async -> URLRequest {
        var r = URLRequest(url: Self.baseURL.appending(path: route), timeoutInterval: timeout)
        r.httpMethod = "POST"
        r.setValue(Self.publishableKey, forHTTPHeaderField: "apikey")
        r.setValue("Bearer \(Self.publishableKey)", forHTTPHeaderField: "Authorization")
        if let token = await token() {
            r.setValue(token, forHTTPHeaderField: "X-User-Token")
        }
        return r
    }

    /// The transcript of the audio at [file], with timed segments. A
    /// [question] spoken in the chat doesn't use up a transcription.
    func transcribe(
        file: URL,
        language: String?,
        duration: TimeInterval,
        question: Bool
    ) async throws -> (text: String, segments: [TranscriptSegment]) {
        var r = await request("transcribe")
        let boundary = "convora-\(UUID().uuidString)"
        r.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        let audio = try Data(contentsOf: file)
        var body = Data()
        func field(_ name: String, _ value: String) {
            body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n")
        }
        if let language { field("language", language) }
        field("durationSec", "\(Int(duration))")
        if question { field("purpose", "chat") }
        body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"audio\"; filename=\"\(file.lastPathComponent)\"\r\nContent-Type: audio/mp4\r\n\r\n")
        body.append(audio)
        body.append("\r\n--\(boundary)--\r\n")
        r.httpBody = body
        let json = try await send(r)
        let text = (json["text"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        var segments: [TranscriptSegment] = []
        if let raw = json["segments"],
           let data = try? JSONSerialization.data(withJSONObject: raw) {
            segments = (try? JSONDecoder().decode([TranscriptSegment].self, from: data)) ?? []
        }
        return (text, segments)
    }

    /// The summary of [transcript], in the person's summary style.
    func summarize(
        transcript: String,
        name: String?,
        recordedAt: Date,
        style: String,
        frames: [VideoStill] = []
    ) async throws -> AiSummary {
        var r = await request("summarize")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var payload: [String: Any] = [
            "transcript": transcript,
            "recordedAt": Self.chatDate(recordedAt),
            "style": style,
            "useCases": [String](),
        ]
        if let name { payload["name"] = name }
        if !frames.isEmpty { payload["frames"] = Self.framesJSON(frames) }
        r.httpBody = try JSONSerialization.data(withJSONObject: payload)
        let json = try await send(r)
        let data = try JSONSerialization.data(withJSONObject: json)
        return try JSONDecoder().decode(AiSummary.self, from: data)
    }

    /// Deletes the account's data on the server.
    func deleteAccount() async throws {
        var r = await request("account-delete", timeout: 30)
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = Data("{}".utf8)
        _ = try await send(r)
    }

    /// [transcript] rewritten for [target]: "roman_urdu", "urdu" or "english".
    func rewrite(transcript: String, target: String) async throws -> String {
        var r = await request("rewrite", timeout: 150)
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try JSONSerialization.data(withJSONObject: ["transcript": transcript, "target": target])
        let text = (try await send(r)["text"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw APIError.server(tr("errAiFailed")) }
        return text
    }

    /// Notes in [style] from [transcript].
    func makeNotes(transcript: String, style: NoteStyle, name: String?, recordedAt: Date, frames: [VideoStill] = []) async throws -> StyledNote {
        var r = await request("notes")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var payload: [String: Any] = [
            "transcript": transcript,
            "style": style.rawValue,
            "recordedAt": Self.chatDate(recordedAt),
        ]
        if let name { payload["name"] = name }
        if !frames.isEmpty { payload["frames"] = Self.framesJSON(frames) }
        r.httpBody = try JSONSerialization.data(withJSONObject: payload)
        let data = try JSONSerialization.data(withJSONObject: try await send(r))
        let note = try JSONDecoder().decode(StyledNote.self, from: data)
        guard !note.sections.isEmpty || !note.flashcards.isEmpty else {
            throw APIError.server(tr("errAiFailed"))
        }
        return note
    }

    /// Reports AI-made [text] ("chat", "summary" or "notes") for review.
    func report(kind: String, text: String, recordingId: String?) async throws {
        var r = await request("report", timeout: 30)
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var payload: [String: Any] = ["kind": kind, "text": String(text.prefix(4000))]
        if let recordingId { payload["recordingId"] = recordingId }
        r.httpBody = try JSONSerialization.data(withJSONObject: payload)
        _ = try await send(r)
    }

    /// The answer to the last message in [messages], piece by piece as the
    /// server writes it. [focused]: the chat is about one recording.
    func chat(messages: [ChatMessage], recordings: [Recording], focused: Bool, frames: [VideoStill] = []) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    var r = await request("chat", timeout: 90)
                    r.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    var payload: [String: Any] = [
                        // Date only, so the server's cached context lasts all day.
                        "today": String(Self.chatDate(Date()).prefix(14)),
                        "scope": focused ? "one" : "all",
                        "messages": messages.map { ["role": $0.role.rawValue, "content": $0.text] },
                        "recordings": Self.chatRecordings(recordings),
                    ]
                    if focused, !frames.isEmpty { payload["frames"] = Self.framesJSON(frames) }
                    r.httpBody = try JSONSerialization.data(withJSONObject: payload)
                    let (bytes, response): (URLSession.AsyncBytes, URLResponse)
                    do {
                        (bytes, response) = try await session.bytes(for: r)
                    } catch {
                        throw APIError.network
                    }
                    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                    guard (200..<300).contains(status) else {
                        var data = Data()
                        for try await byte in bytes { data.append(byte) }
                        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
                        throw Self.failure(json?["error"] as? [String: Any])
                    }
                    for try await line in bytes.lines {
                        switch try Self.chatEvent(line) {
                        case .piece(let text): continuation.yield(text)
                        case .done:
                            continuation.finish()
                            return
                        case nil: continue
                        }
                    }
                    // The connection closed before the answer finished.
                    throw APIError.network
                } catch let error as APIError {
                    continuation.finish(throwing: error)
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: APIError.network)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    enum ChatEvent: Equatable {
        case piece(String)
        case done
    }

    /// One line of the chat stream: `{"t": "…"}`, `{"done": true}` or
    /// `{"error": {…}}`.
    static func chatEvent(_ line: String) throws -> ChatEvent? {
        guard !line.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        guard let json = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any] else {
            throw APIError.server(tr("errAiFailed"))
        }
        if let error = json["error"] as? [String: Any] { throw failure(error) }
        if let piece = json["t"] as? String { return .piece(piece) }
        if json["done"] as? Bool == true { return .done }
        return nil
    }

    /// The most recording text sent with one question.
    static let chatBudget = 300_000

    /// [recordings], newest first, as the chat route takes them: transcripts
    /// while they fit in [budget] characters, then summaries only.
    static func chatRecordings(_ recordings: [Recording], budget: Int = chatBudget) -> [[String: Any]] {
        var used = 0
        var out: [[String: Any]] = []
        for r in recordings {
            let summary = r.summary?.plainText
            let transcript = r.transcript?.trimmingCharacters(in: .whitespacesAndNewlines)
            used += (summary?.count ?? 0) + r.name.count
            let withTranscript = transcript.map { !$0.isEmpty && used + $0.count <= budget } ?? false
            if withTranscript, let transcript { used += transcript.count }
            if used > budget { break }
            var item: [String: Any] = [
                "name": r.name,
                "date": chatDate(r.createdAt),
                "durationMin": (r.duration / 60 * 10).rounded() / 10,
            ]
            if let summary { item["summary"] = summary }
            if withTranscript, let transcript { item["transcript"] = transcript }
            out.append(item)
        }
        return out
    }

    /// A local date and time the model reads easily, e.g. "Tue 2026-12-09 18:40".
    /// Video stills as the server takes them: the second each was taken
    /// at, and the JPEG.
    static func framesJSON(_ frames: [VideoStill]) -> [[String: Any]] {
        frames.prefix(maxVideoFrames).map { ["atSec": $0.at, "data": $0.jpeg.base64EncodedString()] }
    }

    static func chatDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "EEE yyyy-MM-dd HH:mm"
        return f.string(from: date)
    }

    // MARK: Cloud backup (the `sync-*` routes, as the Android app's
    // `HttpCloudSync` in lib/features/library/cloud_sync.dart).

    private func postJSON(_ route: String, _ body: [String: Any], timeout: TimeInterval = 30) async throws -> [String: Any] {
        var r = await request(route, timeout: timeout)
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try await send(r)
    }

    /// What the cloud backup keeps on the person's plan: "none", "text" or
    /// "all".
    func backupLevel() async throws -> String {
        let json = try await postJSON("plan", [:], timeout: 20)
        if let level = (json["limits"] as? [String: Any])?["backup"] as? String,
           ["none", "text", "all"].contains(level) {
            return level
        }
        switch json["plan"] as? String {
        case "ultra": return "all"
        case "pro": return "text"
        default: return "none"
        }
    }

    func list() async throws -> [CloudItem] {
        let json = try await postJSON("sync-list", [:])
        guard let items = json["recordings"] as? [[String: Any]] else {
            throw APIError.server(tr("backupFailed"))
        }
        return items.compactMap { item in
            guard let id = item["id"] as? String,
                  let data = item["data"] as? [String: Any],
                  let json = try? JSONSerialization.data(withJSONObject: data) else { return nil }
            return CloudItem(id: id, json: json, hasAudio: item["hasAudio"] as? Bool == true)
        }
    }

    func put(id: String, json: Data, audio: URL?) async throws {
        var r = await request("sync-put", timeout: audio == nil ? 30 : 300)
        let boundary = "convora-\(UUID().uuidString)"
        r.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        var body = Data()
        func field(_ name: String, _ value: String) {
            body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n")
        }
        field("id", id)
        field("data", String(decoding: json, as: UTF8.self))
        if let audio {
            body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"audio\"; filename=\"\(audio.lastPathComponent)\"\r\nContent-Type: audio/mp4\r\n\r\n")
            body.append(try Data(contentsOf: audio))
            body.append("\r\n")
        }
        body.append("--\(boundary)--\r\n")
        r.httpBody = body
        _ = try await send(r)
    }

    func downloadAudio(id: String, to file: URL) async throws {
        guard let link = (try await postJSON("sync-audio", ["id": id]))["url"] as? String,
              let url = URL(string: link) else {
            throw APIError.server(tr("audioDownloadFailed"))
        }
        let (temp, response): (URL, URLResponse)
        do {
            (temp, response) = try await session.download(for: URLRequest(url: url, timeoutInterval: 300))
        } catch {
            throw APIError.network
        }
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw APIError.server(tr("audioDownloadFailed"))
        }
        try? FileManager.default.removeItem(at: file)
        try FileManager.default.moveItem(at: temp, to: file)
    }

    // MARK: Chat backup (the `chat-*` routes, as the Android app's
    // `HttpCloudSync.chatList` and friends).

    func chatList() async throws -> [CloudChat] {
        let json = try await postJSON("chat-list", [:])
        guard let items = json["chats"] as? [[String: Any]] else {
            throw APIError.server(tr("somethingWentWrong"))
        }
        return items.compactMap { item in
            guard let id = item["id"] as? String,
                  let at = (item["updatedAtMs"] as? NSNumber)?.int64Value else { return nil }
            let data = (item["data"] as? [String: Any]).map(ChatStore.data) ?? Data()
            return CloudChat(id: id, json: data, updatedAt: Date(ms: at), deleted: item["deleted"] as? Bool == true)
        }
    }

    func chatPut(_ chats: [CloudChat]) async throws -> Set<String> {
        let body: [[String: Any]] = chats.map { c in
            [
                "id": c.id,
                "data": (try? JSONSerialization.jsonObject(with: c.json)) ?? [String: Any](),
                "updatedAtMs": c.updatedAt.ms,
            ]
        }
        let json = try await postJSON("chat-put", ["chats": body])
        return Set((json["kept"] as? [Any] ?? []).compactMap { $0 as? String })
    }

    func chatDelete(ids: [String]) async throws {
        for start in stride(from: 0, to: ids.count, by: 1000) {
            _ = try await postJSON("chat-delete", ["ids": Array(ids[start..<min(start + 1000, ids.count)])])
        }
    }

    func delete(ids: [String]) async throws {
        // The server takes at most 1000 at a time.
        for start in stride(from: 0, to: ids.count, by: 1000) {
            _ = try await postJSON("sync-delete", ["ids": Array(ids[start..<min(start + 1000, ids.count)])])
        }
    }

    private func send(_ request: URLRequest) async throws -> [String: Any] {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw APIError.network
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        if (200..<300).contains(status) {
            guard let json else { throw APIError.server(tr("errAiFailed")) }
            return json
        }
        // 402: the plan doesn't include this (backup, or more AI).
        if status == 402 {
            throw APIError.planLimit((json?["error"] as? [String: Any])?["limit"] as? String)
        }
        throw Self.failure(json?["error"] as? [String: Any])
    }

    /// The server's `{"code", "message"}` error as an `APIError`.
    static func failure(_ error: [String: Any]?) -> APIError {
        let message = error?["message"] as? String
        switch error?["code"] as? String {
        case "signed_out": return .signedOut
        case "plan_limit": return .planLimit(error?["limit"] as? String)
        case "too_large": return .tooLarge(message)
        default: return .server(message ?? tr("errAiFailed"))
        }
    }
}

private extension Data {
    mutating func append(_ text: String) {
        append(Data(text.utf8))
    }
}
