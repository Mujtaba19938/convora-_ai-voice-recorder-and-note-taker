import Foundation

/// Where a recording is in the AI's work. Same names as the Android app.
enum AiStatus: String, Codable, Sendable {
    case none, transcribing, rewriting, summarizing, done, failed

    var isProcessing: Bool {
        self == .transcribing || self == .rewriting || self == .summarizing
    }
}

/// One timed piece of the transcript: `{"s": ms, "e": ms, "t": text}`.
struct TranscriptSegment: Codable, Hashable, Sendable {
    var startMs: Int
    var endMs: Int
    var text: String

    enum CodingKeys: String, CodingKey {
        case startMs = "s", endMs = "e", text = "t"
    }
}

/// A to-do from a recording. `due` is "yyyy-MM-dd" or "yyyy-MM-ddTHH:mm",
/// as the Android app writes it.
struct ActionItem: Codable, Hashable, Sendable {
    var text: String
    var due: String?
    var done: Bool = false
    var remindAtMs: Int?
    var reminderOff: Bool = false
    var repeatRule: String?

    enum CodingKeys: String, CodingKey {
        case text, due, done, remindAtMs, reminderOff
        case repeatRule = "repeat"
    }

    init(text: String, due: String? = nil, done: Bool = false) {
        self.text = text
        self.due = due
        self.done = done
    }

    /// Reads a to-do object, or a bare string as older summaries have it.
    init(from decoder: Decoder) throws {
        if let single = try? decoder.singleValueContainer(), let text = try? single.decode(String.self) {
            self.init(text: text)
            return
        }
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            text: try c.decode(String.self, forKey: .text),
            due: try c.decodeIfPresent(String.self, forKey: .due),
            done: try c.decodeIfPresent(Bool.self, forKey: .done) ?? false
        )
        remindAtMs = try c.decodeIfPresent(Int.self, forKey: .remindAtMs)
        reminderOff = try c.decodeIfPresent(Bool.self, forKey: .reminderOff) ?? false
        repeatRule = try c.decodeIfPresent(String.self, forKey: .repeatRule)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(text, forKey: .text)
        try c.encode(due, forKey: .due)
        try c.encode(done, forKey: .done)
        try c.encode(remindAtMs, forKey: .remindAtMs)
        if reminderOff { try c.encode(true, forKey: .reminderOff) }
        if let repeatRule, repeatRule != "none" { try c.encode(repeatRule, forKey: .repeatRule) }
    }
}

/// The AI's summary of a recording. Written as `tasks`; `actionItems` is
/// read too, as older replies call it.
struct AiSummary: Codable, Hashable, Sendable {
    var title: String
    var overview: String
    var keyPoints: [String] = []
    var actionItems: [ActionItem] = []

    enum CodingKeys: String, CodingKey {
        case title, overview, keyPoints, tasks, actionItems
    }

    init(title: String, overview: String, keyPoints: [String] = [], actionItems: [ActionItem] = []) {
        self.title = title
        self.overview = overview
        self.keyPoints = keyPoints
        self.actionItems = actionItems
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        overview = try c.decodeIfPresent(String.self, forKey: .overview) ?? ""
        keyPoints = try c.decodeIfPresent([String].self, forKey: .keyPoints) ?? []
        actionItems = try c.decodeIfPresent([ActionItem].self, forKey: .tasks)
            ?? c.decodeIfPresent([ActionItem].self, forKey: .actionItems)
            ?? []
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(title, forKey: .title)
        try c.encode(overview, forKey: .overview)
        try c.encode(keyPoints, forKey: .keyPoints)
        try c.encode(actionItems, forKey: .tasks)
    }
}

/// Any JSON value, kept as it was read: for parts of a recording this app
/// doesn't show yet (styled notes, attachments), so saving never loses them.
enum JSONValue: Codable, Hashable, Sendable {
    case string(String), number(Double), bool(Bool), object([String: JSONValue]), array([JSONValue]), null

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let n = try? c.decode(Double.self) { self = .number(n) }
        else if let s = try? c.decode(String.self) { self = .string(s) }
        else if let a = try? c.decode([JSONValue].self) { self = .array(a) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let s): try c.encode(s)
        case .number(let n): try c.encode(n)
        case .bool(let b): try c.encode(b)
        case .object(let o): try c.encode(o)
        case .array(let a): try c.encode(a)
        case .null: try c.encodeNil()
        }
    }
}

/// A still taken from an imported video, as the Android app saves it: the
/// time into the video and the JPEG's name in the frames folder.
struct VideoFrame: Codable, Hashable, Sendable {
    var atMs: Int
    var file: String

    var at: TimeInterval { Double(atMs) / 1000 }
}

