import Foundation

/// Sample recordings for screenshots and UI tests (`-demo`). Nothing here
/// reaches the server.
enum DemoData {
    /// A fresh folder each launch, so every demo run looks the same.
    static func folder() -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "ConvoraDemo")
        try? FileManager.default.removeItem(at: url)
        return url
    }

    static func seed(_ store: RecordingStore) {
        let now = Date()
        var sync = Recording(
            id: "sync", name: "Weekly team sync", durationMs: 1_934_000,
            createdAt: now.addingTimeInterval(-3 * 3600)
        )
        sync.starred = true
        sync.folder = "Work"
        sync.aiStatus = .done
        sync.marksMs = [125_000, 860_000]
        sync.transcript = "Let's start with the launch. The iPhone build is ready for testing. I'll send it to the beta group tomorrow. The pricing page needs the new plans before Friday."
        sync.segments = [
            TranscriptSegment(startMs: 0, endMs: 6_000, text: "Let's start with the launch."),
            TranscriptSegment(startMs: 6_000, endMs: 12_000, text: "The iPhone build is ready for testing."),
            TranscriptSegment(startMs: 12_000, endMs: 18_000, text: "I'll send it to the beta group tomorrow."),
            TranscriptSegment(startMs: 18_000, endMs: 26_000, text: "The pricing page needs the new plans before Friday."),
        ]
        sync.summary = AiSummary(
            title: "Weekly team sync",
            overview: "The team agreed to start iPhone beta testing this week and to update the pricing page before Friday's launch.",
            keyPoints: [
                "The iPhone build is ready for beta testing",
                "The pricing page needs the new plans",
                "Launch stays on Friday",
            ],
            actionItems: [
                ActionItem(text: "Send the iPhone build to the beta group"),
                ActionItem(text: "Update the pricing page", done: true),
                ActionItem(text: "Prepare the launch announcement"),
            ]
        )

        var lecture = Recording(
            id: "lecture", name: "Biology lecture: cell division", durationMs: 2_882_000,
            createdAt: now.addingTimeInterval(-26 * 3600)
        )
        lecture.folder = "Study"
        lecture.aiStatus = .done
        lecture.transcript = "Today we look at mitosis and meiosis, and why cells divide in two different ways."
        lecture.summary = AiSummary(
            title: "Cell division: mitosis and meiosis",
            overview: "Mitosis makes two identical cells for growth and repair; meiosis makes four different cells for reproduction.",
            keyPoints: ["Mitosis: one division, two identical cells", "Meiosis: two divisions, four varied cells"],
            actionItems: [ActionItem(text: "Read chapter 12 before Thursday")]
        )

        var idea = Recording(
            id: "idea", name: "Voice note: app ideas", durationMs: 160_000,
            createdAt: now.addingTimeInterval(-3 * 24 * 3600)
        )
        idea.aiStatus = .summarizing

        let cal = Calendar.current
        let tomorrow10 = cal.date(bySettingHour: 10, minute: 0, second: 0, of: cal.date(byAdding: .day, value: 1, to: now)!)!
        sync.summary?.actionItems[0].setDue(tomorrow10, hasTime: true)
        sync.summary?.actionItems[2].setDue(cal.date(byAdding: .day, value: 4, to: now), hasTime: false)
        sync.setNote(StyledNote(
            title: "Weekly team sync: minutes",
            sections: [
                NoteSection(heading: "Attendees", text: "Sara, Ali, Maya"),
                NoteSection(heading: "Decisions", bullets: [
                    "Start iPhone beta testing this week",
                    "Launch stays on Friday",
                ]),
                NoteSection(heading: "Action items", bullets: [
                    "Ali: send the build to the beta group (tomorrow)",
                    "Sara: update the pricing page (before Friday)",
                ]),
            ]
        ), for: .minutes)

        store.restore([sync, lecture, idea])
    }
}

/// Answers made up on the phone, for the demo.
struct DemoAI: AIProcessing {
    func transcribe(file: URL, language: String?, duration: TimeInterval) async throws -> (text: String, segments: [TranscriptSegment]) {
        try await Task.sleep(for: .seconds(1))
        return ("This is a demo transcript.", [])
    }

    func summarize(transcript: String, name: String?, recordedAt: Date, style: String) async throws -> AiSummary {
        try await Task.sleep(for: .seconds(1))
        return AiSummary(title: "Demo recording", overview: "A short demo summary.")
    }

    func rewrite(transcript: String, target: String) async throws -> String { transcript }

    func makeNotes(transcript: String, style: NoteStyle, name: String?, recordedAt: Date) async throws -> StyledNote {
        try await Task.sleep(for: .seconds(1))
        return StyledNote(
            title: "Weekly team sync: minutes",
            sections: [
                NoteSection(heading: "Decisions", bullets: ["Start iPhone beta testing this week", "Launch stays on Friday"]),
                NoteSection(heading: "Next steps", bullets: ["Send the build to the beta group", "Update the pricing page"]),
            ],
            flashcards: style == .study ? [Flashcard(question: "When is the launch?", answer: "Friday")] : []
        )
    }

    func report(kind: String, text: String, recordingId: String?) async throws {}

    func chat(messages: [ChatMessage], recordings: [Recording], focused: Bool) -> AsyncThrowingStream<String, Error> {
        let answer = "Here are the key notes:\n\n• The iPhone build is ready for beta testing\n• The pricing page needs the new plans\n• The launch stays on **Friday**"
        return AsyncThrowingStream { continuation in
            let task = Task {
                for word in answer.split(separator: " ", omittingEmptySubsequences: false) {
                    try? await Task.sleep(for: .milliseconds(40))
                    continuation.yield(String(word) + " ")
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
