import Foundation
import Observation
import AVFoundation
import UniformTypeIdentifiers

/// The person's settings that stage 1 uses.
@Observable
final class AppSettings {
    private let defaults: UserDefaults

    var autoProcess: Bool { didSet { defaults.set(autoProcess, forKey: "autoProcess") } }
    /// "balanced", "brief", "detailed" or "actionFocused", as on Android.
    var summaryStyle: String { didSet { defaults.set(summaryStyle, forKey: "summaryStyle") } }
    /// An ISO 639-1 code, or nil to detect the language of each recording.
    var spokenLanguage: String? { didSet { defaults.set(spokenLanguage, forKey: "spokenLanguage") } }
    /// How transcripts are written: nil as spoken, or the server's rewrite
    /// target, "roman_urdu", "urdu" or "english".
    var transcriptScript: String? { didSet { defaults.set(transcriptScript, forKey: "transcriptScript") } }
    var consentShown: Bool { didSet { defaults.set(consentShown, forKey: "consentShown") } }
    var onboardingDone: Bool { didSet { defaults.set(onboardingDone, forKey: "onboardingDone") } }
    /// Dated to-dos remind before they're due, or at 9 AM on the day.
    var autoReminders: Bool { didSet { defaults.set(autoReminders, forKey: "autoReminders") } }
    /// 15, 30 or 60.
    var reminderLeadMinutes: Int { didSet { defaults.set(reminderLeadMinutes, forKey: "reminderLeadMinutes") } }
    var morningSummary: Bool { didSet { defaults.set(morningSummary, forKey: "morningSummary") } }
    /// Minutes past midnight.
    var morningSummaryMinutes: Int { didSet { defaults.set(morningSummaryMinutes, forKey: "morningSummaryMinutes") } }
    /// Ask for Face ID or the passcode when Convora opens.
    var appLock: Bool { didSet { defaults.set(appLock, forKey: "appLock") } }
    /// Record with iPhone's voice processing, which cuts background noise.
    /// Off by default: it suits one voice up close, not a lecture hall.
    var reduceRoomNoise: Bool { didSet { defaults.set(reduceRoomNoise, forKey: "reduceRoomNoise") } }

    /// Whether to share usage data; nil until the person was asked.
    var shareUsage: Bool? { didSet { defaults.set(shareUsage, forKey: "shareUsage") } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        shareUsage = defaults.object(forKey: "shareUsage") as? Bool
        autoProcess = defaults.object(forKey: "autoProcess") as? Bool ?? true
        summaryStyle = defaults.string(forKey: "summaryStyle") ?? "balanced"
        spokenLanguage = defaults.string(forKey: "spokenLanguage")
        transcriptScript = defaults.string(forKey: "transcriptScript")
        consentShown = defaults.bool(forKey: "consentShown")
        onboardingDone = defaults.bool(forKey: "onboardingDone")
        autoReminders = defaults.object(forKey: "autoReminders") as? Bool ?? true
        let lead = defaults.integer(forKey: "reminderLeadMinutes")
        reminderLeadMinutes = [15, 30, 60].contains(lead) ? lead : 30
        morningSummary = defaults.bool(forKey: "morningSummary")
        morningSummaryMinutes = defaults.object(forKey: "morningSummaryMinutes") as? Int ?? 8 * 60
        appLock = defaults.bool(forKey: "appLock")
        reduceRoomNoise = defaults.bool(forKey: "reduceRoomNoise")
    }

    static let summaryStyles = ["balanced", "brief", "detailed", "actionFocused"]

    /// The ways transcripts can be written: rewrite target and text key.
    static let transcriptScripts: [(target: String?, key: String)] = [
        (nil, "scriptAsSpoken"), ("roman_urdu", "scriptRomanUrdu"),
        ("urdu", "scriptUrdu"), ("english", "scriptEnglish"),
    ]

    /// The languages people can speak in recordings: code and own name.
    static let spokenLanguages: [(code: String, name: String)] = [
        ("en", "English"), ("ur", "اردو"), ("ar", "العربية"), ("hi", "हिन्दी"),
        ("bn", "বাংলা"), ("fa", "فارسی"), ("pa", "ਪੰਜਾਬੀ"), ("tr", "Türkçe"),
        ("id", "Bahasa Indonesia"), ("ms", "Bahasa Melayu"), ("es", "Español"),
        ("fr", "Français"), ("de", "Deutsch"), ("pt", "Português"), ("zh", "中文"),
    ]
}

