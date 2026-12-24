import SwiftUI

/// Sample recordings for screenshots and UI tests (`-demo`). Nothing here
/// reaches the server.
enum DemoData {
    /// A fresh folder each launch, so every demo run looks the same.
    static func folder() -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "ConvoraDemo")
        try? FileManager.default.removeItem(at: url)
        return url
    }

    /// Saved chats for the history, from today back to last month.
    static func seedChats(_ chat: ChatStore) {
        func thread(_ id: String, _ q: String, _ a: String, daysAgo: Double, pinned: Bool = false, title: String? = nil, scope: String? = nil) -> ChatThread {
            let at = Date(ms: Date().addingTimeInterval(-daysAgo * 86_400 - 1_800).ms)
            return ChatThread(
                id: id, createdAt: at, updatedAt: at.addingTimeInterval(40),
                messages: [
                    ChatMessage(role: .user, text: q, at: at),
                    ChatMessage(role: .assistant, text: a, at: at.addingTimeInterval(40)),
                ],
                scopeId: scope, customTitle: title, pinned: pinned
            )
        }
        chat.applyCloud([
            thread("demo-1", "What do I need to do before the launch?", "Send the build to the beta group and add the new plans to the pricing page before Friday.", daysAgo: 0.05, pinned: true, title: "Launch checklist", scope: "sync"),
            thread("demo-2", "Summarize this week in three bullets", "• The iPhone build is ready\n• Pricing needs the new plans\n• The lecture covered cell division", daysAgo: 0.2),
            thread("demo-3", "What are the stages of mitosis?", "Prophase, metaphase, anaphase and telophase: one cell becomes two identical cells.", daysAgo: 1, scope: "lecture"),
            thread("demo-4", "Who is sending the build to the beta group?", "You said you'd send it tomorrow.", daysAgo: 3),
            thread("demo-5", "Ideas for the app name", "From your voice note: Convora, Echo and Recall.", daysAgo: 20),
        ].map(CloudChat.init))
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

        // A screen recording of a product demo: stills drawn here, as the
        // demo has no real video.
        var demo = Recording(
            id: "video", name: "Video · product walkthrough", durationMs: 252_000,
            createdAt: now.addingTimeInterval(-50 * 60)
        )
        demo.video = true
        demo.aiStatus = .done
        let slides: [(String, String, Color)] = [
            ("Convora 2.0", "Product walkthrough", Color(red: 0.18, green: 0.36, blue: 0.31)),
            ("Record anything", "Meetings · lectures · videos", Color(red: 0.13, green: 0.29, blue: 0.24)),
            ("AI notes", "Summary · minutes · flashcards", Color(red: 0.36, green: 0.45, blue: 0.62)),
            ("Launch: Friday", "Beta first, then the App Store", Color(red: 0.62, green: 0.33, blue: 0.24)),
        ]
        for (i, slide) in slides.enumerated() {
            let view = VStack(spacing: 10) {
                Text(slide.0).font(.system(size: 40, weight: .bold))
                Text(slide.1).font(.system(size: 22))
            }
            .foregroundStyle(.white)
            .frame(width: 640, height: 360)
            .background(slide.2)
            let renderer = ImageRenderer(content: view)
            guard let jpeg = renderer.uiImage?.jpegData(compressionQuality: 0.8) else { continue }
            let name = "demo-\(i).jpg"
            try? jpeg.write(to: store.framesFolder.appending(path: name))
            demo.frames.append(VideoFrame(atMs: Int((Double(i) + 0.5) * 63_000), file: name))
        }
        demo.transcript = "Welcome to the Convora walkthrough. You can record meetings and lectures, or share a video. The AI writes a summary, meeting minutes and flashcards. We launch the beta on Friday."
        demo.summary = AiSummary(
            title: "Convora 2.0 walkthrough",
            overview: "A screen-recorded walkthrough of Convora 2.0: recording, sharing videos, and AI notes, with the beta launching Friday.",
            keyPoints: [
                "Records meetings, lectures and shared videos",
                "The slides list summary, minutes and flashcards as the AI notes",
                "The last slide sets the launch for Friday: beta first, then the App Store",
            ],
            actionItems: [ActionItem(text: "Book the App Store review after the beta")]
        )

        // A voice note spoken in Urdu, rewritten into Roman Urdu: it offers
        // a translation into English.
        var urdu = Recording(
            id: "urdu", name: "Voice note: client call", durationMs: 74_000,
            createdAt: now.addingTimeInterval(-26 * 3600)
        )
        urdu.aiStatus = .done
        urdu.named = true
        urdu.originalTranscript = "کلائنٹ کا فیڈبیک آ گیا ہے۔ ان کو نیا ڈیزائن پسند آیا لیکن رنگ تھوڑے ہلکے چاہییں۔ جمعرات تک نیا ورژن بھیجنا ہے، اور علی کو بھی بتا دینا۔"
        urdu.transcript = "Client ka feedback aa gaya hai. Un ko naya design pasand aaya lekin rang thore halke chahiye. Jumeraat tak naya version bhejna hai, aur Ali ko bhi bata dena."
        urdu.summary = AiSummary(
            title: "Client feedback on the design",
            overview: "The client likes the new design but wants lighter colours; the new version is due Thursday.",
            keyPoints: ["The client approved the new design", "Colours should be a little lighter"],
            actionItems: [ActionItem(text: "Send the new version by Thursday"), ActionItem(text: "Tell Ali")]
        )

        store.restore([sync, lecture, idea, demo, urdu])
    }
}

/// Answers made up on the phone, for the demo.
struct DemoAI: AIProcessing {
    func transcribe(file: URL, language: String?, duration: TimeInterval, question: Bool) async throws -> (text: String, segments: [TranscriptSegment]) {
        try await Task.sleep(for: .seconds(1))
        return ("This is a demo transcript.", [])
    }

    func summarize(transcript: String, name: String?, recordedAt: Date, style: String, frames: [VideoStill]) async throws -> AiSummary {
        try await Task.sleep(for: .seconds(1))
        return AiSummary(title: "Demo recording", overview: "A short demo summary.")
    }

    func rewrite(transcript: String, target: String) async throws -> String {
        guard target == "english" else { return transcript }
        try await Task.sleep(for: .seconds(1))
        return "The client's feedback has come in. They liked the new design, but want the colours a little lighter. The new version has to go out by Thursday, and tell Ali as well."
    }

    func makeNotes(transcript: String, style: NoteStyle, name: String?, recordedAt: Date, frames: [VideoStill]) async throws -> StyledNote {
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

    func chat(messages: [ChatMessage], recordings: [Recording], focused: Bool, frames: [VideoStill]) -> AsyncThrowingStream<String, Error> {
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
