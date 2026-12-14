import Foundation

/// What went wrong talking to Convora's server.
enum APIError: Error, Equatable {
    /// The sign-in expired; sign in again.
    case signedOut
    /// The plan's monthly allowance is used up.
    case planLimit
    /// The recording is too long or too big to send.
    case tooLarge(String?)
    /// No connection, or the server didn't answer in time.
    case network
    /// The server answered with an error.
    case server(String)

    @MainActor var message: String {
        switch self {
        case .signedOut: tr("authUnknown", ["detail": ""])
        case .planLimit: tr("limitTranscriptions")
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

    /// The transcript of the audio at [file], with timed segments.
    func transcribe(
        file: URL,
        language: String?,
        duration: TimeInterval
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
        style: String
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

    /// A local date and time the model reads easily, e.g. "Tue 2026-12-09 18:40".
    static func chatDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "EEE yyyy-MM-dd HH:mm"
        return f.string(from: date)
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
        let error = json?["error"] as? [String: Any]
        let message = error?["message"] as? String
        switch error?["code"] as? String {
        case "signed_out": throw APIError.signedOut
        case "plan_limit": throw APIError.planLimit
        case "too_large": throw APIError.tooLarge(message)
        default: throw APIError.server(message ?? tr("errAiFailed"))
        }
    }
}

private extension Data {
    mutating func append(_ text: String) {
        append(Data(text.utf8))
    }
}
