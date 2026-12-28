import Foundation
import Testing
@testable import Convora

/// Remembers what it was told.
private final class FakeSender: UsageSending {
    var log: [String] = []
    var events: [UsageEvent] = []
    func start() { log.append("start") }
    func stop() { log.append("stop") }
    func send(_ event: UsageEvent) { events.append(event) }
}

private final class UsageAI: AIProcessing {
    var transcript = "We ship on Friday."
    var error: Error?

    func transcribe(file: URL, language: String?, duration: TimeInterval, question: Bool) async throws -> (text: String, segments: [TranscriptSegment]) {
        if let error { throw error }
        return (transcript, [])
    }

    func summarize(transcript: String, name: String?, recordedAt: Date, style: String, frames: [VideoStill]) async throws -> AiSummary {
        AiSummary(title: "Friday ship", overview: transcript)
    }

    func rewrite(transcript: String, target: String) async throws -> String { transcript }

    func makeNotes(transcript: String, style: NoteStyle, name: String?, recordedAt: Date, frames: [VideoStill]) async throws -> StyledNote {
        StyledNote(title: "", sections: [])
    }

    func report(kind: String, text: String, recordingId: String?) async throws {}

    func chat(messages: [ChatMessage], recordings: [Recording], focused: Bool, frames: [VideoStill]) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { $0.finish() }
    }
}

struct UsageDataTests {
    private func makeSettings() throws -> AppSettings {
        AppSettings(defaults: try #require(UserDefaults(suiteName: UUID().uuidString)))
    }

    @Test func nothingStartsOrIsSentBeforeAnAnswer() throws {
        let sender = FakeSender()
        let usage = UsageData(settings: try makeSettings(), sender: sender)
        #expect(usage.shouldAsk)
        usage.count(.appOpened)
        #expect(sender.log.isEmpty)
        #expect(sender.events.isEmpty)
    }

    @Test func aNoIsKeptAndSendsNothing() throws {
        let sender = FakeSender()
        let settings = try makeSettings()
        let usage = UsageData(settings: settings, sender: sender)
        usage.setSharing(false)
        usage.count(.appOpened)
        #expect(!usage.shouldAsk)
        #expect(settings.shareUsage == false)
        #expect(sender.log.isEmpty)
        #expect(sender.events.isEmpty)
    }

    @Test func aYesStartsOnceAndCountsUntilTurnedOff() throws {
        let sender = FakeSender()
        let usage = UsageData(settings: try makeSettings(), sender: sender)
        usage.setSharing(true)
        usage.setSharing(true)
        usage.count(.setupFinished)
        usage.setSharing(false)
        usage.count(.appOpened)
        #expect(sender.log == ["start", "stop"])
        #expect(sender.events == [.setupFinished])
    }

    @Test func theAnswerSurvivesARestart() throws {
        let name = UUID().uuidString
        let first = AppSettings(defaults: try #require(UserDefaults(suiteName: name)))
        #expect(first.shareUsage == nil)
        first.shareUsage = true
        let sender = FakeSender()
        let again = AppSettings(defaults: try #require(UserDefaults(suiteName: name)))
        let usage = UsageData(settings: again, sender: sender)
        #expect(!usage.shouldAsk)
        #expect(sender.log == ["start"])
    }

    @Test func buildsWithoutUsageDataNeverAsk() throws {
        let usage = UsageData(settings: try makeSettings(), sender: nil)
        #expect(!usage.shouldAsk)
        #expect(!usage.isSupported)
    }

    @Test func comingBackCountsAsOpeningOnlyAfterHalfAnHour() throws {
        let sender = FakeSender()
        var now = Date()
        let usage = UsageData(settings: try makeSettings(), sender: sender, now: { now })
        usage.setSharing(true)
        usage.left()
        now += 60
        usage.returned()
        #expect(sender.events.isEmpty)
        usage.left()
        now += 31 * 60
        usage.returned()
        usage.returned()
        #expect(sender.events == [.appOpened])
    }

    @Test func lengthsAreRanges() {
        #expect(UsageEvent.roughLength(59) == "under 1 min")
        #expect(UsageEvent.roughLength(60) == "1-5 min")
        #expect(UsageEvent.roughLength(14 * 60) == "5-15 min")
        #expect(UsageEvent.roughLength(29 * 60) == "15-30 min")
        #expect(UsageEvent.roughLength(59 * 60) == "30-60 min")
        #expect(UsageEvent.roughLength(60 * 60) == "over 60 min")
    }

    /// What a recording sends, from saving it to its transcript.
    private func eventsOfARecording(_ ai: UsageAI) async throws -> [UsageEvent] {
        let sender = FakeSender()
        let settings = try makeSettings()
        settings.shareUsage = true
        let usage = UsageData(settings: settings, sender: sender)
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let store = RecordingStore(folder: folder, ai: ai, settings: settings, usage: usage)
        let audio = store.newAudioURL()
        try Data("audio".utf8).write(to: audio)
        let r = store.add(audio: audio, duration: 400, marks: [])
        for _ in 0..<100 where store.byId(r.id)?.aiStatus.isProcessing == true {
            try? await Task.sleep(for: .milliseconds(20))
        }
        return sender.events
    }

    @Test func aRecordingCountsItsLengthAndTranscriptNotItsWords() async throws {
        let events = try await eventsOfARecording(UsageAI())
        #expect(events == [.recordingSaved(400, video: false), .transcriptDone])
        #expect(events.first?.details == ["length": .word("5-15 min"), "video": .flag(false)])
        #expect(!"\(events)".contains("Friday"))
    }

    @Test func failuresCountAsAFixedWord() async throws {
        let cases: [(Error, UsageFailure)] = [
            (APIError.network, .connection),
            (APIError.server("Something private"), .service),
            (APIError.planLimit("minutes"), .service),
            (CocoaError(.fileReadNoSuchFile), .other),
        ]
        for (error, reason) in cases {
            let ai = UsageAI()
            ai.error = error
            #expect(try await eventsOfARecording(ai).last == .transcriptFailed(reason))
        }
        let silent = UsageAI()
        silent.transcript = ""
        #expect(try await eventsOfARecording(silent).last == .transcriptFailed(.noSpeech))
    }

    @Test func questionsCountWithoutTheirText() throws {
        let sender = FakeSender()
        let settings = try makeSettings()
        settings.shareUsage = true
        let usage = UsageData(settings: settings, sender: sender)
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let store = RecordingStore(folder: folder, ai: UsageAI(), settings: settings, usage: usage)
        let chat = ChatStore(store: store)
        chat.send("What did Sara say?")
        chat.stop()
        chat.addUpload("Voice note")
        chat.send("And here?")
        chat.stop()
        #expect(sender.events == [.questionAsked(withFiles: false), .questionAsked(withFiles: true)])
    }
}
