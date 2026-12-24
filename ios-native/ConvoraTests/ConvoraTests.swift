import AVFoundation
import CoreVideo
import Foundation
import Testing
import UIKit
@testable import Convora

/// A recording exactly as the Android app's `Recording.toJson` writes it.
private let androidJSON = """
{"id":"r1","name":"Weekly sync","durationMs":61000,"createdAtMs":1765230000000,
 "filePath":"/data/user/0/com.convora.convora/app_flutter/recordings/r1.m4a",
 "transcript":"Ship the beta on Friday.","originalTranscript":null,
 "summary":{"title":"Beta launch","overview":"Ship Friday.","keyPoints":["Beta ships Friday"],
   "tasks":[{"text":"Write release notes","due":"2026-12-11T09:00","done":false,"remindAtMs":null,"repeat":"weekly"}]},
 "aiStatus":"done","aiError":null,"audioInCloud":false,"starred":true,"folder":"Work",
 "segments":[{"s":0,"e":2500,"t":"Ship the beta"}],"marks":[5000,1200],
 "notes":{"minutes":{"heading":"Minutes","text":"…","bullets":["a"]}},
 "attachments":[{"id":"a1","name":"board.jpg"}]}
"""

struct RecordingJSONTests {
    @Test func readsTheAndroidFormat() throws {
        let r = try JSONDecoder().decode(Recording.self, from: Data(androidJSON.utf8))
        #expect(r.name == "Weekly sync")
        #expect(r.durationMs == 61000)
        #expect(r.starred)
        #expect(!r.named)
        #expect(r.folder == "Work")
        #expect(r.aiStatus == .done)
        #expect(r.summary?.actionItems.first?.text == "Write release notes")
        #expect(r.summary?.actionItems.first?.repeatRule == "weekly")
        #expect(r.segments == [TranscriptSegment(startMs: 0, endMs: 2500, text: "Ship the beta")])
        #expect(r.marksMs == [1200, 5000])
        #expect(r.displayName == "Beta launch")
    }

    @Test func savingKeepsWhatThisAppDoesNotShowYet() throws {
        let r = try JSONDecoder().decode(Recording.self, from: Data(androidJSON.utf8))
        let again = try JSONDecoder().decode(Recording.self, from: JSONEncoder().encode(r))
        #expect(again == r)
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(r)) as? [String: Any]
        #expect(json?["notes"] != nil)
        #expect(json?["attachments"] != nil)
        #expect((json?["summary"] as? [String: Any])?["tasks"] != nil)
        #expect(json?["named"] == nil, "false flags are left out, as on Android")
    }

    @Test func oldSummariesWithPlainStringToDosStillRead() throws {
        let json = #"{"title":"T","overview":"O","actionItems":["Call Sara"]}"#
        let s = try JSONDecoder().decode(AiSummary.self, from: Data(json.utf8))
        #expect(s.actionItems == [ActionItem(text: "Call Sara")])
    }
}

struct LocalizerTests {
    let loc = Localizer(
        tables: [
            "en": [
                "hello": "Hello {name}",
                "count": "{count, plural, =0{no to-dos} =1{1 to-do} other{{count} to-dos}}",
            ],
            "ar": ["count": "{count, plural, zero{لا شيء} one{واحد} two{اثنان} few{{count} قليل} many{{count} كثير} other{{count}}}"],
        ],
        language: "en"
    )

    @Test func fillsPlaceholders() {
        #expect(loc.text("hello", ["name": "Sara"]) == "Hello Sara")
    }

    @Test func picksPluralForms() {
        #expect(loc.text("count", ["count": 0]) == "no to-dos")
        #expect(loc.text("count", ["count": 1]) == "1 to-do")
        #expect(loc.text("count", ["count": 5]) == "5 to-dos")
    }

    @Test func arabicPluralCategories() {
        #expect(ICUMessage.pluralCategory(2, language: "ar") == "two")
        #expect(ICUMessage.pluralCategory(5, language: "ar") == "few")
        #expect(ICUMessage.pluralCategory(15, language: "ar") == "many")
        #expect(ICUMessage.pluralCategory(100, language: "ar") == "other")
    }

    @Test func missingKeysFallBackToTheKey() {
        #expect(loc.text("nope") == "nope")
    }

    @Test func everyBundledTextIsPresentInAllThreeLanguages() throws {
        let bundle = Bundle(for: BundleMarker.self)
        var keys: [String: Set<String>] = [:]
        for lang in Localizer.supported {
            let url = try #require(
                Bundle.main.url(forResource: "strings_\(lang)", withExtension: "json")
                    ?? bundle.url(forResource: "strings_\(lang)", withExtension: "json")
            )
            let json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
            keys[lang] = Set(json.keys.filter { !$0.hasPrefix("@") })
        }
        #expect(keys["ur"] == keys["en"])
        #expect(keys["ar"] == keys["en"])
    }
}

private final class BundleMarker {}

/// AI answers given by the test.
private final class FakeAI: AIProcessing {
    var transcript = "We ship on Friday."
    var fail = false
    var calls: [String] = []

    func transcribe(file: URL, language: String?, duration: TimeInterval, question: Bool) async throws -> (text: String, segments: [TranscriptSegment]) {
        calls.append("transcribe \(language ?? "auto")")
        if fail { throw APIError.network }
        return (transcript, [TranscriptSegment(startMs: 0, endMs: 1000, text: transcript)])
    }

    /// The stills each summarize, notes and chat call was given.
    var framesSent: [[VideoStill]] = []

    func summarize(transcript: String, name: String?, recordedAt: Date, style: String, frames: [VideoStill]) async throws -> AiSummary {
        calls.append("summarize \(style)")
        framesSent.append(frames)
        return AiSummary(title: "Friday ship", overview: transcript)
    }

    func rewrite(transcript: String, target: String) async throws -> String {
        calls.append("rewrite \(target)")
        return "Hum Friday ko ship karenge."
    }

    func makeNotes(transcript: String, style: NoteStyle, name: String?, recordedAt: Date, frames: [VideoStill]) async throws -> StyledNote {
        calls.append("notes \(style.rawValue)")
        framesSent.append(frames)
        return StyledNote(title: "Minutes", sections: [NoteSection(heading: "Decisions", bullets: ["Ship Friday"])])
    }

    func report(kind: String, text: String, recordingId: String?) async throws {
        calls.append("report \(kind)")
    }

    var answer = ["Ship ", "on ", "Friday."]
    var chatFocused: Bool?
    func chat(messages: [ChatMessage], recordings: [Recording], focused: Bool, frames: [VideoStill]) -> AsyncThrowingStream<String, Error> {
        calls.append("chat \(recordings.count)")
        framesSent.append(frames)
        chatFocused = focused
        let pieces = answer
        let fail = fail
        return AsyncThrowingStream { continuation in
            if fail {
                continuation.finish(throwing: APIError.network)
                return
            }
            for p in pieces { continuation.yield(p) }
            continuation.finish()
        }
    }
}

struct RecordingStoreTests {
    private func makeStore(_ ai: FakeAI, autoProcess: Bool = true) throws -> (RecordingStore, URL) {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        let settings = AppSettings(defaults: defaults)
        settings.autoProcess = autoProcess
        settings.summaryStyle = "brief"
        let store = RecordingStore(folder: folder, ai: ai, settings: settings)
        let audio = store.newAudioURL()
        try Data("audio".utf8).write(to: audio)
        return (store, audio)
    }