/// One recording, saved as the Android app's `Recording.toJson` writes it,
/// so cloud backups move between the two apps.
///
/// `filePath` holds only the audio file's name here: iOS moves the app's
/// folder between launches, so `RecordingStore` finds it by name.
struct Recording: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var durationMs: Int
    var createdAtMs: Int
    var filePath: String?
    var transcript: String?
    var originalTranscript: String?
    /// The transcript in English, when the person had an Urdu one
    /// translated.
    var translation: String?
    var summary: AiSummary?
    var aiStatus: AiStatus = .none
    var aiError: String?
    var audioInCloud: Bool = false
    var starred: Bool = false
    var named: Bool = false
    var folder: String?
    var segments: [TranscriptSegment] = []
    var marksMs: [Int] = []
    var notes: [String: JSONValue]?
    var attachments: [JSONValue]?
    /// Made from a video: its audio is the video's sound.
    var video: Bool = false
    /// Stills from the video, in time order; the AI sees them with the
    /// transcript. Kept on this phone only.
    var frames: [VideoFrame] = []

    enum CodingKeys: String, CodingKey {
        case id, name, durationMs, createdAtMs, filePath, transcript, originalTranscript, translation
        case summary, aiStatus, aiError, audioInCloud, starred, named, folder, segments
        case marksMs = "marks"
        case notes, attachments, video, frames
    }

    init(id: String, name: String, durationMs: Int, createdAt: Date, filePath: String? = nil) {
        self.id = id
        self.name = name
        self.durationMs = durationMs
        self.createdAtMs = Int(createdAt.timeIntervalSince1970 * 1000)
        self.filePath = filePath
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        durationMs = try c.decode(Int.self, forKey: .durationMs)
        createdAtMs = try c.decode(Int.self, forKey: .createdAtMs)
        filePath = try c.decodeIfPresent(String.self, forKey: .filePath)
        transcript = try c.decodeIfPresent(String.self, forKey: .transcript)
        originalTranscript = try c.decodeIfPresent(String.self, forKey: .originalTranscript)
        translation = try c.decodeIfPresent(String.self, forKey: .translation)
        summary = try c.decodeIfPresent(AiSummary.self, forKey: .summary)
        aiStatus = (try? c.decodeIfPresent(AiStatus.self, forKey: .aiStatus)) ?? AiStatus.none
        aiError = try c.decodeIfPresent(String.self, forKey: .aiError)
        audioInCloud = try c.decodeIfPresent(Bool.self, forKey: .audioInCloud) ?? false
        starred = try c.decodeIfPresent(Bool.self, forKey: .starred) ?? false
        named = try c.decodeIfPresent(Bool.self, forKey: .named) ?? false
        let folder = try c.decodeIfPresent(String.self, forKey: .folder)?
            .trimmingCharacters(in: .whitespaces)
        self.folder = folder?.isEmpty == true ? nil : folder
        segments = (try? c.decodeIfPresent([TranscriptSegment].self, forKey: .segments)) ?? []
        marksMs = ((try? c.decodeIfPresent([Int].self, forKey: .marksMs)) ?? [])
            .filter { $0 >= 0 }
            .sorted()
        notes = try c.decodeIfPresent([String: JSONValue].self, forKey: .notes)
        attachments = try c.decodeIfPresent([JSONValue].self, forKey: .attachments)
        video = (try? c.decodeIfPresent(Bool.self, forKey: .video)) ?? false
        frames = ((try? c.decodeIfPresent([VideoFrame].self, forKey: .frames)) ?? [])
            .filter { $0.atMs >= 0 && !$0.file.isEmpty }
            .sorted { $0.atMs < $1.atMs }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(durationMs, forKey: .durationMs)
        try c.encode(createdAtMs, forKey: .createdAtMs)
        try c.encode(filePath, forKey: .filePath)
        try c.encode(transcript, forKey: .transcript)
        try c.encode(originalTranscript, forKey: .originalTranscript)
        try c.encodeIfPresent(translation, forKey: .translation)
        try c.encode(summary, forKey: .summary)
        try c.encode(aiStatus, forKey: .aiStatus)
        try c.encode(aiError, forKey: .aiError)
        try c.encode(audioInCloud, forKey: .audioInCloud)
        if starred { try c.encode(true, forKey: .starred) }
        if named { try c.encode(true, forKey: .named) }
        try c.encodeIfPresent(folder, forKey: .folder)
        if !segments.isEmpty { try c.encode(segments, forKey: .segments) }
        if !marksMs.isEmpty { try c.encode(marksMs, forKey: .marksMs) }
        if let notes, !notes.isEmpty { try c.encode(notes, forKey: .notes) }
        if let attachments, !attachments.isEmpty { try c.encode(attachments, forKey: .attachments) }
        if video { try c.encode(true, forKey: .video) }
        if !frames.isEmpty { try c.encode(frames, forKey: .frames) }
    }

    var createdAt: Date { Date(timeIntervalSince1970: Double(createdAtMs) / 1000) }
    var duration: TimeInterval { Double(durationMs) / 1000 }

    /// The AI title once there is one and the person hasn't named it.
    var displayName: String {
        if !named, let title = summary?.title, !title.isEmpty { return title }
        return name
    }

    var hasTranscript: Bool { !(transcript ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

/// "12:05" or "1:02:05".
func clockText(_ seconds: TimeInterval) -> String {
    let total = max(0, Int(seconds.rounded(.down)))
    let h = total / 3600, m = (total % 3600) / 60, s = total % 60
    return h > 0
        ? String(format: "%d:%02d:%02d", h, m, s)
        : String(format: "%02d:%02d", m, s)
}
