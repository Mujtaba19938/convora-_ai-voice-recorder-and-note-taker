import SwiftUI
import UniformTypeIdentifiers

/// Every recording, newest first: search, filters, star, folders, and
/// swipe to delete with Undo.
struct HistoryView: View {
    enum Filter: Hashable {
        case all, starred
        case folder(String)
    }

    @Environment(RecordingStore.self) private var store
    @State private var query = ""
    /// `-startDetail <id>` opens a recording, for screenshots.
    @State private var path: [String] = UserDefaults.standard.string(forKey: "startDetail").map { [$0] } ?? []
    @State private var filter = Filter.all
    @State private var renaming: Recording?
    @State private var newName = ""
    @State private var showUndo = false
    @State private var importing = false
    @State private var importFailed = false

    private var items: [Recording] {
        store.search(query).filter { r in
            switch filter {
            case .all: true
            case .starred: r.starred
            case .folder(let name): r.folder == name
            }
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if !store.recordings.isEmpty {
                    filters
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
                ForEach(items) { r in
                    NavigationLink(value: r.id) {
                        RecordingRow(recording: r)
                    }
                    .swipeActions(edge: .trailing) {
                        Button(tr("deleteAction"), systemImage: "trash", role: .destructive) {
                            withAnimation { store.delete(r.id) }
                            showUndo = true
                        }
                    }
                    .swipeActions(edge: .leading) {
                        Button(tr(r.starred ? "unstar" : "star"), systemImage: r.starred ? "star.slash" : "star") {
                            store.toggleStar(r.id)
                        }
                        .tint(.yellow)
                    }
                    .contextMenu { menu(for: r) }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Brand.homeGradient.ignoresSafeArea())
            .overlay {
                if store.recordings.isEmpty {
                    ContentUnavailableView(tr("tabHistory"), systemImage: "waveform", description: Text(tr("historyEmpty")))
                } else if items.isEmpty, !query.isEmpty {
                    ContentUnavailableView.search(text: query)
                }
            }
            .navigationTitle(tr("tabHistory"))
            .searchable(text: $query, prompt: tr("searchHint"))
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button(tr("historyAddVoiceNote"), systemImage: "plus") { importing = true }
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.audio, .movie]) { result in
                guard case .success(let url) = result else { return }
                Task {
                    do { try await store.importAudio(from: url) } catch { importFailed = true }
                }
            }
            .alert(tr("importFailed"), isPresented: $importFailed) {
                Button(tr("close")) {}
            }
            .navigationDestination(for: String.self) { id in
                RecordingDetailView(id: id)
            }
            .alert(tr("renameRecording"), isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField(tr("recordingName"), text: $newName)
                Button(tr("cancel"), role: .cancel) {}
                Button(tr("rename")) {
                    if let r = renaming { store.rename(r.id, to: newName) }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if showUndo, store.lastDeleted != nil {
                    HStack {
                        Text(tr("recordingRemoved"))
                        Spacer()
                        Button(tr("undo")) {
                            withAnimation { store.undoDelete() }
                            showUndo = false
                        }
                        .bold()
                    }
                    .padding()
                    .glassEffect(.regular, in: .capsule)
                    .padding(.horizontal)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .task {
                        try? await Task.sleep(for: .seconds(5))
                        withAnimation { showUndo = false }
                    }
                }
            }
        }
    }

    private var filters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(tr("allRecordings"), .all)
                chip(tr("starred"), .starred, icon: "star.fill")
                ForEach(store.folders, id: \.self) { name in
                    chip(name, .folder(name), icon: "folder")
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 6)
        }
    }

    private func chip(_ title: String, _ value: Filter, icon: String? = nil) -> some View {
        Button {
            filter = value
        } label: {
            HStack(spacing: 4) {
                if let icon { Image(systemName: icon) }
                Text(title)
            }
            .font(.outfit(14, .medium, relativeTo: .subheadline))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .foregroundStyle(filter == value ? .white : Brand.ink)
            .background(filter == value ? Brand.brand : Brand.surfaceCard, in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(filter == value ? .isSelected : [])
    }

    @ViewBuilder
    private func menu(for r: Recording) -> some View {
        Button(tr(r.starred ? "unstar" : "star"), systemImage: "star") { store.toggleStar(r.id) }
        Button(tr("renameRecording"), systemImage: "pencil") {
            newName = r.displayName
            renaming = r
        }
        Menu(tr("moveToFolder"), systemImage: "folder") {
            Button(tr("noFolder")) { store.move(r.id, toFolder: nil) }
            ForEach(store.folders, id: \.self) { name in
                Button(name) { store.move(r.id, toFolder: name) }
            }
        }
        Button(tr("deleteAction"), systemImage: "trash", role: .destructive) {
            store.delete(r.id)
            showUndo = true
        }
    }
}

/// A recording in the list: title, date and length, and its AI status.
struct RecordingRow: View {
    let recording: Recording

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(Brand.brandTint).frame(width: 40, height: 40)
                Image(systemName: recording.video ? "film" : "waveform").foregroundStyle(Brand.brand)
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(recording.displayName)
                        .font(.outfit(16, .medium, relativeTo: .body))
                        .lineLimit(2)
                    if recording.starred {
                        Image(systemName: "star.fill").font(.caption).foregroundStyle(.yellow)
                    }
                }
                Text("\(recording.createdAt.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(Localizer.shared.locale))) · \(clockText(recording.duration))")
                    .font(.outfit(13, relativeTo: .caption))
                    .foregroundStyle(Brand.inkMuted)
                AiStatusLabel(recording: recording)
            }
        }
        .padding(.vertical, 4)
    }
}

/// "Transcribing…", "Summary ready" or "AI failed".
struct AiStatusLabel: View {
    let recording: Recording

    var body: some View {
        switch recording.aiStatus {
        case .transcribing, .rewriting:
            Label(tr("statusTranscribing"), systemImage: "waveform").modifier(StatusStyle(color: Brand.brand))
        case .summarizing:
            Label(tr("statusSummarizing"), systemImage: "sparkles").modifier(StatusStyle(color: Brand.brand))
        case .failed:
            Label(tr("statusFailed"), systemImage: "exclamationmark.triangle").modifier(StatusStyle(color: Brand.recordDot))
        case .done:
            Label(tr("summary"), systemImage: "sparkles").modifier(StatusStyle(color: Brand.inkMuted))
        case .none:
            EmptyView()
        }
    }

    private struct StatusStyle: ViewModifier {
        let color: Color
        func body(content: Content) -> some View {
            content.font(.outfit(12, .medium, relativeTo: .caption2)).foregroundStyle(color)
        }
    }
}