    private func waitUntilDone(_ store: RecordingStore, _ id: String) async {
        for _ in 0..<100 where store.byId(id)?.aiStatus.isProcessing == true {
            try? await Task.sleep(for: .milliseconds(20))
        }
    }

    @Test func aNewRecordingIsTranscribedThenSummarized() async throws {
        let ai = FakeAI()
        let (store, audio) = try makeStore(ai)
        let r = store.add(audio: audio, duration: 12, marks: [3])
        await waitUntilDone(store, r.id)
        let saved = try #require(store.byId(r.id))
        #expect(saved.transcript == "We ship on Friday.")
        #expect(saved.summary?.title == "Friday ship")
        #expect(saved.aiStatus == .done)
        #expect(saved.marksMs == [3000])
        #expect(ai.calls == ["transcribe auto", "summarize brief"])
    }

    @Test func withAutoProcessOffNothingIsSent() throws {
        let ai = FakeAI()
        let (store, audio) = try makeStore(ai, autoProcess: false)
        _ = store.add(audio: audio, duration: 5, marks: [])
        #expect(ai.calls.isEmpty)
    }

    @Test func aFailureIsShownAndCanBeRetried() async throws {
        let ai = FakeAI()
        ai.fail = true
        let (store, audio) = try makeStore(ai)
        let r = store.add(audio: audio, duration: 5, marks: [])
        await waitUntilDone(store, r.id)
        #expect(store.byId(r.id)?.aiStatus == .failed)
        ai.fail = false
        store.process(r.id)
        await waitUntilDone(store, r.id)
        #expect(store.byId(r.id)?.aiStatus == .done)
    }

    @Test func deleteCanBeUndoneAndSurvivesARestart() throws {
        let ai = FakeAI()
        let (store, audio) = try makeStore(ai, autoProcess: false)
        let r = store.add(audio: audio, duration: 5, marks: [])
        store.delete(r.id)
        #expect(store.recordings.isEmpty)
        store.undoDelete()
        #expect(store.byId(r.id) != nil)
        store.rename(r.id, to: "  Standup  ")
        let reopened = RecordingStore(folder: store.folder, ai: ai, settings: AppSettings(defaults: UserDefaults(suiteName: UUID().uuidString)!))
        #expect(reopened.byId(r.id)?.displayName == "Standup")
    }

    @Test func searchMatchesEveryWord() throws {
        let (store, _) = try makeStore(FakeAI(), autoProcess: false)
        var a = Recording(id: "a", name: "Team sync", durationMs: 1000, createdAt: Date())
        a.transcript = "pricing page friday"
        let b = Recording(id: "b", name: "Lecture", durationMs: 1000, createdAt: Date())
        store.restore([a, b])
        #expect(store.search("sync friday").map(\.id) == ["a"])
        #expect(store.search("").count == 2)
    }
}

struct APITests {
    @Test func chatDateMatchesTheAndroidFormat() {
        var parts = DateComponents()
        parts.year = 2026; parts.month = 12; parts.day = 9; parts.hour = 18; parts.minute = 40
        let date = Calendar.current.date(from: parts)!
        #expect(ConvoraAPI.chatDate(date) == "Wed 2026-12-09 18:40")
    }

    @Test func firebaseErrorsReadInTheAppsWords() {
        #expect(AuthService.message(for: "EMAIL_EXISTS") == tr("authEmailInUse"))
        #expect(AuthService.message(for: "WEAK_PASSWORD : Password should be at least 6 characters") == tr("authWeakPassword"))
    }
}

struct Stage2Tests {
    private func makeStore(_ ai: FakeAI, script: String? = nil) throws -> (RecordingStore, URL, AppSettings) {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let settings = AppSettings(defaults: try #require(UserDefaults(suiteName: UUID().uuidString)))
        settings.transcriptScript = script
        let store = RecordingStore(folder: folder, ai: ai, settings: settings)
        let audio = store.newAudioURL()
        try Data("audio".utf8).write(to: audio)
        return (store, audio, settings)
    }

    private func waitUntilDone(_ store: RecordingStore, _ id: String) async {
        for _ in 0..<100 where store.byId(id)?.aiStatus.isProcessing == true {
            try? await Task.sleep(for: .milliseconds(20))
        }
    }

    @Test func readsTheChatStream() throws {
        #expect(try ConvoraAPI.chatEvent(#"{"t":"Hello"}"#) == .piece("Hello"))
        #expect(try ConvoraAPI.chatEvent(#"{"done":true}"#) == .done)
        #expect(try ConvoraAPI.chatEvent("   ") == nil)
        #expect(throws: APIError.planLimit("messages")) {
            try ConvoraAPI.chatEvent(#"{"error":{"code":"plan_limit","limit":"messages"}}"#)
        }
    }

    @Test func namesWhichPlanLimitRanOut() {
        #expect(ConvoraAPI.failure(["code": "plan_limit", "limit": "summaries"]) == .planLimit("summaries"))
        #expect(APIError.limitKey("summaries") == "limitSummaries")
        #expect(APIError.limitKey("rewrites") == "limitRewrites")
        #expect(APIError.limitKey("transcriptions") == "limitTranscriptions")
        #expect(APIError.limitKey("something-new") == "limitMessages")
        #expect(APIError.limitKey(nil) == "limitMessages")
    }

    @Test func chatContextKeepsTranscriptsWhileTheyFit() {
        var a = Recording(id: "a", name: "A", durationMs: 90_000, createdAt: Date())
        a.transcript = String(repeating: "x", count: 50)
        var b = Recording(id: "b", name: "B", durationMs: 60_000, createdAt: Date())
        b.transcript = String(repeating: "y", count: 50)
        b.summary = AiSummary(title: "T", overview: "O")
        let out = ConvoraAPI.chatRecordings([a, b], budget: 80)
        #expect(out.count == 2)
        #expect(out[0]["transcript"] != nil)
        #expect(out[1]["transcript"] == nil, "no room left: summary only")
        #expect(out[0]["durationMin"] as? Double == 1.5)
    }

    @Test func notesAreSavedOnTheRecordingAsAndroidSavesThem() async throws {
        let ai = FakeAI()
        let (store, _, _) = try makeStore(ai)
        var r = Recording(id: "r", name: "Sync", durationMs: 1000, createdAt: Date())
        r.transcript = "We ship Friday."
        store.restore([r])
        try await store.makeNotes("r", style: .minutes)
        let saved = try #require(store.byId("r"))
        #expect(saved.note(.minutes)?.sections.first?.bullets == ["Ship Friday"])
        #expect(saved.note(.study) == nil)
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(saved)) as? [String: Any]
        let notes = json?["notes"] as? [String: Any]
        #expect((notes?["minutes"] as? [String: Any])?["title"] as? String == "Minutes")
    }

    @Test func aChosenScriptConvertsTheTranscriptOnce() async throws {
        let ai = FakeAI()
        let (store, audio, _) = try makeStore(ai, script: "roman_urdu")
        let r = store.add(audio: audio, duration: 5, marks: [])
        await waitUntilDone(store, r.id)
        let saved = try #require(store.byId(r.id))
        #expect(saved.transcript == "Hum Friday ko ship karenge.")
        #expect(saved.originalTranscript == "We ship on Friday.")
        #expect(saved.wasRewritten)
        #expect(ai.calls == ["transcribe auto", "rewrite roman_urdu", "summarize balanced"])
    }

