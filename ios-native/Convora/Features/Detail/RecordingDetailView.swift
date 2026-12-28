import SwiftUI

/// One recording: the player, then its summary or transcript.
struct RecordingDetailView: View {
    enum Page: Hashable { case summary, transcript, notes }

    let id: String
    @Environment(RecordingStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(ChatStore.self) private var chat
    @Environment(AppRouter.self) private var router
    @State private var player = Player()
    /// `-startPage notes` opens on Notes, for screenshots.
    @State private var page: Page = switch UserDefaults.standard.string(forKey: "startPage") {
    case "notes": .notes
    case "transcript": .transcript
    default: .summary
    }
    @State private var renaming = false
    @State private var exporting = false
    @State private var downloading = false
    @State private var downloadFailed = false
    @Environment(BackupStore.self) private var backup
    @State private var newName = ""
    @State private var countedSummary = false

    var body: some View {
        Group {
            if let r = store.byId(id) {
                content(r)
            } else {
                ContentUnavailableView(tr("recordingDeleted"), systemImage: "trash")
            }
        }
        .background(Brand.homeGradient.ignoresSafeArea())
        .onAppear {
            // Once per visit, not again after a sheet or another tab.
            guard !countedSummary, page == .summary, store.byId(id)?.summary != nil else { return }
            countedSummary = true
            store.usage?.count(.summaryOpened)
        }
        .onDisappear { player.stop() }
    }

    private func content(_ r: Recording) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Button {
                    newName = r.displayName
                    renaming = true
                } label: {
                    HStack(alignment: .firstTextBaseline) {
                        Text(r.displayName)
                            .font(.outfit(28, relativeTo: .title))
                            .foregroundStyle(Brand.headline)
                            .multilineTextAlignment(.leading)
                        Image(systemName: "pencil").foregroundStyle(Brand.inkMuted)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityHint(tr("renameRecording"))
                Text("\(r.createdAt.formatted(Date.FormatStyle(date: .complete, time: .shortened).locale(Localizer.shared.locale))) · \(clockText(r.duration))")
                    .font(.outfit(14, relativeTo: .footnote))
                    .foregroundStyle(Brand.inkMuted)
                PlayerBar(player: player, marks: r.marksMs.map { Double($0) / 1000 })
                if downloading {
                    Label(tr("downloadingAudio"), systemImage: "icloud.and.arrow.down")
                        .font(.footnote)
                        .foregroundStyle(Brand.inkMuted)
                } else if downloadFailed {
                    Button(tr("audioDownloadFailed"), systemImage: "exclamationmark.icloud") {
                        Task { await loadAudio(r) }
                    }
                    .font(.footnote)
                }
                if !r.frames.isEmpty {
                    VideoFramesStrip(frames: r.frames, folder: store.framesFolder) { at in
                        player.play(from: at)
                    }
                }
                aiState(r)
                if r.summary != nil || r.hasTranscript {
                    Picker("", selection: $page) {
                        Text(tr("summary")).tag(Page.summary)
                        Text(tr("notesTab")).tag(Page.notes)
                        Text(tr("transcript")).tag(Page.transcript)
                    }
                    .pickerStyle(.segmented)
                    switch page {
                    case .summary:
                        if let summary = r.summary {
                            SummaryCard(summary: summary, recordingId: r.id) { index in
                                store.update(r.id) { $0.summary?.actionItems[index].done.toggle() }
                            }
                        } else {
                            TranscriptCard(recording: r, player: player)
                        }
                    case .notes:
                        NotesPanel(recording: r)
                    case .transcript:
                        TranscriptCard(recording: r, player: player)
                    }
                    if r.hasTranscript || r.summary != nil {
                        Button(tr("askAboutRecording"), systemImage: "bubble.left.and.text.bubble.right") {
                            player.pause()
                            chat.focus(on: r.id)
                            router.tab = "ai"
                        }
                        .buttonStyle(.glass)
                        .controlSize(.large)
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .padding(20)
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button(tr(r.starred ? "unstar" : "star"), systemImage: r.starred ? "star.fill" : "star") {
                    store.toggleStar(r.id)
                }
                Button(tr("exportShare"), systemImage: "square.and.arrow.up") {
                    player.pause()
                    exporting = true
                }
                Menu(tr("recordingActions"), systemImage: "ellipsis") {
                    Button(tr("deleteRecording"), systemImage: "trash", role: .destructive) {
                        player.stop()
                        store.delete(r.id)
                        dismiss()
                    }
                }
            }
        }
        .alert(tr("renameRecording"), isPresented: $renaming) {
            TextField(tr("recordingName"), text: $newName)
            Button(tr("cancel"), role: .cancel) {}
            Button(tr("rename")) { store.rename(r.id, to: newName) }
        }
        .sheet(isPresented: $exporting) {
            ExportSheet(recording: r, audio: store.audioURL(r))
                .environment(\.layoutDirection, Localizer.shared.layoutDirection)
        }
        .task(id: r.id) {
            // `-startExport YES` opens Export, for screenshots.
            if UserDefaults.standard.bool(forKey: "startExport") {
                // After the push has settled, or the sheet gets stuck.
                try? await Task.sleep(for: .seconds(1))
                exporting = true
            }
            await loadAudio(r)
        }
    }

    @ViewBuilder
    private func aiState(_ r: Recording) -> some View {
        switch r.aiStatus {
        case .transcribing, .rewriting, .summarizing:
            HStack(spacing: 10) {
                ProgressView()
                Text(tr(r.aiStatus == .summarizing ? "writingSummary" : r.aiStatus == .rewriting ? "rewritingTranscript" : "transcribingRecording"))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        case .failed:
            VStack(alignment: .leading, spacing: 10) {
                Text(r.aiError ?? tr("errAiFailed")).foregroundStyle(Brand.recordDot)
                Button(tr("transcribeAgain")) { store.process(r.id) }
                    .buttonStyle(.glassProminent)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        case .none where r.summary == nil:
            Button(tr("transcribeAndSummarize"), systemImage: "sparkles") { store.process(r.id) }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
        default:
            EmptyView()
        }
    }

    /// Loads the audio into the player, first downloading it from the
    /// cloud backup when only the backup has it.
    private func loadAudio(_ r: Recording) async {
        if let url = store.audioURL(r) {
            player.load(url)
            return
        }
        guard r.audioInCloud else { return }
        downloading = true
        downloadFailed = false
        defer { downloading = false }
        do {
            if let url = try await backup.ensureAudio(r.id) { player.load(url) }
        } catch {
            downloadFailed = true
        }
    }
}

/// Play/pause, the position, and the marked moments.
struct PlayerBar: View {
    let player: Player
    let marks: [TimeInterval]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                Button {
                    player.toggle()
                } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.title2)
                        .frame(width: 52, height: 52)
                }
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.circle)
                .accessibilityLabel(tr(player.isPlaying ? "pause" : "play"))
                VStack(spacing: 4) {
                    Slider(
                        value: Binding(get: { player.position }, set: { player.seek(to: $0) }),
                        in: 0...max(player.duration, 0.1)
                    )
                    HStack {
                        Text(clockText(player.position))
                        Spacer()
                        Text(clockText(player.duration))
                    }
                    .font(.outfit(12, relativeTo: .caption).monospacedDigit())
                    .foregroundStyle(Brand.inkMuted)
                }
            }
            if !marks.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(marks, id: \.self) { mark in
                            Button {
                                player.play(from: mark)
                            } label: {
                                Label(clockText(mark), systemImage: "flag.fill")
                                    .font(.outfit(13, .medium, relativeTo: .caption))
                            }
                            .buttonStyle(.bordered)
                            .accessibilityLabel(tr("playFromMark", ["time": clockText(mark)]))
                        }
                    }
                }
            }
        }
        .card()
    }
}

