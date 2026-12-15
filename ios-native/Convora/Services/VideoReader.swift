import AVFoundation
import UIKit

/// What a video file holds.
struct VideoProbe: Equatable, Sendable {
    var duration: TimeInterval
    var hasVideo: Bool
    var hasAudio: Bool
}

/// A still from a video: when it was taken, and the JPEG.
struct VideoStill: Sendable {
    var at: TimeInterval
    var jpeg: Data
}

/// Reads videos: their length, their sound and stills. Swapped in tests.
protocol VideoReading {
    /// What [url] holds; nil when it can't be read.
    func probe(_ url: URL) async -> VideoProbe?
    /// Writes [url]'s sound to [out] as mono AAC, 48 kbps, in an .m4a.
    func audio(from url: URL, to out: URL) async throws
    /// Stills at [times], at most 768 pixels across; ones that can't be
    /// read are left out.
    func stills(from url: URL, at times: [TimeInterval]) async -> [VideoStill]
}

/// When to take stills from a video [duration] seconds long: about one a
/// minute, at least 4 and at most 12, each in the middle of its stretch.
/// The same rule as the Android app's `videoFrameTimes`.
func videoFrameTimes(_ duration: TimeInterval) -> [TimeInterval] {
    guard duration > 0 else { return [] }
    let count = min(max(Int((duration / 60).rounded(.up)), 4), maxVideoFrames)
    return (0..<count).map { (Double($0) + 0.5) * duration / Double(count) }
}

let maxVideoFrames = 12

/// Apple's own decoders and encoders.
struct AVVideoReader: VideoReading {
    func probe(_ url: URL) async -> VideoProbe? {
        let asset = AVURLAsset(url: url)
        guard let duration = try? await asset.load(.duration).seconds, duration.isFinite,
              let video = try? await asset.loadTracks(withMediaType: .video),
              let audio = try? await asset.loadTracks(withMediaType: .audio) else { return nil }
        return VideoProbe(duration: duration, hasVideo: !video.isEmpty, hasAudio: !audio.isEmpty)
    }

    func audio(from url: URL, to out: URL) async throws {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else {
            throw CocoaError(.fileReadCorruptFile)
        }
        try? FileManager.default.removeItem(at: out)
        let reader = try AVAssetReader(asset: asset)
        // Decoded to 16-bit PCM, mixed down to one channel at 44.1 kHz.
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 44_100,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ])
        reader.add(output)
        let writer = try AVAssetWriter(outputURL: out, fileType: .m4a)
        let input = AVAssetWriterInput(mediaType: .audio, outputSettings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 44_100,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 48_000,
        ])
        input.expectsMediaDataInRealTime = false
        writer.add(input)
        guard reader.startReading(), writer.startWriting() else {
            throw reader.error ?? writer.error ?? CocoaError(.fileWriteUnknown)
        }
        writer.startSession(atSourceTime: .zero)
        let pump = AudioPump(reader: reader, output: output, writer: writer, input: input)
        try await pump.run()
    }

    func stills(from url: URL, at times: [TimeInterval]) async -> [VideoStill] {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 768, height: 768)
        // Near enough is fine, and much faster than the exact frame.
        generator.requestedTimeToleranceBefore = CMTime(seconds: 2, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 2, preferredTimescale: 600)
        var out: [VideoStill] = []
        for t in times {
            guard let image = try? await generator.image(at: CMTime(seconds: t, preferredTimescale: 600)).image,
                  let jpeg = UIImage(cgImage: image).jpegData(compressionQuality: 0.72) else { continue }
            out.append(VideoStill(at: t, jpeg: jpeg))
        }
        return out
    }
}

/// Moves samples from the reader to the writer on its own queue, as
/// AVAssetWriterInput asks.
private nonisolated final class AudioPump: @unchecked Sendable {
    private let reader: AVAssetReader
    private let output: AVAssetReaderTrackOutput
    private let writer: AVAssetWriter
    private let input: AVAssetWriterInput
    private let queue = DispatchQueue(label: "com.convora.video-audio")

    init(reader: AVAssetReader, output: AVAssetReaderTrackOutput, writer: AVAssetWriter, input: AVAssetWriterInput) {
        self.reader = reader
        self.output = output
        self.writer = writer
        self.input = input
    }

    func run() async throws {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            input.requestMediaDataWhenReady(on: queue) { [self] in
                while input.isReadyForMoreMediaData {
                    if let sample = output.copyNextSampleBuffer() {
                        if !input.append(sample) {
                            reader.cancelReading()
                            input.markAsFinished()
                            let error = writer.error ?? CocoaError(.fileWriteUnknown)
                            writer.cancelWriting()
                            done.resume(throwing: error)
                            return
                        }
                    } else {
                        input.markAsFinished()
                        if reader.status == .failed {
                            writer.cancelWriting()
                            done.resume(throwing: reader.error ?? CocoaError(.fileReadCorruptFile))
                            return
                        }
                        writer.finishWriting { [self] in
                            if writer.status == .completed {
                                done.resume()
                            } else {
                                done.resume(throwing: writer.error ?? CocoaError(.fileWriteUnknown))
                            }
                        }
                        return
                    }
                }
            }
        }
    }
}