    @Test func theChatStreamsAnAnswerAboutOneRecording() async throws {
        let ai = FakeAI()
        let (store, _, _) = try makeStore(ai)
        var r = Recording(id: "r", name: "Sync", durationMs: 1000, createdAt: Date())
        r.transcript = "We ship Friday."
        store.restore([r])
        let chat = ChatStore(store: store)
        chat.focus(on: "r")
        chat.send("When do we ship?")
        for _ in 0..<50 where chat.streaming { try await Task.sleep(for: .milliseconds(10)) }
        #expect(chat.messages.map(\.text) == ["When do we ship?", "Ship on Friday."])
        #expect(ai.chatFocused == true)
        #expect(ai.calls == ["chat 1"])
    }

    @Test func aFailedAnswerCanBeAskedAgain() async throws {
        let ai = FakeAI()
        ai.fail = true
        let (store, _, _) = try makeStore(ai)
        var r = Recording(id: "r", name: "Sync", durationMs: 1000, createdAt: Date())
        r.transcript = "We ship Friday."
        store.restore([r])
        let chat = ChatStore(store: store)
        chat.send("Hi")
        for _ in 0..<50 where chat.streaming { try await Task.sleep(for: .milliseconds(10)) }
        #expect(chat.error != nil)
        #expect(chat.messages.count == 1)
        ai.fail = false
        chat.retry()
        for _ in 0..<50 where chat.streaming { try await Task.sleep(for: .milliseconds(10)) }
        #expect(chat.error == nil)
        #expect(chat.messages.last?.text == "Ship on Friday.")
    }
}

/// Notifications the test can read.
private final class FakeNotifier: Notifier {
    var planned: [TodoStore.Planned] = []
    func requestPermission() async -> Bool { true }
    func replaceAll(with planned: [TodoStore.Planned]) { self.planned = planned }
}

struct Stage3Tests {
    private let cal = Calendar.current

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    private func item(due: Date?, hasTime: Bool, repeats: RepeatRule = .none) -> ActionItem {
        var a = ActionItem(text: "Call Sara")
        a.setDue(due, hasTime: hasTime)
        a.repeats = repeats
        return a
    }

    @Test func dueDatesUseAndroidsFormat() {
        let a = item(due: date(2026, 12, 9, 15, 5), hasTime: true)
        #expect(a.due == "2026-12-09T15:05")
        #expect(a.dueHasTime)
        #expect(item(due: date(2026, 12, 9), hasTime: false).due == "2026-12-09")
        #expect(ActionItem.parseDue("2026-12-09")?.date == date(2026, 12, 9))
    }

    @Test func remindersFollowAndroidsRules() {
        let now = date(2026, 12, 9, 8)
        let lead: TimeInterval = 30 * 60
        // Timed: half an hour before.
        #expect(TodoRules.reminderTime(item(due: date(2026, 12, 9, 15), hasTime: true), lead: lead, auto: true, now: now) == date(2026, 12, 9, 14, 30))
        // Day only: 9 AM.
        #expect(TodoRules.reminderTime(item(due: date(2026, 12, 10), hasTime: false), lead: lead, auto: true, now: now) == date(2026, 12, 10, 9))
        // Due sooner than the lead: when it's due.
        #expect(TodoRules.reminderTime(item(due: date(2026, 12, 9, 8, 10), hasTime: true), lead: lead, auto: true, now: now) == date(2026, 12, 9, 8, 10))
        // Automatic reminders off: none, unless a time was picked.
        var picked = item(due: date(2026, 12, 9, 15), hasTime: true)
        #expect(TodoRules.reminderTime(picked, lead: lead, auto: false, now: now) == nil)
        picked.remindAt = date(2026, 12, 9, 12)
        #expect(TodoRules.reminderTime(picked, lead: lead, auto: false, now: now) == date(2026, 12, 9, 12))
        // Done: none.
        var done = item(due: date(2026, 12, 9, 15), hasTime: true)
        done.done = true
        #expect(TodoRules.reminderTime(done, lead: lead, auto: true, now: now) == nil)
    }

    @Test func weekdayRepeatsSkipTheWeekend() {
        // Friday 2026-12-11 → Monday 2026-12-14.
        let friday = item(due: date(2026, 12, 11, 9, 30), hasTime: true, repeats: .weekdays)
        #expect(TodoRules.advance(friday).dueDate == date(2026, 12, 14, 9, 30))
        // Seen on Sunday, the current occurrence is Monday's.
        #expect(TodoRules.current(friday, now: date(2026, 12, 13, 12)).dueDate == date(2026, 12, 14, 9, 30))
        #expect(TodoRules.falls(friday, on: date(2026, 12, 15), now: date(2026, 12, 11, 8)))
        #expect(!TodoRules.falls(friday, on: date(2026, 12, 12), now: date(2026, 12, 11, 8)))
    }

    private func makeTodos() throws -> (TodoStore, RecordingStore, FakeNotifier) {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let settings = AppSettings(defaults: try #require(UserDefaults(suiteName: UUID().uuidString)))
        settings.autoProcess = false
        let store = RecordingStore(folder: folder, ai: FakeAI(), settings: settings)
        let notifier = FakeNotifier()
        return (TodoStore(store: store, settings: settings, notifier: notifier), store, notifier)
    }

    @Test func todosComeFromRecordingsAndByHand() throws {
        let (todos, store, notifier) = try makeTodos()
        var r = Recording(id: "r", name: "Sync", durationMs: 1000, createdAt: Date())
        r.summary = AiSummary(title: "Sync", overview: "", actionItems: [ActionItem(text: "Send the build")])
        store.restore([r])
        let tomorrow = Date().addingTimeInterval(86_400)
        todos.add(text: "  Call the printer ", due: tomorrow, hasTime: true, repeats: .none)
        let entries = todos.entries()
        #expect(entries.map(\.item.text) == ["Send the build", "Call the printer"])
        #expect(entries[0].recordingName == "Sync")
        #expect(todos.openCount == 2)
        #expect(notifier.planned.map(\.title) == ["Call the printer"])

        todos.toggle(entries[0])
        #expect(store.byId("r")?.summary?.actionItems[0].done == true)
        #expect(todos.openCount == 1)
        todos.delete(todos.entries()[1])
        #expect(todos.manual.isEmpty)
        #expect(notifier.planned.isEmpty)
    }

    @Test func tickingARepeatingToDoMovesItOn() throws {
        let (todos, _, _) = try makeTodos()
        let due = Calendar.current.date(byAdding: .day, value: 1, to: Date())!
        todos.add(text: "Standup", due: due, hasTime: true, repeats: .daily)
        let before = try #require(todos.entries().first?.item.dueDate)
        todos.toggle(todos.entries()[0])
        let after = try #require(todos.entries().first)
        #expect(!after.item.done)
        #expect(after.item.dueDate == Calendar.current.date(byAdding: .day, value: 1, to: before))
    }

    @Test func theMorningSummaryListsTheDaysToDos() {
        let now = date(2026, 12, 9, 6)
        var a = ActionItem(text: "Standup")
        a.setDue(date(2026, 12, 9, 9, 30), hasTime: true)
        var b = ActionItem(text: "Buy milk")
        b.setDue(date(2026, 12, 9), hasTime: false)
        let entries = [
            TodoEntry(source: .manual(id: "a"), item: a, recordingName: nil),
            TodoEntry(source: .manual(id: "b"), item: b, recordingName: nil),
        ]
        let plan = TodoStore.plan(entries, now: now, lead: 1800, auto: true, morning: 8 * 60)
        let morning = try? #require(plan.first { $0.id.hasPrefix("morning~") })
        #expect(morning?.at == date(2026, 12, 9, 8))
        #expect(morning?.body.hasSuffix("Buy milk") == true)
        #expect(plan.filter { $0.id.hasPrefix("morning~") }.count == 1, "only days with something on")
        #expect(plan.map(\.at) == plan.map(\.at).sorted())
    }
}

// MARK: Stage 4: export, backup, app lock, import

/// An in-memory backup, like the Android app's `FakeCloudSync`.
private final class FakeCloud: CloudBackup {
    var level = "all"
    var items: [String: CloudItem] = [:]
    var uploadedAudio: [String] = []
    var deleted: [String] = []
    var offline = false

