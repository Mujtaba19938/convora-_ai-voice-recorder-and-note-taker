import SwiftUI
import VoiceGlowKit

/// The green glow behind the chat during a voice message: it follows the
/// voice, then sways while the recordings are read, and lifts as each piece
/// of the answer arrives.
struct AnswerGlow: View {
    /// Whether a voice message is being spoken or answered.
    let active: Bool
    /// How much of the answer is here; each increase lifts the glow.
    let progress: Int
    let voice: VoiceMessage
    @State private var pulse = AnswerPulse()

    /// Still here while it fades out. After that it's taken away, since the
    /// package's animation clock would otherwise keep running unseen.
    @State private var fading = false

    var body: some View {
        ZStack {
            if active || fading {
                VoiceGlow(
                    type: .mobile,
                    levelProvider: { [pulse, voice] in
                        voice.phase == .listening
                            ? VoiceMessage.glow(fromLevel: voice.recorder.level)
                            : pulse.level
                    },
                    active: active,
                    theme: .dark,
                    cornerRadius: 0,
                    options: Self.options
                ) {
                    Color.clear
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: progress) { old, new in
            if new > old { pulse.textArrived() }
        }
        .task(id: active) {
            if active {
                fading = true
            } else {
                try? await Task.sleep(for: .seconds(1))
                if !Task.isCancelled { fading = false }
            }
        }
    }

    /// Convora's greens, held still, without the package's bright line: its
    /// red and blue edges can't be changed. The same as `voice_glow.dart` in
    /// the Android app.
    private static let options: VoiceGlowOptions = {
        var o = VoiceGlowOptions()
        o.colors = [
            VoiceGlowColor(0xC9, 0xFF, 0xE3),
            VoiceGlowColor(0x8F, 0xEB, 0xC0),
            VoiceGlowColor(0xA9, 0xF0, 0xCD),
            VoiceGlowColor(0x9D, 0xB8, 0xAD),
            VoiceGlowColor(0xB4, 0xF7, 0xD3),
            VoiceGlowColor(0x86, 0xB5, 0xA3),
            VoiceGlowColor(0xDF, 0xFF, 0xEE),
        ]
        o.brightness = 1
        o.saturation = 1
        o.hueRange = 0
        o.bandStrength = 0
        return o
    }()
}

/// How high the glow stands. The Android app's `answerLevel` does the same.
@MainActor
final class AnswerPulse {
    private let start = Date.now
    private var arrivedAt = Date.distantPast

    func textArrived() { arrivedAt = .now }

    var level: Double {
        Self.level(at: Date.now.timeIntervalSince(start), sinceText: Date.now.timeIntervalSince(arrivedAt))
    }

    nonisolated static func level(at seconds: Double, sinceText: Double) -> Double {
        let sway = 0.4 + 0.14 * sin(seconds * 1.9) + 0.06 * sin(seconds * 3.1)
        return sway + 0.4 * exp(-max(0, sinceText) / 0.6)
    }
}