/// How a recording's AI work is done. Swapped for a fake in tests.
protocol AIProcessing {
    func transcribe(file: URL, language: String?, duration: TimeInterval, question: Bool) async throws -> (text: String, segments: [TranscriptSegment])
    func summarize(transcript: String, name: String?, recordedAt: Date, style: String, frames: [VideoStill]) async throws -> AiSummary
    func rewrite(transcript: String, target: String) async throws -> String
    func makeNotes(transcript: String, style: NoteStyle, name: String?, recordedAt: Date, frames: [VideoStill]) async throws -> StyledNote
    func report(kind: String, text: String, recordingId: String?) async throws
    func chat(messages: [ChatMessage], recordings: [Recording], focused: Bool, frames: [VideoStill]) -> AsyncThrowingStream<String, Error>
}

extension ConvoraAPI: AIProcessing {}

/// The library: every recording, saved as JSON in Application Support with
/// its audio beside it, and the AI work on them.
@Observable
final class RecordingStore {
    private(set) var recordings: [Recording] = []

    /// The last recording deleted, for Undo.
    private(set) var lastDeleted: Recording?

    let folder: URL
    let ai: AIProcessing
    let video: VideoReading
    /// Counts what's done here; nil in tests that don't look.
    let usage: UsageData?
    private let settings: AppSettings