    func backupLevel() async throws -> String { level }

    func list() async throws -> [CloudItem] {
        if offline { throw APIError.network }
        return Array(items.values)
    }

    func put(id: String, json: Data, audio: URL?) async throws {
        if offline { throw APIError.network }
        if level == "none" { throw APIError.planLimit("backup") }
        if let audio { uploadedAudio.append(audio.lastPathComponent) }
        items[id] = CloudItem(id: id, json: json, hasAudio: audio != nil || items[id]?.hasAudio == true)
    }

    func downloadAudio(id: String, to file: URL) async throws {
        try Data("restored".utf8).write(to: file)
    }

    func delete(ids: [String]) async throws {
        deleted += ids
        for id in ids { items.removeValue(forKey: id) }
    }
}

/// A clock tests move by hand.
private final class TestClock {
    var now = Date(timeIntervalSince1970: 1_800_000_000)
}

private struct ScriptedAuth: DeviceAuth {
    var result: AuthResult
    func authenticate(reason: String) async -> AuthResult { result }
}

struct Stage4Tests {
    private func makeStore() throws -> (RecordingStore, AppSettings) {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let settings = AppSettings(defaults: try #require(UserDefaults(suiteName: UUID().uuidString)))
        settings.autoProcess = false
        return (RecordingStore(folder: folder, ai: FakeAI(), settings: settings), settings)
    }

    private func summarized(_ store: RecordingStore) throws -> Recording {
        let audio = store.newAudioURL()
        try Data("audio".utf8).write(to: audio)
        let r = store.add(audio: audio, duration: 61, marks: [], at: Date(timeIntervalSince1970: 1_765_230_000))
        store.update(r.id) {
            $0.transcript = "Ship the beta on Friday.\nThen the launch post."
            $0.summary = AiSummary(
                title: "Beta launch", overview: "Ship Friday.", keyPoints: ["Beta ships Friday"],
                actionItems: [ActionItem(text: "Write release notes", due: nil, done: true)]
            )
        }
        return try #require(store.byId(r.id))
    }

    @Test func exportsLayOutLikeAndroid() throws {
        let (store, _) = try makeStore()
        let r = try summarized(store)
        let doc = ExportDocument(r, content: .both, subtitle: "Dec 8 · 01:01")
        #expect(doc.title == "Beta launch")
        #expect(doc.blocks == [
            .heading("Summary"), .paragraph("Ship Friday."),
            .heading("Key points"), .bullet("Beta ships Friday"),
            .heading("To-dos"), .todo("Write release notes", done: true),
            .heading("Transcript"), .paragraph("Ship the beta on Friday."), .paragraph("Then the launch post."),
        ])
        #expect(ExportDocument(r, content: .summary, subtitle: "").blocks.first == .paragraph("Ship Friday."))
        #expect(Exporter.text(doc).contains("KEY POINTS\n• Beta ships Friday\n"))
        #expect(Exporter.text(doc).contains("☑ Write release notes"))
    }

    @Test func exportFilesAreValid() throws {
        let doc = ExportDocument(title: "سبق: Notes", subtitle: "today", blocks: [.paragraph("آج کی میٹنگ"), .bullet("one")])
        let docx = Exporter.docx(doc)
        #expect(docx.prefix(4) == Data([0x50, 0x4B, 0x03, 0x04]))
        #expect(String(decoding: docx, as: UTF8.self).contains("<w:bidi/>"))
        let pdf = Exporter.pdf(doc)
        #expect(String(decoding: pdf.prefix(5), as: UTF8.self) == "%PDF-")
        #expect(Zip.crc32(Data("hello".utf8)) == 0x3610A686)
        #expect(Exporter.isRightToLeft("  2026 آج"))
        #expect(!Exporter.isRightToLeft("Meeting آج"))
        #expect(Exporter.fileName("a/b: c?   d", .word) == "a b c d.docx")
        #expect(Exporter.fileName("  ", .pdf) == "Convora.pdf")
        // Samples to look at, in the simulator's temporary folder.
        do {
            let folder = FileManager.default.temporaryDirectory.appending(path: "convora-export-samples").path
            try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
            let (store, _) = try makeStore()
            var sample = ExportDocument(try summarized(store), content: .both, subtitle: "December 8, 2025 at 3:40 PM · 01:01")
            sample.blocks += [.heading("اردو"), .paragraph("ہم جمعہ کو بیٹا جاری کریں گے، پھر لانچ کی پوسٹ۔"), .todo("ریلیز نوٹس لکھیں", done: false)]
            for format in ExportFormat.allCases {
                try Exporter.data(sample, format).write(to: URL(fileURLWithPath: folder).appending(path: "sample.\(format.fileExtension)"))
            }
        }
    }

    @Test func backupSendsChangesAndAudioOnce() async throws {
        let (store, _) = try makeStore()
        let cloud = FakeCloud()
        let backup = BackupStore(store: store, cloud: cloud)
        let r = try summarized(store)
        await backup.signedIn(as: "u1")
        #expect(backup.status == .synced)
        #expect(cloud.items[r.id] != nil)
        #expect(cloud.uploadedAudio.count == 1)
        #expect(store.byId(r.id)?.audioInCloud == true)
        // The backup has no phone-only fields.
        let json = try #require(JSONSerialization.jsonObject(with: cloud.items[r.id]!.json) as? [String: Any])
        #expect(json["filePath"] == nil && json["id"] == nil && json["audioInCloud"] == nil)
        #expect(json["name"] as? String == r.name)
        // A rename goes up again, without the audio.
        store.rename(r.id, to: "Launch")
        await backup.sync()
        #expect(cloud.uploadedAudio.count == 1)
        let renamed = try #require(BackupStore.recording(from: cloud.items[r.id]!))
        #expect(renamed.name == "Launch")
        // Nothing changed: nothing is sent.
        cloud.items.removeAll()
        await backup.sync()
        #expect(cloud.items.isEmpty)
    }

    @Test func deletingHereDeletesFromTheBackup() async throws {
        let (store, _) = try makeStore()
        let cloud = FakeCloud()
        let backup = BackupStore(store: store, cloud: cloud)
        let a = try summarized(store)
        let b = try summarized(store)
        await backup.signedIn(as: "u1")
        store.delete(a.id)
        await backup.sync()
        // Undo can still bring it back.
        #expect(cloud.deleted.isEmpty)
        store.delete(b.id)
        await backup.sync()
        #expect(cloud.deleted == [a.id])
        #expect(cloud.items.keys.sorted() == [b.id])
    }

