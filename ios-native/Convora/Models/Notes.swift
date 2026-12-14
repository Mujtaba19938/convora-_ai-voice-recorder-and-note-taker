import Foundation

/// The four kinds of notes the AI can write from a recording. The names are
/// the server's and the Android app's.
enum NoteStyle: String, CaseIterable, Identifiable, Sendable {
    case minutes, lecture, study, email

    var id: String { rawValue }

    /// The text key of the style's name.
    var titleKey: String {
        switch self {
        case .minutes: "noteStyleMinutes"
        case .lecture: "noteStyleLecture"
        case .study: "noteStyleStudy"
        case .email: "noteStyleEmail"
        }
    }

    var systemImage: String {
        switch self {
        case .minutes: "person.3"
        case .lecture: "graduationcap"
        case .study: "rectangle.on.rectangle.angled"
        case .email: "envelope"
        }
    }
}

/// One part of a note: a heading with prose and/or bullets.
struct NoteSection: Codable, Hashable, Sendable {
    var heading: String
    var text: String = ""
    var bullets: [String] = []

    init(heading: String, text: String = "", bullets: [String] = []) {
        self.heading = heading
        self.text = text
        self.bullets = bullets
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        heading = (try c.decodeIfPresent(String.self, forKey: .heading) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        text = (try c.decodeIfPresent(String.self, forKey: .text) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        bullets = (try? c.decodeIfPresent([String].self, forKey: .bullets)) ?? []
    }
}

/// A question and answer, in study guides.
struct Flashcard: Codable, Hashable, Sendable {
    var question: String
    var answer: String
}

/// Notes in one style, saved on the recording under `notes.<style>`, as
/// the Android app saves them.
struct StyledNote: Codable, Hashable, Sendable {
    var title: String
    var sections: [NoteSection] = []
    var flashcards: [Flashcard] = []

    enum CodingKeys: String, CodingKey {
        case title, sections, flashcards
    }

    init(title: String, sections: [NoteSection] = [], flashcards: [Flashcard] = []) {
        self.title = title
        self.sections = sections
        self.flashcards = flashcards
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        sections = (try? c.decodeIfPresent([NoteSection].self, forKey: .sections)) ?? []
        flashcards = (try? c.decodeIfPresent([Flashcard].self, forKey: .flashcards)) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(title, forKey: .title)
        try c.encode(sections, forKey: .sections)
        if !flashcards.isEmpty { try c.encode(flashcards, forKey: .flashcards) }
    }

    /// Plain text, for copying and sharing.
    var plainText: String {
        var lines = [title]
        for s in sections {
            lines += ["", s.heading]
            if !s.text.isEmpty { lines.append(s.text) }
            lines += s.bullets.map { "• \($0)" }
        }
        if !flashcards.isEmpty {
            lines += [""] + flashcards.map { "Q: \($0.question)\nA: \($0.answer)" }
        }
        return lines.joined(separator: "\n")
    }
}

extension Recording {
    /// The notes in [style], if they've been made.
    func note(_ style: NoteStyle) -> StyledNote? {
        guard let value = notes?[style.rawValue],
              let data = try? JSONEncoder().encode(value) else { return nil }
        return try? JSONDecoder().decode(StyledNote.self, from: data)
    }

    mutating func setNote(_ note: StyledNote, for style: NoteStyle) {
        guard let data = try? JSONEncoder().encode(note),
              let value = try? JSONDecoder().decode(JSONValue.self, from: data) else { return }
        var all = notes ?? [:]
        all[style.rawValue] = value
        notes = all
    }

    /// The transcript was converted (Roman Urdu, Urdu script, English), so
    /// the timed lines, which are the original's, no longer match it.
    var wasRewritten: Bool { originalTranscript != nil }
}

extension AiSummary {
    /// Plain text, with English headings, as the chat and sharing take it.
    var plainText: String {
        var lines = [title, "", overview]
        if !keyPoints.isEmpty { lines += ["", "Key points"] + keyPoints.map { "• \($0)" } }
        if !actionItems.isEmpty { lines += ["", "Action items"] + actionItems.map { "• \($0.text)" } }
        return lines.joined(separator: "\n")
    }
}

/// One message in the chat.
struct ChatMessage: Identifiable, Hashable, Sendable {
    enum Role: String, Sendable { case user, assistant }

    let id = UUID()
    var role: Role
    var text: String
}
