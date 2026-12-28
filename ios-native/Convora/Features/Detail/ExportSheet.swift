import SwiftUI
import UIKit

/// Export or share a recording: its summary and/or transcript as a PDF,
/// Word or text file, or the audio itself.
struct ExportSheet: View {
    let recording: Recording
    /// The audio on this phone, if any.
    let audio: URL?
    @Environment(\.dismiss) private var dismiss
    @Environment(UsageData.self) private var usage
    @State private var content: ExportContent
    @State private var format: ExportFormat = .pdf
    @State private var sharing: SharedFile?
    @State private var failed = false

    init(recording: Recording, audio: URL?) {
        self.recording = recording
        self.audio = audio
        _content = State(initialValue: recording.summary == nil ? .transcript : recording.hasTranscript ? .both : .summary)
    }

    private var canExport: Bool { recording.summary != nil || recording.hasTranscript }

    var body: some View {
        NavigationStack {
            Form {
                if canExport {
                    Section(tr("exportInclude")) {
                        Picker(tr("exportInclude"), selection: $content) {
                            if recording.summary != nil { Text(tr("summary")).tag(ExportContent.summary) }
                            if recording.hasTranscript { Text(tr("transcript")).tag(ExportContent.transcript) }
                            if recording.summary != nil && recording.hasTranscript {
                                Text(tr("exportBoth")).tag(ExportContent.both)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }
                    Section(tr("exportFormat")) {
                        Picker(tr("exportFormat"), selection: $format) {
                            ForEach(ExportFormat.allCases) { Text(tr($0.titleKey)).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }
                    Section {
                        Button(tr("share"), systemImage: "square.and.arrow.up") { export() }
                            .bold()
                    }
                }
                if let audio {
                    Section {
                        Button(tr("shareAudio"), systemImage: "waveform") { sharing = SharedFile(url: audio, what: .sharedAudio) }
                    }
                }
            }
            .navigationTitle(tr("exportShare"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("close")) { dismiss() }
                }
            }
            .alert(tr("exportFailed"), isPresented: $failed) {
                Button(tr("close")) {}
            }
            .sheet(item: $sharing) { file in
                ActivityView(items: [file.url]) { usage.count(.exported(file.what)) }
                    .presentationDetents([.medium, .large])
                    .ignoresSafeArea()
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func export() {
        let subtitle = "\(recording.createdAt.formatted(Date.FormatStyle(date: .long, time: .shortened).locale(Localizer.shared.locale))) · \(clockText(recording.duration))"
        let doc = ExportDocument(recording, content: content, subtitle: subtitle)
        do {
            sharing = SharedFile(url: try Exporter.write(doc, format), what: .document)
        } catch {
            failed = true
        }
    }
}

struct SharedFile: Identifiable {
    let url: URL
    let what: UsageExport
    var id: URL { url }
}

/// The system share sheet.
struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]
    /// Called when something was shared, not when the sheet was closed.
    var onShared: () -> Void = {}

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        controller.completionWithItemsHandler = { _, completed, _, _ in
            if completed { onShared() }
        }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
