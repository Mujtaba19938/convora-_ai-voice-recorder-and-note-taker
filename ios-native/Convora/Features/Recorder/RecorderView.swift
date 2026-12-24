import SwiftUI
import VoiceGlowKit

/// The recorder, full screen: time, a live level, and Pause / Mark / Stop.
struct RecorderView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(RecordingStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @State private var recorder = Recorder()
    @State private var showConsent = false
    @State private var confirmDiscard = false
    @State private var denied = false
    @State private var levels: [Double] = Array(repeating: 0, count: 32)

    var body: some View {
        NavigationStack {
            VStack(spacing: 28) {
                Spacer()
                Text(tr(recorder.state == .paused ? "paused" : "recordingNow"))
                    .font(.outfit(15, .medium, relativeTo: .subheadline))
                    .foregroundStyle(recorder.state == .paused ? Brand.inkMuted : Brand.recordDot)
                Text(clockText(recorder.elapsed))
                    .font(.outfit(64, .regular, relativeTo: .largeTitle).monospacedDigit())
                    .foregroundStyle(Brand.ink)
                    .contentTransition(.numericText())
                LevelBars(levels: levels)
                    .frame(height: 80)
                    .padding(.horizontal, 24)
                if !recorder.marks.isEmpty {
                    Text(tr("marksCount", ["count": recorder.marks.count]))
                        .font(.outfit(14, relativeTo: .footnote))
                        .foregroundStyle(Brand.inkMuted)
                }
                if let error = recorder.errorMessage {
                    Text(error).foregroundStyle(Brand.recordDot).multilineTextAlignment(.center)
                }
                if denied {
                    VStack(spacing: 8) {
                        Text("Convora needs the microphone to record.")
                        Button(tr("openSettings")) {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }
                    }
                }
                Spacer()
                HStack(spacing: 14) {
                    Button {
                        recorder.state == .paused ? recorder.resume() : recorder.pause()
                    } label: {
                        Label(
                            tr(recorder.state == .paused ? "resume" : "pause"),
                            systemImage: recorder.state == .paused ? "play.fill" : "pause.fill"
                        )
                    }
                    .buttonStyle(.glass)
                    Button {
                        recorder.mark()
                    } label: {
                        Label(tr("markMoment"), systemImage: "flag.fill")
                    }
                    .buttonStyle(.glass)
                    .accessibilityHint(tr("markMomentHint"))
                    Button {
                        save()
                    } label: {
                        Label(tr("stop"), systemImage: "stop.fill")
                    }
                    .buttonStyle(.glassProminent)
                    .tint(Brand.recordDot)
                }
                .controlSize(.large)
                .disabled(recorder.state == .idle)
                .sensoryFeedback(.selection, trigger: recorder.marks.count)
            }
            .padding(24)
            .frame(maxWidth: .infinity)
            .background { glow }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("cancel"), systemImage: "xmark") {
                        if recorder.elapsed > 3 { confirmDiscard = true } else { discard() }
                    }
                }
            }
            .confirmationDialog(tr("cancel"), isPresented: $confirmDiscard, titleVisibility: .hidden) {
                Button(tr("deleteAction"), role: .destructive) { discard() }
                Button(tr("save")) { save() }
            }
            .alert(tr("consentTitle"), isPresented: $showConsent) {
                Button(tr("consentOk")) {
                    settings.consentShown = true
                    Task { await begin() }
                }
            } message: {
                Text(tr("consentBody"))
            }
            .task {
                if settings.consentShown { await begin() } else { showConsent = true }
            }
            .onChange(of: recorder.level) { _, level in
                levels.removeFirst()
                levels.append(level)
            }
        }
    }

    /// The background, with a glow that rises with the voice.
    ///
    /// It follows the recorder's own level. The package's `VoiceMeter` would
    /// open the microphone a second time and change the audio session under
    /// the recording.
    private var glow: some View {
        VoiceGlow(
            type: .mobile,
            levelProvider: { Recorder.glowLevel(recorder.level) },
            active: recorder.state == .recording,
            theme: .dark,
            cornerRadius: 55
        ) {
            Brand.recordingGradient
        }
        .ignoresSafeArea()
    }

    private func begin() async {
        guard recorder.state == .idle else { return }
        guard await recorder.requestPermission() else {
            denied = true
            return
        }
        recorder.start(to: store.newAudioURL(), reduceNoise: settings.reduceRoomNoise)
    }

    private func save() {
        if let result = recorder.stop(), result.duration >= 1 {
            store.add(audio: result.url, duration: result.duration, marks: result.marks)
        }
        dismiss()
    }

    private func discard() {
        recorder.discard()
        dismiss()
    }
}

/// The recent levels as rounded bars, newest on the trailing side.
struct LevelBars: View {
    let levels: [Double]

    var body: some View {
        HStack(alignment: .center, spacing: 4) {
            ForEach(levels.indices, id: \.self) { i in
                Capsule()
                    .fill(Brand.brand.opacity(0.35 + levels[i] * 0.65))
                    .frame(maxWidth: .infinity)
                    .frame(height: 6 + levels[i] * 74)
            }
        }
        .animation(.easeOut(duration: 0.12), value: levels)
        .accessibilityHidden(true)
    }
}