    init(folder: URL? = nil, ai: AIProcessing, settings: AppSettings, video: VideoReading = AVVideoReader(), usage: UsageData? = nil) {
        let base = folder ?? FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "Convora")
        self.folder = base
        self.ai = ai
        self.video = video
        self.usage = usage
        self.settings = settings
        try? FileManager.default.createDirectory(at: audioFolder, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: framesFolder, withIntermediateDirectories: true)
        load()
    }

    var audioFolder: URL { folder.appending(path: "audio") }
    /// Stills from imported videos.
    var framesFolder: URL { folder.appending(path: "frames") }

    /// [r]'s video stills that are still on this phone, for the AI.
    func stills(of r: Recording) -> [VideoStill] {
        r.frames.prefix(maxVideoFrames).compactMap { f in
            (try? Data(contentsOf: framesFolder.appending(path: f.file))).map { VideoStill(at: f.at, jpeg: $0) }
        }
    }

    private func deleteFiles(of r: Recording) {
        if let url = audioURL(r) { try? FileManager.default.removeItem(at: url) }
        for f in r.frames { try? FileManager.default.removeItem(at: framesFolder.appending(path: f.file)) }
    }
    private var indexFile: URL { folder.appending(path: "recordings.json") }

    /// Newest first.
    var sorted: [Recording] { recordings.sorted { $0.createdAtMs > $1.createdAtMs } }

    var folders: [String] {
        Array(Set(recordings.compactMap(\.folder))).sorted()
    }

    func byId(_ id: String) -> Recording? { recordings.first { $0.id == id } }

    /// To-dos from summaries not ticked off yet, for the badge on Record.
    var openTodoCount: Int {
        recordings.reduce(0) { total, r in
            total + (r.summary?.actionItems.filter { !$0.done }.count ?? 0)
        }
    }

    /// Where [recording]'s audio is on this phone.
    func audioURL(_ recording: Recording) -> URL? {
        guard let name = recording.filePath.map({ URL(fileURLWithPath: $0).lastPathComponent }) else {
            return nil
        }
        let url = audioFolder.appending(path: name)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// A new file for the recorder to write to.
    func newAudioURL() -> URL {
        audioFolder.appending(path: "\(UUID().uuidString).m4a")
    }

    /// Adds a finished recording and starts the AI when automatic
    /// processing is on.
    @discardableResult
    func add(audio: URL, duration: TimeInterval, marks: [TimeInterval], at date: Date = Date()) -> Recording {
        var r = Recording(
            id: UUID().uuidString,
            name: tr("defaultRecordingName", ["date": Self.nameDate(date)]),
            durationMs: Int(duration * 1000),
            createdAt: date,
            filePath: audio.lastPathComponent
        )
        r.marksMs = marks.map { Int($0 * 1000) }.sorted()
        recordings.append(r)
        save()
        usage?.count(.recordingSaved(duration, video: false))
        if settings.autoProcess { process(r.id) }
        return r
    }

    /// Whether [url] may be a video, by its type. MP4 files can hold sound
    /// alone; the importer looks inside before treating one as a video.
    static func maybeVideo(_ url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension.lowercased()) else { return false }
        return type.conforms(to: .movie) || type.conforms(to: .mpeg4Movie) || url.pathExtension.lowercased() == "mp4"
    }

    /// Adds an audio file or a video from Files or another app as a voice
    /// note, then transcribes and summarizes it.
    @discardableResult
    func importAudio(from source: URL, at date: Date = Date()) async throws -> Recording {
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        if Self.maybeVideo(source), let probe = await video.probe(source), probe.hasVideo {
            return try await importVideo(from: source, probe: probe, at: date)
        }
        let ext = source.pathExtension.isEmpty ? "m4a" : source.pathExtension.lowercased()
        let target = audioFolder.appending(path: "\(UUID().uuidString).\(ext)")
        try FileManager.default.copyItem(at: source, to: target)
        let duration: TimeInterval
        do {
            duration = try await AVURLAsset(url: target).load(.duration).seconds
        } catch {
            try? FileManager.default.removeItem(at: target)
            throw error
        }
        guard duration.isFinite, duration > 0 else {
            try? FileManager.default.removeItem(at: target)
            throw CocoaError(.fileReadCorruptFile)
        }
        let r = Recording(
            id: UUID().uuidString,
            name: tr("voiceNoteName", ["date": Self.nameDate(date)]),
            durationMs: Int(duration * 1000),
            createdAt: date,
            filePath: target.lastPathComponent
        )
        recordings.append(r)
        save()
        usage?.count(.recordingSaved(duration, video: false))
        process(r.id)
        return r
    }

    /// Adds the video at [source] as a recording: its sound, made small for
    /// the transcriber, and stills for the AI to see. The video itself
    /// isn't kept, which saves the phone's space.
    private func importVideo(from source: URL, probe: VideoProbe, at date: Date) async throws -> Recording {
        var audio: URL?
        if probe.hasAudio {
            let out = audioFolder.appending(path: "\(UUID().uuidString).m4a")
            do {
                try await video.audio(from: source, to: out)
            } catch {
                try? FileManager.default.removeItem(at: out)
                throw error
            }
            audio = out
        }
        var frames: [VideoFrame] = []
        for still in await video.stills(from: source, at: videoFrameTimes(probe.duration)) {
            let name = "\(UUID().uuidString).jpg"
            if (try? still.jpeg.write(to: framesFolder.appending(path: name), options: .atomic)) != nil {
                frames.append(VideoFrame(atMs: Int(still.at * 1000), file: name))
            }
        }
        guard audio != nil || !frames.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        var r = Recording(
            id: UUID().uuidString,
            name: tr("videoName", ["date": Self.nameDate(date)]),
            durationMs: Int(probe.duration * 1000),
            createdAt: date,
            filePath: audio?.lastPathComponent
        )
        r.video = true
        r.frames = frames
        // Without sound there's nothing to transcribe: the stills are what
        // the AI reads.
        if audio == nil { r.transcript = "" }
        recordings.append(r)
        save()
        usage?.count(.recordingSaved(probe.duration, video: true))
        process(r.id)
        return r
    }

    func update(_ id: String, _ change: (inout Recording) -> Void) {
        guard let i = recordings.firstIndex(where: { $0.id == id }) else { return }
        change(&recordings[i])
        save()
    }

    func rename(_ id: String, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        update(id) {
            $0.name = trimmed
            $0.named = true
        }
    }

    func toggleStar(_ id: String) { update(id) { $0.starred.toggle() } }

    func move(_ id: String, toFolder folder: String?) {
        update(id) { $0.folder = folder?.isEmpty == true ? nil : folder }
    }

    /// Removes [id] from the list; its audio goes when the next deletion
    /// replaces it, so Undo can bring it back.
    func delete(_ id: String) {
        guard let i = recordings.firstIndex(where: { $0.id == id }) else { return }
        if let previous = lastDeleted { deleteFiles(of: previous) }
        lastDeleted = recordings.remove(at: i)
        save()
    }

    /// Adds recordings as they are: a restored backup, or the demo's.
    func restore(_ items: [Recording]) {
        for r in items where byId(r.id) == nil {
            recordings.append(r)
        }
        save()
    }

    func undoDelete() {
        guard let r = lastDeleted else { return }
        recordings.append(r)
        lastDeleted = nil
        save()
    }

    /// Deletes everything on this phone, for "Delete account".
    func deleteAll() {
        recordings = []
        lastDeleted = nil
        try? FileManager.default.removeItem(at: audioFolder)
        try? FileManager.default.createDirectory(at: audioFolder, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: framesFolder)
        try? FileManager.default.createDirectory(at: framesFolder, withIntermediateDirectories: true)
        save()
    }

    /// Transcribes, then summarizes, [id]; notes failures on the recording.
    func process(_ id: String) {
        guard let r = byId(id), !r.aiStatus.isProcessing else { return }
        let url = audioURL(r)
        // A video without sound has stills but no audio: they're enough.
        guard url != nil || !r.frames.isEmpty else { return }
        update(id) {
            $0.aiStatus = .transcribing
            $0.aiError = nil
        }
        Task {
            do {
                var transcript = byId(id)?.transcript ?? ""
                if !r.hasTranscript, let url {
                    let result = try await ai.transcribe(
                        file: url,
                        language: settings.spokenLanguage,
                        duration: r.duration,
                        question: false
                    )
                    transcript = result.text
                    usage?.count(.transcriptDone)
                    update(id) {
                        $0.transcript = result.text
                        $0.segments = result.segments
                    }
                }
                // Converted once, keeping what was heard (Roman Urdu, Urdu
                // script or English, per Settings).
                if let target = settings.transcriptScript, !transcript.isEmpty,
                   byId(id)?.originalTranscript == nil {
                    update(id) { $0.aiStatus = .rewriting }
                    let rewritten = try await ai.rewrite(transcript: transcript, target: target)
                    update(id) {
                        $0.originalTranscript = transcript
                        $0.transcript = rewritten
                    }
                    transcript = rewritten
                }
                guard !transcript.isEmpty || !r.frames.isEmpty else {
                    update(id) {
                        $0.aiStatus = .failed
                        $0.aiError = tr("errTranscribeFailed")
                    }
                    usage?.count(.transcriptFailed(.noSpeech))
                    return
                }
                update(id) { $0.aiStatus = .summarizing }
                let summary = try await ai.summarize(
                    transcript: transcript,
                    name: r.named ? r.name : nil,
                    recordedAt: r.createdAt,
                    style: settings.summaryStyle,
                    frames: stills(of: r)
                )
                update(id) {
                    $0.summary = summary
                    $0.aiStatus = .done
                }
            } catch {
                let message = (error as? APIError)?.message ?? tr("errAiFailed")
                update(id) {
                    $0.aiStatus = .failed
                    $0.aiError = message
                }
                usage?.count(.transcriptFailed(Self.usageFailure(error)))
            }
        }
    }

    /// [error] as the fixed word usage data has for it: never its message.
    static func usageFailure(_ error: Error) -> UsageFailure {
        switch error as? APIError {
        case .network: .connection
        case nil: .other
        default: .service
        }
    }

    /// Ids of recordings being translated into English.
    private(set) var translating: Set<String> = []

    /// Translates the transcript of [id] into English and keeps it with
    /// the recording.
    func translate(_ id: String) async throws {
        guard let text = byId(id)?.transcript?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty, !translating.contains(id) else { return }
        translating.insert(id)
        defer { translating.remove(id) }
        let english = try await ai.rewrite(transcript: text, target: "english")
        // Unless it was transcribed again meanwhile.
        guard byId(id)?.transcript?.trimmingCharacters(in: .whitespacesAndNewlines) == text else { return }
        update(id) { $0.translation = english.trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    /// Ids of recordings whose notes are being written, with the style.
    private(set) var makingNotes: Set<String> = []

    /// Writes [style] notes for [id] and saves them on the recording.
    func makeNotes(_ id: String, style: NoteStyle) async throws {
        guard let r = byId(id) else { return }
        let transcript = r.transcript ?? ""
        guard !transcript.isEmpty || !r.frames.isEmpty else { return }
        let key = "\(id)/\(style.rawValue)"
        makingNotes.insert(key)
        defer { makingNotes.remove(key) }
        let note = try await ai.makeNotes(
            transcript: transcript,
            style: style,
            name: r.named ? r.name : nil,
            recordedAt: r.createdAt,
            frames: stills(of: r)
        )
        update(id) { $0.setNote(note, for: style) }
    }

    func isMakingNotes(_ id: String, _ style: NoteStyle) -> Bool {
        makingNotes.contains("\(id)/\(style.rawValue)")
    }

    /// Recordings the chat can read: transcribed or summarized, newest first.
    var chatReady: [Recording] {
        sorted.filter { !$0.aiStatus.isProcessing && ($0.hasTranscript || $0.summary != nil) }
    }

    /// Recordings whose name, summary or transcript has every word of [query].
    func search(_ query: String) -> [Recording] {
        let words = query.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return sorted }
        return sorted.filter { r in
            let text = [r.name, r.summary?.title ?? "", r.summary?.overview ?? "", r.transcript ?? "", r.translation ?? ""]
                .joined(separator: " ")
                .lowercased()
            return words.allSatisfy { text.contains($0) }
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: indexFile) else { return }
        recordings = (try? JSONDecoder().decode([Recording].self, from: data)) ?? []
        // Work cut short when the app was closed can be started again.
        for i in recordings.indices where recordings[i].aiStatus.isProcessing {
            recordings[i].aiStatus = .failed
        }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(recordings) else { return }
        try? data.write(to: indexFile, options: .atomic)
    }

    static func nameDate(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day().hour().minute()
            .locale(Localizer.shared.locale))
    }
}
