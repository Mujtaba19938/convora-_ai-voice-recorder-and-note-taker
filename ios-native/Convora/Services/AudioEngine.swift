import AVFoundation
import Observation

/// Records the microphone to AAC (.m4a), with pause, a live level and
/// marked moments.
@MainActor
@Observable
final class Recorder: NSObject, AVAudioRecorderDelegate {
    enum State: Equatable { case idle, recording, paused }

    private(set) var state: State = .idle {
        didSet { Self.isRecordingNow = state != .idle }
    }

    /// Whether any recorder is running, so the app lock leaves it be.
    static var isRecordingNow = false

    private(set) var elapsed: TimeInterval = 0
    /// 0…1, for the level meter.
    private(set) var level: Double = 0
    private(set) var marks: [TimeInterval] = []
    private(set) var errorMessage: String?

    private var recorder: AVAudioRecorder?
    private var timer: Timer?

    /// Asks for the microphone; true when allowed.
    func requestPermission() async -> Bool {
        await AVAudioApplication.requestRecordPermission()
    }

    /// The session mode for a recording: voice chat turns on iPhone's
    /// voice processing (noise suppression and echo cancelling).
    nonisolated static func sessionMode(reduceNoise: Bool) -> AVAudioSession.Mode {
        reduceNoise ? .voiceChat : .default
    }

    func start(to url: URL, reduceNoise: Bool = false) {
        errorMessage = nil
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(
                .playAndRecord,
                mode: Self.sessionMode(reduceNoise: reduceNoise),
                options: [.defaultToSpeaker, .allowBluetoothHFP]
            )
            try session.setActive(true)
            let settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 44_100,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 64_000,
            ]
            let r = try AVAudioRecorder(url: url, settings: settings)
            r.delegate = self
            r.isMeteringEnabled = true
            guard r.record() else { throw CocoaError(.fileWriteUnknown) }
            recorder = r
            marks = []
            elapsed = 0
            state = .recording
            startTimer()
        } catch {
            errorMessage = tr("recErrStart", ["error": error.localizedDescription])
            state = .idle
        }
    }

    func pause() {
        recorder?.pause()
        state = .paused
        level = 0
    }

    func resume() {
        recorder?.record()
        state = .recording
    }

    func mark() {
        guard state != .idle else { return }
        marks.append(elapsed)
    }

    /// Stops and returns the file and its length.
    func stop() -> (url: URL, duration: TimeInterval, marks: [TimeInterval])? {
        guard let r = recorder else { return nil }
        let duration = r.currentTime > 0 ? r.currentTime : elapsed
        r.stop()
        finish()
        return (r.url, duration, marks)
    }

    /// Stops and throws the recording away.
    func discard() {
        recorder?.stop()
        recorder?.deleteRecording()
        finish()
    }

    private func finish() {
        timer?.invalidate()
        timer = nil
        recorder = nil
        state = .idle
        level = 0
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    private func tick() {
        guard let r = recorder, state == .recording else { return }
        elapsed = r.currentTime
        r.updateMeters()
        // -50 dB (quiet) … 0 dB (loud) to 0…1.
        let power = Double(r.averagePower(forChannel: 0))
        level = max(0, min(1, (power + 50) / 50))
    }

    /// How strongly the recorder's glow shows a `level`: back from decibels
    /// to plain loudness, times the gain the glow was tuned with.
    nonisolated static func glowLevel(_ level: Double) -> Double {
        level <= 0 ? 0 : min(1, pow(10, (level * 50 - 50) / 20) * 15.5)
    }

    nonisolated func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: Error?) {
        let text = error?.localizedDescription ?? ""
        Task { @MainActor in
            self.errorMessage = tr("recErrRecorder", ["error": text])
        }
    }
}

/// Plays a recording, with its position for the transcript and marks.
@MainActor
@Observable
final class Player: NSObject, AVAudioPlayerDelegate {
    private(set) var isPlaying = false
    private(set) var position: TimeInterval = 0
    private(set) var duration: TimeInterval = 0
    private(set) var loadedURL: URL?

    private var player: AVAudioPlayer?
    private var timer: Timer?

    func load(_ url: URL) {
        guard url != loadedURL else { return }
        stop()
        player = try? AVAudioPlayer(contentsOf: url)
        player?.delegate = self
        player?.prepareToPlay()
        duration = player?.duration ?? 0
        position = 0
        loadedURL = url
    }

    func toggle() {
        isPlaying ? pause() : play()
    }

    func play(from time: TimeInterval? = nil) {
        guard let player else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        try? AVAudioSession.sharedInstance().setActive(true)
        if let time { player.currentTime = max(0, min(time, player.duration)) }
        player.play()
        isPlaying = true
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let player = self.player else { return }
                self.position = player.currentTime
            }
        }
    }

    func pause() {
        player?.pause()
        isPlaying = false
        timer?.invalidate()
    }

    func seek(to time: TimeInterval) {
        player?.currentTime = time
        position = time
    }

    func stop() {
        player?.stop()
        isPlaying = false
        timer?.invalidate()
        position = 0
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.isPlaying = false
            self.timer?.invalidate()
            self.position = 0
        }
    }
}