    @Test func aNewPhoneRestoresTheBackup() async throws {
        let (first, _) = try makeStore()
        let cloud = FakeCloud()
        let r = try summarized(first)
        await BackupStore(store: first, cloud: cloud).signedIn(as: "u1")

        let (second, _) = try makeStore()
        let backup = BackupStore(store: second, cloud: cloud)
        await backup.signedIn(as: "u1")
        let restored = try #require(second.byId(r.id))
        #expect(restored.summary?.title == "Beta launch")
        #expect(restored.audioInCloud)
        #expect(second.audioURL(restored) == nil)
        // The audio comes down when it's played.
        let url = try #require(try await backup.ensureAudio(r.id))
        #expect(try String(contentsOf: url, encoding: .utf8) == "restored")
        // Restored, it isn't sent back.
        #expect(cloud.uploadedAudio.count == 1)
    }

    @Test func anotherAccountsRecordingsLeaveThePhone() async throws {
        let (store, _) = try makeStore()
        let cloud = FakeCloud()
        let backup = BackupStore(store: store, cloud: cloud)
        _ = try summarized(store)
        await backup.signedIn(as: "u1")
        // The second account's backup is its own, and empty.
        cloud.items = [:]
        await backup.signedIn(as: "u2")
        #expect(store.recordings.isEmpty)
    }

    @Test func aPlanWithoutBackupSaysSo() async throws {
        let (store, _) = try makeStore()
        let cloud = FakeCloud()
        cloud.level = "none"
        let backup = BackupStore(store: store, cloud: cloud)
        _ = try summarized(store)
        await backup.signedIn(as: "u1")
        #expect(backup.status == .notInPlan)
        #expect(cloud.items.isEmpty)

        cloud.level = "text"
        let (other, _) = try makeStore()
        let textOnly = BackupStore(store: other, cloud: cloud)
        _ = try summarized(other)
        await textOnly.signedIn(as: "u1")
        #expect(textOnly.status == .synced)
        #expect(cloud.uploadedAudio.isEmpty)
    }

    @Test func theLockComesBackAfterThirtySeconds() async throws {
        let (_, settings) = try makeStore()
        settings.appLock = true
        let clock = TestClock()
        let lock = AppLock(settings: settings, auth: ScriptedAuth(result: .success), now: { clock.now })
        #expect(lock.locked)
        await lock.unlock()
        #expect(!lock.locked)
        lock.left()
        clock.now += 10
        lock.returned(recording: false)
        #expect(!lock.locked)
        lock.left()
        clock.now += 31
        lock.returned(recording: true)
        #expect(!lock.locked)
        lock.left()
        clock.now += 31
        lock.returned(recording: false)
        #expect(lock.locked)
    }

    @Test func theLockTurnsOnOnlyWhenThePhoneCanAsk() async throws {
        let (_, settings) = try makeStore()
        await AppLock(settings: settings, auth: ScriptedAuth(result: .unavailable)).setEnabled(true)
        #expect(!settings.appLock)
        await AppLock(settings: settings, auth: ScriptedAuth(result: .success)).setEnabled(true)
        #expect(settings.appLock)
        // With no passcode left, a locked app still opens.
        let lock = AppLock(settings: settings, auth: ScriptedAuth(result: .unavailable))
        await lock.unlock()
        #expect(!lock.locked)
    }

    @Test func anAudioFileBecomesAVoiceNote() async throws {
        let (store, _) = try makeStore()
        // Half a second of silence as a WAV file.
        let samples = 8000
        var wav = Data()
        func le32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { wav.append(contentsOf: $0) } }
        func le16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { wav.append(contentsOf: $0) } }
        wav.append(Data("RIFF".utf8)); le32(UInt32(36 + samples * 2)); wav.append(Data("WAVEfmt ".utf8))
        le32(16); le16(1); le16(1); le32(16000); le32(32000); le16(2); le16(16)
        wav.append(Data("data".utf8)); le32(UInt32(samples * 2)); wav.append(Data(count: samples * 2))
        let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).wav")
        try wav.write(to: file)
        let r = try await store.importAudio(from: file)
        #expect(abs(r.duration - 0.5) < 0.05)
        #expect(r.filePath?.hasSuffix(".wav") == true)
        #expect(store.audioURL(r) != nil)
        #expect(r.name.hasPrefix("Voice note"))

        let bad = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).m4a")
        try Data("not audio".utf8).write(to: bad)
        await #expect(throws: (any Error).self) { try await store.importAudio(from: bad) }
        #expect(store.recordings.count == 1)
    }

    @Test func theWidgetListsDatedToDosFirst() throws {
        let soon = TodoEntry(source: .manual(id: "a"), item: ActionItem(text: "Soon", due: "2026-12-15", done: false), recordingName: nil)
        let undated = TodoEntry(source: .manual(id: "b"), item: ActionItem(text: "Whenever", due: nil, done: false), recordingName: nil)
        let done = TodoEntry(source: .manual(id: "c"), item: ActionItem(text: "Done", due: nil, done: true), recordingName: nil)
        let snapshot = TodoStore.widgetSnapshot([undated, done, soon])
        #expect(snapshot.next == ["Soon", "Whenever"])
        #expect(snapshot.openTodos == 2)
        #expect(snapshot.countText == "2 open to-dos")
    }
}

// MARK: Videos


private final class FakeVideo: VideoReading {
    var result: VideoProbe? = VideoProbe(duration: 300, hasVideo: true, hasAudio: true)
    var audioFails = false
    var audioOuts: [URL] = []

    func probe(_ url: URL) async -> VideoProbe? { result }

    func audio(from url: URL, to out: URL) async throws {
        audioOuts.append(out)
        if audioFails { throw CocoaError(.fileReadCorruptFile) }
        try Data("sound".utf8).write(to: out)
    }

    func stills(from url: URL, at times: [TimeInterval]) async -> [VideoStill] {
        times.map { VideoStill(at: $0, jpeg: Data([0xFF, 0xD8, UInt8(Int($0) % 256)])) }
    }
}

struct VideoTests {
    private func makeStore(_ video: VideoReading, ai: FakeAI = FakeAI()) throws -> RecordingStore {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let settings = AppSettings(defaults: try #require(UserDefaults(suiteName: UUID().uuidString)))
        settings.autoProcess = false
        return RecordingStore(folder: folder, ai: ai, settings: settings, video: video)
    }

    private func waitUntilDone(_ store: RecordingStore, _ id: String) async {
        for _ in 0..<100 where store.byId(id)?.aiStatus != .done && store.byId(id)?.aiStatus != .failed {
            try? await Task.sleep(for: .milliseconds(20))
        }
    }

    private func file(_ ext: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).\(ext)")
        try Data("video".utf8).write(to: url)
        return url
    }

    @Test func stillsFollowAndroidsRule() {
        #expect(videoFrameTimes(0).isEmpty)
        #expect(videoFrameTimes(40) == [5, 15, 25, 35])
        #expect(videoFrameTimes(9 * 60).count == 9)
        let hour = videoFrameTimes(3600)
        #expect(hour.count == 12)
        #expect(hour.first == 150)
        #expect(RecordingStore.maybeVideo(URL(fileURLWithPath: "/a/b.MOV")))
        #expect(RecordingStore.maybeVideo(URL(fileURLWithPath: "/a/b.mp4")))
        #expect(!RecordingStore.maybeVideo(URL(fileURLWithPath: "/a/b.m4a")))
    }

