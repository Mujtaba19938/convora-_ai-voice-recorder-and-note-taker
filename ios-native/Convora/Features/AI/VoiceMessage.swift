import Foundation
import Observation

/// A question asked by voice: records it, turns it into text and hands that
/// to the chat. The sound is deleted afterwards. The Android app's
/// `voice_message.dart` does the same.
@Observable
final class VoiceMessage {
    enum Phase: Equatable {
        /// No voice message: the text box shows.
        case idle
        case listening
        /// It's being turned into text.
        case transcribing
        /// That didn't work; it can be tried again.
        case failed(String)
        /// The AI is answering it.
        case answering
    }

    /// Long enough for any question; it's sent by itself then.
    static let maxLength: TimeInterval = 120
    /// Shorter than this is a slip of the finger: it isn't sent, so it
    /// doesn't count towards the plan either.
    static let minLength: TimeInterval = 0.7

    private(set) var phase: Phase = .idle
    let recorder = Recorder()

    /// The sound to try again with; nil when there was nothing in it.
    private(set) var file: URL?
    private var length: TimeInterval = 0
    private var task: Task<Void, Never>?
    private var starting = false

    var isActive: Bool { phase != .idle }

    var glows: Bool {
        switch phase {
        case .listening, .transcribing, .answering: true
        case .idle, .failed: false
        }
    }

    /// Starts listening; false when the microphone isn't allowed.
    func start() async -> Bool {
        guard !starting else { return true }
        switch phase {
        case .idle, .failed: break
        case .listening, .transcribing, .answering: return true
        }
        starting = true
        defer { starting = false }
        guard await recorder.requestPermission() else { return false }
        deleteFile()
        let url = FileManager.default.temporaryDirectory
            .appending(path: "voice_\(UUID().uuidString).m4a")
        recorder.start(to: url)
        phase = recorder.state == .recording
            ? .listening
            : .failed(recorder.errorMessage ?? tr("somethingWentWrong"))
        return true
    }

    /// Stops listening and asks [chat] what was said.
    func send(to chat: ChatStore, ai: any AIProcessing, language: String?) {
        guard phase == .listening, let recorded = recorder.stop() else { return }
        length = recorded.duration
        file = recorded.url
        guard length >= Self.minLength else {
            deleteFile()
            phase = .failed(tr("voiceNothingHeard"))
            return
        }
        transcribe(for: chat, ai: ai, language: language)
    }

    /// Tries the same sound again.
    func retry(for chat: ChatStore, ai: any AIProcessing, language: String?) {
        guard case .failed = phase, file != nil else { return }
        transcribe(for: chat, ai: ai, language: language)
    }

    private func transcribe(for chat: ChatStore, ai: any AIProcessing, language: String?) {
        guard let file else { return }
        phase = .transcribing
        let length = length
        task = Task {
            do {
                let heard = try await ai.transcribe(file: file, language: language, duration: length, question: true)
                guard !Task.isCancelled else { return }
                deleteFile()
                let text = heard.text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else {
                    phase = .failed(tr("voiceNothingHeard"))
                    return
                }
                phase = .answering
                chat.send(text)
                // Nothing to wait for, e.g. another answer was still arriving.
                if !chat.streaming { phase = .idle }
            } catch {
                guard !Task.isCancelled else { return }
                phase = .failed((error as? APIError)?.message ?? tr("errAiFailed"))
            }
        }
    }

    /// The answer is complete, or failed.
    func answerEnded() {
        if phase == .answering { phase = .idle }
    }

    /// Gives up on a message that isn't sent yet; an answer goes on.
    func leave() {
        guard isActive, phase != .answering else { return }
        task?.cancel()
        task = nil
        if recorder.state != .idle { recorder.discard() }
        deleteFile()
        phase = .idle
    }

    private func deleteFile() {
        if let file { try? FileManager.default.removeItem(at: file) }
        file = nil
    }

    /// How strongly the glow shows a level of the recorder's meter, which is
    /// the average loudness on a scale made for bars: back to loudness, times
    /// the gain the glow was tuned with.
    nonisolated static func glow(fromLevel level: Double) -> Double {
        guard level > 0 else { return 0 }
        return min(1, pow(10, (level * 50 - 50) / 20) * 15.5)
    }
}