/// Overview, key points and the to-dos, which can be ticked off.
struct SummaryCard: View {
    let summary: AiSummary
    var recordingId: String?
    var toggle: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(summary.overview).font(.outfit(17, relativeTo: .body))
            if !summary.keyPoints.isEmpty {
                Text(tr("keyPoints")).font(.outfit(17, .semibold, relativeTo: .headline))
                ForEach(summary.keyPoints, id: \.self) { point in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("•")
                        Text(point)
                    }
                    .font(.outfit(16, relativeTo: .body))
                }
            }
            if !summary.actionItems.isEmpty {
                Text(tr("actionItems")).font(.outfit(17, .semibold, relativeTo: .headline))
                ForEach(Array(summary.actionItems.enumerated()), id: \.offset) { index, item in
                    Button {
                        toggle(index)
                    } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(Brand.brand)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.text)
                                    .strikethrough(item.done)
                                    .foregroundStyle(item.done ? Brand.inkMuted : Brand.ink)
                                if let due = item.dueDate {
                                    Label(TodoRow.dueText(due, hasTime: item.dueHasTime), systemImage: "calendar")
                                        .font(.caption)
                                        .foregroundStyle(Brand.inkMuted)
                                }
                            }
                        }
                        .font(.outfit(16, relativeTo: .body))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(item.text)
                    .accessibilityValue(tr(item.done ? "markNotDone" : "markDone"))
                }
            }
            HStack {
                Label(tr("aiLabel"), systemImage: "sparkles")
                    .font(.outfit(12, relativeTo: .caption))
                    .foregroundStyle(Brand.inkMuted)
                Spacer()
                ReportButton(kind: "summary", text: summary.plainText, recordingId: recordingId)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

/// The transcript; with timed segments, tap a line to play from there.
/// An Urdu one, in any script, can be translated into English.
struct TranscriptCard: View {
    let recording: Recording
    let player: Player
    @Environment(RecordingStore.self) private var store
    @State private var english = false
    @State private var failed = false

    private var canTranslate: Bool {
        guard recording.translation == nil, !recording.aiStatus.isProcessing, recording.hasTranscript else { return false }
        return UrduText.looksUrdu(recording.transcript ?? "") || UrduText.looksUrdu(recording.originalTranscript ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if recording.translation != nil {
                Picker(tr("transcript"), selection: $english) {
                    Text(tr(recording.wasRewritten ? "showConverted" : "showOriginal")).tag(false)
                    Text(tr("showEnglish")).tag(true)
                }
                .pickerStyle(.segmented)
            }
            if canTranslate {
                if store.translating.contains(recording.id) {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text(tr("translating")).font(.outfit(15, relativeTo: .body))
                    }
                } else {
                    Button(tr("translateToEnglish"), systemImage: "translate") { translate() }
                        .buttonStyle(.glass)
                }
            }
            if english, let translation = recording.translation {
                Text(translation).font(.outfit(16, relativeTo: .body))
            } else if recording.segments.isEmpty || recording.wasRewritten {
                // A converted transcript is shown as text: the timed lines
                // are the original's.
                Text(recording.transcript ?? "").font(.outfit(16, relativeTo: .body))
            } else {
                ForEach(recording.segments, id: \.self) { s in
                    let start = Double(s.startMs) / 1000
                    let end = Double(s.endMs) / 1000
                    let current = player.isPlaying && player.position >= start && player.position < end
                    Button {
                        player.play(from: start)
                    } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(clockText(start))
                                .font(.outfit(12, relativeTo: .caption).monospacedDigit())
                                .foregroundStyle(Brand.inkMuted)
                            Text(s.text)
                                .font(.outfit(16, relativeTo: .body))
                                .foregroundStyle(Brand.ink)
                                .multilineTextAlignment(.leading)
                        }
                        .padding(6)
                        .background(current ? Brand.brandTint : .clear, in: .rect(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
        .card()
        .alert(tr("translateFailed"), isPresented: $failed) {
            Button(tr("close")) {}
        }
        .task {
            // `-startTranslate YES` translates straight away, for screenshots.
            if UserDefaults.standard.bool(forKey: "startTranslate"), canTranslate { translate() }
        }
    }

    private func translate() {
        Task {
            do {
                try await store.translate(recording.id)
                english = true
            } catch {
                failed = true
            }
        }
    }
}