    @Test func aVideoKeepsItsSoundAndStillsAndTheAISeesThem() async throws {
        let ai = FakeAI()
        let video = FakeVideo()
        let store = try makeStore(video, ai: ai)
        let r = try await store.importAudio(from: try file("mov"))
        await waitUntilDone(store, r.id)
        let saved = try #require(store.byId(r.id))
        #expect(saved.video)
        #expect(saved.name.hasPrefix("Video"))
        #expect(saved.duration == 300)
        #expect(saved.frames.map(\.at) == videoFrameTimes(300))
        #expect(store.audioURL(saved)?.lastPathComponent == video.audioOuts.first?.lastPathComponent)
        #expect(ai.calls == ["transcribe auto", "summarize balanced"])
        #expect(ai.framesSent.first?.map(\.at) == videoFrameTimes(300))
        #expect(saved.aiStatus == .done)

        // Notes and a chat about it get the stills too.
        try await store.makeNotes(r.id, style: .lecture)
        #expect(ai.framesSent.last?.count == 5)
        let chat = ChatStore(store: store)
        chat.focus(on: r.id)
        chat.send("What was on the slides?")
        for _ in 0..<50 where chat.streaming { try? await Task.sleep(for: .milliseconds(20)) }
        #expect(ai.framesSent.last?.count == 5)

        // They stay on this phone: the backup leaves them out.
        let cloud = try #require(JSONSerialization.jsonObject(with: BackupStore.cloudJSON(saved)) as? [String: Any])
        #expect(cloud["frames"] == nil)
        #expect(cloud["video"] as? Bool == true)
        // Saved and read back.
        let again = try JSONDecoder().decode(Recording.self, from: JSONEncoder().encode(saved))
        #expect(again.frames == saved.frames)

        // Deleting it (past Undo) deletes the stills.
        let jpeg = store.framesFolder.appending(path: saved.frames[0].file)
        #expect(FileManager.default.fileExists(atPath: jpeg.path))
        store.delete(r.id)
        let other = try await store.importAudio(from: try file("mov"))
        store.delete(other.id)
        #expect(!FileManager.default.fileExists(atPath: jpeg.path))
    }

    @Test func aSilentVideoIsSummarizedFromItsStills() async throws {
        let ai = FakeAI()
        let video = FakeVideo()
        video.result = VideoProbe(duration: 30, hasVideo: true, hasAudio: false)
        let store = try makeStore(video, ai: ai)
        let r = try await store.importAudio(from: try file("mp4"))
        await waitUntilDone(store, r.id)
        let saved = try #require(store.byId(r.id))
        #expect(saved.filePath == nil)
        #expect(video.audioOuts.isEmpty)
        #expect(ai.calls == ["summarize balanced"])
        #expect(ai.framesSent.first?.count == 4)
        #expect(saved.aiStatus == .done)
    }

    @Test func anMP4WithoutPictureIsAudio() async throws {
        let video = FakeVideo()
        video.result = VideoProbe(duration: 1, hasVideo: false, hasAudio: true)
        let store = try makeStore(video)
        // Not real audio, so the import fails as an audio file does, and
        // never goes down the video path.
        await #expect(throws: (any Error).self) { try await store.importAudio(from: try file("mp4")) }
        #expect(video.audioOuts.isEmpty)
    }

    @Test func whenTheSoundCantBeTakenNothingIsAdded() async throws {
        let video = FakeVideo()
        video.audioFails = true
        let store = try makeStore(video)
        await #expect(throws: (any Error).self) { try await store.importAudio(from: try file("mov")) }
        #expect(store.recordings.isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: store.audioFolder.path).isEmpty)
    }

    @Test func stillsAreSentAsTheServerExpects() throws {
        let json = ConvoraAPI.framesJSON([VideoStill(at: 65.5, jpeg: Data("jpg".utf8))])
        #expect(json.count == 1)
        #expect(json[0]["atSec"] as? Double == 65.5)
        #expect(json[0]["data"] as? String == Data("jpg".utf8).base64EncodedString())
    }

    // The real decoders, on files made here.

    @Test func realStillsComeFromARealVideo() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).mov")
        try await Self.writeVideo(to: url, seconds: 3)
        let reader = AVVideoReader()
        let probe = try #require(await reader.probe(url))
        #expect(probe.hasVideo)
        #expect(!probe.hasAudio)
        #expect(abs(probe.duration - 3) < 0.2)
        let stills = await reader.stills(from: url, at: [0.5, 2.5])
        #expect(stills.count == 2)
        #expect(stills.allSatisfy { UIImage(data: $0.jpeg) != nil })
    }

    @Test func realSoundBecomesASmallMonoM4A() async throws {
        // Two seconds of a stereo tone as a WAV file.
        let rate = 44_100, seconds = 2
        var wav = Data()
        func le32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { wav.append(contentsOf: $0) } }
        func le16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { wav.append(contentsOf: $0) } }
        let samples = rate * seconds
        wav.append(Data("RIFF".utf8)); le32(UInt32(36 + samples * 4)); wav.append(Data("WAVEfmt ".utf8))
        le32(16); le16(1); le16(2); le32(UInt32(rate)); le32(UInt32(rate * 4)); le16(4); le16(16)
        wav.append(Data("data".utf8)); le32(UInt32(samples * 4))
        for n in 0..<samples {
            let v = Int16(sin(Double(n) * 2 * .pi * 440 / Double(rate)) * 8000)
            le16(UInt16(bitPattern: v)); le16(UInt16(bitPattern: v))
        }
        let source = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).wav")
        try wav.write(to: source)
        let out = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).m4a")
        try await AVVideoReader().audio(from: source, to: out)
        let asset = AVURLAsset(url: out)
        let duration = try await asset.load(.duration).seconds
        #expect(abs(duration - Double(seconds)) < 0.2)
        let track = try #require(try await asset.loadTracks(withMediaType: .audio).first)
        let format = try #require(try await track.load(.formatDescriptions).first)
        let basic = try #require(CMAudioFormatDescriptionGetStreamBasicDescription(format)?.pointee)
        #expect(basic.mChannelsPerFrame == 1)
        #expect(basic.mFormatID == kAudioFormatMPEG4AAC)
        // 48 kbps: two seconds is about 12 KB, far under the WAV's 350 KB.
        let size = try FileManager.default.attributesOfItem(atPath: out.path)[.size] as? Int ?? 0
        #expect(size > 0 && size < 40_000)
    }

    /// A short H.264 movie, a different grey each second, with no sound.
    static func writeVideo(to url: URL, seconds: Int) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 64, AVVideoHeightKey: 64,
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: 64, kCVPixelBufferHeightKey as String: 64,
        ])
        writer.add(input)
        #expect(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        let fps = 10
        for frame in 0..<(seconds * fps) {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, 64, 64, kCVPixelFormatType_32BGRA, nil, &buffer)
            let pixels = try #require(buffer)
            CVPixelBufferLockBaseAddress(pixels, [])
            memset(CVPixelBufferGetBaseAddress(pixels), Int32(40 + 60 * (frame / fps)), CVPixelBufferGetDataSize(pixels))
            CVPixelBufferUnlockBaseAddress(pixels, [])
            adaptor.append(pixels, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: CMTimeScale(fps)))
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: CMTimeValue(seconds), timescale: 1))
        await writer.finishWriting()
        #expect(writer.status == .completed)
    }
}

