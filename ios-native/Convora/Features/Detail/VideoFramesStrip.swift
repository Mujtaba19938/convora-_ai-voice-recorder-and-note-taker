import SwiftUI
import UIKit

/// The stills taken from a video, in time order, each with its time; a tap
/// plays the sound from there.
struct VideoFramesStrip: View {
    let frames: [VideoFrame]
    let folder: URL
    var onPlay: (TimeInterval) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(tr("videoFrames"), systemImage: "film")
                .font(.outfit(16, .semibold, relativeTo: .headline))
                .foregroundStyle(Brand.headline)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(frames, id: \.self) { frame in
                        Button { onPlay(frame.at) } label: { tile(frame) }
                            .buttonStyle(.plain)
                            .accessibilityLabel(tr("videoFrameAt", ["time": clockText(frame.at)]))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func tile(_ frame: VideoFrame) -> some View {
        ZStack(alignment: .bottomLeading) {
            if let image = UIImage(contentsOfFile: folder.appending(path: frame.file).path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "film").foregroundStyle(Brand.inkMuted)
            }
            Text(clockText(frame.at))
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.white)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(.black.opacity(0.7), in: .capsule)
                .padding(5)
        }
        .frame(width: 140, height: 84)
        .background(Brand.surfaceMuted)
        .clipShape(.rect(cornerRadius: 12))
        // The time reads left to right in every language.
        .environment(\.layoutDirection, .leftToRight)
    }
}
