import SwiftUI

/// A recording's notes: pick a style, have the AI write them, read, copy or
/// write them again.
struct NotesPanel: View {
    let recording: Recording
    @Environment(RecordingStore.self) private var store
    @State private var style = NoteStyle.minutes
    @State private var error: String?
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(NoteStyle.allCases) { s in
                        Button {
                            style = s
                            error = nil
                        } label: {
                            Label(tr(s.titleKey), systemImage: s.systemImage)
                                .font(.outfit(14, .medium, relativeTo: .subheadline))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .foregroundStyle(style == s ? .white : Brand.ink)
                                .background(style == s ? Brand.brand : Brand.surfaceCard, in: .capsule)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(style == s ? .isSelected : [])
                    }
                }
            }
            if !recording.hasTranscript {
                Text(tr("notesNeedTranscript"))
                    .foregroundStyle(Brand.inkMuted)
                    .card()
            } else if store.isMakingNotes(recording.id, style) {
                HStack(spacing: 10) {
                    ProgressView()
                    Text(tr("makingNotes"))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
            } else if let note = recording.note(style) {
                NoteCard(note: note, recordingId: recording.id) {
                    make()
                } onCopy: {
                    UIPasteboard.general.string = note.plainText
                    copied = true
                }
            } else {
                Button(tr("makeNotes"), systemImage: "sparkles") { make() }
                    .buttonStyle(.glassProminent)
                    .controlSize(.large)
            }
            if let error {
                Text(error).foregroundStyle(Brand.recordDot)
            }
        }
        .sensoryFeedback(.success, trigger: copied)
        .alert(tr("notesCopied"), isPresented: $copied) { Button(tr("consentOk")) {} }
    }

    private func make() {
        error = nil
        let style = style
        Task {
            do {
                try await store.makeNotes(recording.id, style: style)
            } catch {
                self.error = (error as? APIError)?.message ?? tr("errAiFailed")
            }
        }
    }
}

/// One style's notes: sections with bullets, then any flashcards.
private struct NoteCard: View {
    let note: StyledNote
    let recordingId: String
    var onRemake: () -> Void
    var onCopy: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(note.title).font(.outfit(20, .medium, relativeTo: .title3)).foregroundStyle(Brand.headline)
            ForEach(note.sections, id: \.self) { section in
                VStack(alignment: .leading, spacing: 6) {
                    if !section.heading.isEmpty {
                        Text(section.heading).font(.outfit(17, .semibold, relativeTo: .headline))
                    }
                    if !section.text.isEmpty {
                        Text(section.text).font(.outfit(16, relativeTo: .body))
                    }
                    ForEach(section.bullets, id: \.self) { bullet in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("•")
                            Text(bullet)
                        }
                        .font(.outfit(16, relativeTo: .body))
                    }
                }
            }
            if !note.flashcards.isEmpty {
                Text(tr("flashcardsTitle")).font(.outfit(17, .semibold, relativeTo: .headline))
                ForEach(note.flashcards, id: \.self) { card in
                    FlashcardView(card: card)
                }
            }
            HStack {
                Label(tr("aiLabel"), systemImage: "sparkles")
                    .font(.outfit(12, relativeTo: .caption))
                    .foregroundStyle(Brand.inkMuted)
                Spacer()
                ReportButton(kind: "notes", text: note.plainText, recordingId: recordingId)
            }
            HStack {
                Button(tr("copyNotes"), systemImage: "doc.on.doc", action: onCopy)
                Spacer()
                Button(tr("remakeNotes"), systemImage: "arrow.clockwise", action: onRemake)
            }
            .buttonStyle(.glass)
        }
        .foregroundStyle(Brand.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
        .card()
    }
}

/// A question; tap to see the answer.
private struct FlashcardView: View {
    let card: Flashcard
    @State private var showAnswer = false

    var body: some View {
        Button {
            withAnimation(.snappy) { showAnswer.toggle() }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Text(card.question).font(.outfit(16, .medium, relativeTo: .body))
                if showAnswer {
                    Text(card.answer)
                        .font(.outfit(15, relativeTo: .body))
                        .foregroundStyle(Brand.inkMuted)
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Brand.surfaceMuted, in: .rect(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }
}