/// The chat backup, held in memory: newest-wins, with deleted markers, as
/// the server's `chat-*` routes.
private final class FakeChatCloud: ChatCloud {
    var chats: [String: CloudChat] = [:]
    var offline = false
    var puts = 0

    func chatList() async throws -> [CloudChat] {
        if offline { throw APIError.network }
        return Array(chats.values)
    }

    func chatPut(_ list: [CloudChat]) async throws -> Set<String> {
        if offline { throw APIError.network }
        puts += 1
        var kept = Set<String>()
        for c in list {
            if let there = chats[c.id], there.updatedAt.ms >= c.updatedAt.ms {
                kept.insert(c.id)
                continue
            }
            chats[c.id] = c
        }
        return kept
    }

    func chatDelete(ids: [String]) async throws {
        if offline { throw APIError.network }
        for id in ids { chats[id] = CloudChat(id: id, updatedAt: .nowMs, deleted: true) }
    }
}

struct ChatHistoryTests {
    private func makeStore() throws -> RecordingStore {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let settings = AppSettings(defaults: try #require(UserDefaults(suiteName: UUID().uuidString)))
        settings.autoProcess = false
        return RecordingStore(folder: folder, ai: FakeAI(), settings: settings)
    }

    private func thread(_ id: String, minute: Int = 0, _ q: String = "Key notes?", pinned: Bool = false) -> ChatThread {
        let at = Date(ms: 1_765_184_400_000 + Int64(minute) * 60_000)
        return ChatThread(id: id, createdAt: at, updatedAt: at,
                          messages: [ChatMessage(role: .user, text: q, at: at)], pinned: pinned)
    }

    /// A chat exactly as the Android app's `ChatThread.toJson` writes it.
    private let androidChat = """
    {"id":"c1","createdAtMs":1765184400000,"updatedAtMs":1765184460000,"title":"Launch",
     "pinned":true,"editedAtMs":1765184470000,"scopeId":"r1",
     "messages":[{"role":"user","text":"","atMs":1765184400000,"files":["Video · Dec 8"]},
                 {"role":"user","text":"What's on the slides?","atMs":1765184410000},
                 {"role":"assistant","text":"The roadmap.","atMs":1765184460000}]}
    """

    @Test func readsAndWritesTheAndroidFormat() throws {
        let json = try JSONSerialization.jsonObject(with: Data(androidChat.utf8))
        let t = try #require(ChatThread(json: json))
        #expect(t.title == "Launch")
        #expect(t.pinned)
        #expect(t.scopeId == "r1")
        #expect(t.messages.first?.isUpload == true)
        #expect(t.changedAt.ms == 1_765_184_470_000)
        let again = try #require(ChatThread(json: t.json))
        #expect(again == t)
        #expect(NSDictionary(dictionary: t.json) == NSDictionary(dictionary: try #require(json as? [String: Any])))
    }

    @Test func isNamedAfterTheFirstQuestion() {
        var t = thread("t", "  Key   notes please ")
        #expect(t.title == "Key notes please")
        t.messages = [ChatMessage(role: .user, text: String(repeating: "What did we decide ", count: 6))]
        #expect(t.title?.count == 60)
        #expect(t.title?.hasSuffix("…") == true)
        t.messages = [ChatMessage(role: .user, text: "", files: ["Video · Dec 8"])]
        #expect(t.title == "Video · Dec 8")
        t.messages = []
        #expect(t.title == nil)
        #expect(thread("t", "The beta ships Friday").matches("friday BETA"))
        #expect(!thread("t", "The beta ships Friday").matches("monday"))
    }

    @Test func groupsByDayWithPinnedFirst() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try #require(TimeZone(identifier: "UTC"))
        let now = Date(ms: 1_765_184_400_000) // Dec 8, 09:00 UTC
        func at(daysAgo: Double, _ id: String, pinned: Bool = false) -> ChatThread {
            var t = thread(id, pinned: pinned)
            t.updatedAt = now.addingTimeInterval(-daysAgo * 86_400)
            return t
        }
        let groups = ChatGroup.group([at(daysAgo: 0, "a"), at(daysAgo: 1, "b"), at(daysAgo: 3, "c"),
                                      at(daysAgo: 30, "d"), at(daysAgo: 30, "p", pinned: true)], now: now, calendar: cal)
        #expect(groups.map(\.0) == [.pinned, .today, .yesterday, .week, .older])
        #expect(groups.map { $0.1.map(\.id) } == [["p"], ["a"], ["b"], ["c"], ["d"]])
    }

    @Test func aNewChatKeepsTheOldOneAndBothSurviveARestart() async throws {
        let store = try makeStore()
        let chat = ChatStore(store: store)
        chat.send("First question")
        let first = chat.currentId
        chat.stop()
        chat.newChat()
        chat.send("Second question")
        chat.stop()
        #expect(chat.threads.count == 2)

        let again = ChatStore(store: store)
        #expect(Set(again.threads.map(\.title)) == ["First question", "Second question"])
        #expect(again.messages.first?.text == "Second question")
        again.open(first)
        #expect(again.messages.first?.text == "First question")
    }

    @Test func renamePinAndDeleteWithUndo() throws {
        let chat = ChatStore(store: try makeStore())
        chat.send("Hi")
        chat.stop()
        let id = chat.currentId
        chat.rename(id, to: " Launch ")
        chat.togglePin(id)
        #expect(chat.byId(id)?.title == "Launch")
        #expect(chat.byId(id)?.pinned == true)
        let gone = try #require(chat.delete(id))
        #expect(chat.threads.isEmpty)
        #expect(chat.messages.isEmpty)
        #expect(chat.currentId != id)
        chat.restore(gone)
        // Not yet deleted in the cloud: it comes back as itself.
        #expect(chat.byId(id)?.title == "Launch")
    }

    @Test func anUploadShowsInTheChatAndIsSkippedByTheAI() throws {
        let chat = ChatStore(store: try makeStore())
        chat.addUpload("Video · Dec 8")
        #expect(chat.messages.first?.isUpload == true)
        #expect(chat.threads.first?.title == "Video · Dec 8")
        chat.retry() // nothing to ask yet
        #expect(!chat.streaming)
    }

    @Test func mergeRules() {
        let older = thread("a", "Old")
        let newer = thread("a", minute: 5, "New")
        var m = ChatStore.merge([older], [CloudChat(newer)])
        #expect(m.threads.first?.messages.first?.text == "New")
        #expect(m.replaced == ["a"])
        m = ChatStore.merge([newer], [CloudChat(older)])
        #expect(m.push == ["a"])
        m = ChatStore.merge([thread("here")], [CloudChat(thread("there"))])
        #expect(Set(m.threads.map(\.id)) == ["here", "there"])
        #expect(m.push == ["here"])
        // A deletion elsewhere wins unless edited here since.
        m = ChatStore.merge([newer], [CloudChat(id: "a", updatedAt: newer.updatedAt.addingTimeInterval(60), deleted: true)])
        #expect(m.threads.isEmpty)
        #expect(m.removed == ["a"])
        m = ChatStore.merge([newer], [CloudChat(id: "a", updatedAt: newer.updatedAt.addingTimeInterval(-60), deleted: true)])
        #expect(m.push == ["a"])
        // Deleted here, not yet in the cloud: stays deleted.
        m = ChatStore.merge([], [CloudChat(older)], pendingDeletes: ["a"])
        #expect(m.threads.isEmpty)
    }

