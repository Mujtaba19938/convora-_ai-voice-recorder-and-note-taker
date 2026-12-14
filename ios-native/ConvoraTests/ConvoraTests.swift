import Foundation
import Testing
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

    func transcribe(file: URL, language: String?, duration: TimeInterval) async throws -> (text: String, segments: [TranscriptSegment]) {
        calls.append("transcribe \(language ?? "auto")")
        if fail { throw APIError.network }
        return (transcript, [TranscriptSegment(startMs: 0, endMs: 1000, text: transcript)])
    }

    func summarize(transcript: String, name: String?, recordedAt: Date, style: String) async throws -> AiSummary {
        calls.append("summarize \(style)")
        return AiSummary(title: "Friday ship", overview: transcript)
    }

    func rewrite(transcript: String, target: String) async throws -> String {
        calls.append("rewrite \(target)")
        return "Hum Friday ko ship karenge."
    }

    func makeNotes(transcript: String, style: NoteStyle, name: String?, recordedAt: Date) async throws -> StyledNote {
        calls.append("notes \(style.rawValue)")
        return StyledNote(title: "Minutes", sections: [NoteSection(heading: "Decisions", bullets: ["Ship Friday"])])
    }

    func report(kind: String, text: String, recordingId: String?) async throws {
        calls.append("report \(kind)")
    }

    var answer = ["Ship ", "on ", "Friday."]
    var chatFocused: Bool?
    func chat(messages: [ChatMessage], recordings: [Recording], focused: Bool) -> AsyncThrowingStream<String, Error> {
        calls.append("chat \(recordings.count)")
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
        #expect(throws: APIError.planLimit) {
            try ConvoraAPI.chatEvent(#"{"error":{"code":"plan_limit"}}"#)
        }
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