    @Test func backupFillsANewPhoneAndSendsChanges() async throws {
        let store = try makeStore()
        let cloud = FakeChatCloud()
        cloud.chats["a"] = CloudChat(thread("a"))
        let chat = ChatStore(store: store)
        let backup = ChatBackup(chat: chat, cloud: cloud)
        await backup.signedIn(as: "uid-1")
        #expect(chat.threads.map(\.id) == ["a"])
        #expect(cloud.puts == 0)

        chat.rename("a", to: "Launch")
        await backup.sync()
        #expect(cloud.chats["a"]?.thread?.title == "Launch")
        #expect(chat.sync.dirty.isEmpty)

        chat.delete("a")
        await backup.sync()
        #expect(cloud.chats["a"]?.deleted == true)
        #expect(chat.sync.pendingDeletes.isEmpty)
    }

    @Test func anOfflineDeletionSurvivesARestart() async throws {
        let store = try makeStore()
        let cloud = FakeChatCloud()
        cloud.chats["a"] = CloudChat(thread("a"))
        let chat = ChatStore(store: store)
        await ChatBackup(chat: chat, cloud: cloud).signedIn(as: "uid-1")
        cloud.offline = true
        chat.delete("a")

        cloud.offline = false
        let reopened = ChatStore(store: store)
        #expect(reopened.sync.pendingDeletes == ["a"])
        await ChatBackup(chat: reopened, cloud: cloud).signedIn(as: "uid-1")
        #expect(reopened.threads.isEmpty)
        #expect(cloud.chats["a"]?.deleted == true)
    }

    @Test func chatsFromBeforeSignInJoinTheAccountAndAnotherAccountClearsThem() async throws {
        let store = try makeStore()
        let cloud = FakeChatCloud()
        let chat = ChatStore(store: store)
        chat.send("Hi")
        chat.stop()
        let backup = ChatBackup(chat: chat, cloud: cloud)
        await backup.signedIn(as: "uid-1")
        #expect(cloud.chats.count == 1)
        #expect(chat.sync.owner == "uid-1")

        cloud.chats = [:]
        await backup.signedIn(as: "uid-2")
        #expect(chat.threads.isEmpty)
        #expect(chat.sync.owner == "uid-2")
    }

    @Test func theOpenChatFollowsAnotherPhone() async throws {
        let store = try makeStore()
        let cloud = FakeChatCloud()
        let chat = ChatStore(store: store)
        chat.send("Key notes?")
        chat.stop()
        let id = chat.currentId
        let backup = ChatBackup(chat: chat, cloud: cloud)
        await backup.signedIn(as: "uid-1")
        var edited = try #require(chat.byId(id))
        edited.messages[0].text = "Edited"
        edited.editedAt = Date.nowMs.addingTimeInterval(60)
        cloud.chats[id] = CloudChat(edited)
        await backup.sync(pull: true)
        #expect(chat.messages.first?.text == "Edited")

        cloud.chats[id] = CloudChat(id: id, updatedAt: .nowMs.addingTimeInterval(120), deleted: true)
        await backup.sync(pull: true)
        #expect(chat.messages.isEmpty)
        #expect(chat.currentId != id)
    }
}

struct TranslateTests {
    private func makeStore() throws -> RecordingStore {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let settings = AppSettings(defaults: try #require(UserDefaults(suiteName: UUID().uuidString)))
        settings.autoProcess = false
        return RecordingStore(folder: folder, ai: FakeAI(), settings: settings)
    }

    @Test func recognisesUrduInEveryScript() {
        #expect(UrduText.looksUrdu("کل میٹنگ تین بجے ہے، رپورٹ بھیج دینا۔"))
        #expect(UrduText.looksUrdu("कल मीटिंग तीन बजे है, रिपोर्ट भेज देना।"))
        #expect(UrduText.looksUrdu("Kal meeting 3 baje hai, report bhej dena aur Ali ko bhi bata do."))
        #expect(UrduText.looksUrdu("Client ka feedback aa gaya hai, design change karna hoga"))
    }

    @Test func leavesEnglishAlone() {
        #expect(!UrduText.looksUrdu("We agreed to ship the beta on Friday."))
        #expect(!UrduText.looksUrdu("The main office is in Karachi, see the plan."))
        #expect(!UrduText.looksUrdu("Ho ho ho, Merry Christmas to all of the team!"))
        #expect(!UrduText.looksUrdu(""))
    }

    @Test func translatesAndKeepsItAsAndroidDoes() async throws {
        let store = try makeStore()
        let audio = store.newAudioURL()
        try Data("audio".utf8).write(to: audio)
        let r = store.add(audio: audio, duration: 5, marks: [])
        store.update(r.id) { $0.transcript = "Kal meeting 3 baje hai, report bhej dena." }
        try await store.translate(r.id)
        #expect(store.byId(r.id)?.translation == "Hum Friday ko ship karenge.")
        #expect(store.search("friday").contains { $0.id == r.id })
        let saved = try #require(store.byId(r.id))
        let json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(saved)) as? [String: Any])
        #expect(json["translation"] as? String == "Hum Friday ko ship karenge.")
        let again = try JSONDecoder().decode(Recording.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(again.translation == store.byId(r.id)?.translation)
        #expect(!store.translating.contains(r.id))
    }
}

@MainActor
struct RecordSourceTests {
    @Test func reduceRoomNoiseIsOffByDefaultAndSaved() throws {
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        let settings = AppSettings(defaults: defaults)
        #expect(settings.reduceRoomNoise == false)
        settings.reduceRoomNoise = true
        #expect(AppSettings(defaults: defaults).reduceRoomNoise)
    }

    @Test func reduceRoomNoiseTurnsOnVoiceProcessing() {
        #expect(Recorder.sessionMode(reduceNoise: true) == .voiceChat)
        #expect(Recorder.sessionMode(reduceNoise: false) == .default)
    }

    @Test func settingsRowNamesTheChoice() {
        let plain = RecordSourceSheet.summary(reduceNoise: false)
        let reduced = RecordSourceSheet.summary(reduceNoise: true)
        #expect(!plain.isEmpty)
        #expect(reduced.hasPrefix(plain))
        #expect(reduced != plain)
    }
}

@MainActor
struct AnswerGlowTests {
    @Test func swaysWhileReadingAndLiftsWhenTextArrives() {
        for step in 0..<200 {
            let t = Double(step) / 10
            let reading = AnswerPulse.level(at: t, sinceText: .infinity)
            #expect((0.15...0.65).contains(reading))
            #expect(abs(AnswerPulse.level(at: t, sinceText: 0) - reading - 0.4) < 1e-9)
        }
    }

    @Test func followsTheVoice() {
        #expect(VoiceMessage.glow(fromLevel: 0) == 0)
        // A quiet room, then speech.
        #expect(VoiceMessage.glow(fromLevel: 0.05) < 0.1)
        #expect(VoiceMessage.glow(fromLevel: 0.5) > 0.6)
        #expect(VoiceMessage.glow(fromLevel: 1) == 1)
    }

    @Test func theLicenceIsInTheApp() {
        #expect(LicensesView.voiceGlow.contains("Jakub Antalik"))
    }
}
