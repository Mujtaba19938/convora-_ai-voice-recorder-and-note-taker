import SwiftUI

/// The Record tab, laid out as in the Android app: the header and greeting
/// at the top, the record button with a waveform either side in the middle,
/// and the week's activity at the bottom, above the tab bar.
struct HomeView: View {
    @Environment(AuthService.self) private var auth
    @Environment(RecordingStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(TodoStore.self) private var todos
    var body: some View {
        // The recorder and to-dos open from the router, so links from the
        // widget and Control Center can open them too.
        @Bindable var router = router
        NavigationStack {
            GeometryReader { geo in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        HomeHeader(
                            name: auth.user?.name,
                            openTodos: todos.openCount,
                            onTodos: { router.showTodos = true },
                            onProfile: { router.tab = "settings" }
                        )
                        .padding(.top, 8)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(Self.greeting(Date()))
                                .font(.outfit(17, relativeTo: .headline))
                                .foregroundStyle(Brand.ink)
                            Text(auth.user?.name ?? tr("welcomeToConvora"))
                                .font(.outfit(34, .medium, relativeTo: .largeTitle))
                                .foregroundStyle(Brand.ink)
                        }
                        .padding(.top, 28)
                        Spacer(minLength: 32)
                        RecordCall { router.recording = true }
                        Spacer(minLength: 32)
                        WeeklyActivity(recordings: store.recordings)
                            .padding(.bottom, 8)
                    }
                    .padding(.horizontal, 20)
                    // Fills the screen, so the card sits at the bottom and
                    // the button in the middle; scrolls with large text.
                    .frame(minHeight: geo.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .background(Brand.homeGradient.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $router.showTodos) {
                // Sheets don't inherit the app's direction: set it again.
                TodosView().environment(\.layoutDirection, Localizer.shared.layoutDirection)
            }
            .fullScreenCover(isPresented: $router.recording) {
                RecorderView().environment(\.layoutDirection, Localizer.shared.layoutDirection)
            }
            .task {
                // `-startRecorder YES` opens the recorder, for screenshots.
                if UserDefaults.standard.bool(forKey: "startRecorder") { router.recording = true }
                // `-startTodos YES` opens the to-dos, for screenshots.
                if UserDefaults.standard.bool(forKey: "startTodos") { router.showTodos = true }
            }
        }
    }

    static func greeting(_ now: Date) -> String {
        switch Calendar.current.component(.hour, from: now) {
        case 5..<12: tr("goodMorning")
        case 12..<17: tr("goodAfternoon")
        default: tr("goodEvening")
        }
    }
}

/// The record button between two waveforms, and "Tap to start" under it.
struct RecordCall: View {
    var action: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                StaticWaveform(seed: 7, fadeLeading: true)
                RecordButton(action: action)
                StaticWaveform(seed: 13, fadeLeading: false)
            }
            Text(tr("tapToStart"))
                .font(.outfit(16, .medium, relativeTo: .subheadline))
                .foregroundStyle(Brand.ink)
        }
        .frame(maxWidth: .infinity)
    }
}

/// The round microphone button in its pale ring.
struct RecordButton: View {
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(Brand.surfaceCard.opacity(0.6))
                    .overlay(Circle().strokeBorder(Brand.surfaceCard, lineWidth: 1.5))
                    .shadow(color: Brand.brand.opacity(0.12), radius: 24)
                    .frame(width: 96, height: 96)
                Circle()
                    .fill(Brand.brand)
                    .frame(width: 58, height: 58)
                Image(systemName: "mic.fill")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(.white)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tr("startRecording"))
    }
}

/// A still waveform, as on Android's Record tab: bars of random height in a
/// gentle hump, fading out towards the outer edge.
struct StaticWaveform: View {
    let seed: UInt64
    /// Whether the leading edge fades (the waveform left of the button).
    let fadeLeading: Bool
    var bars = 22
    var height: CGFloat = 64

    var body: some View {
        let levels = Self.levels(bars, seed: seed)
        let ink = Brand.ink
        let bars = bars
        let fadeLeading = fadeLeading
        Canvas { context, size in
            let step = size.width / CGFloat(bars)
            let width: CGFloat = 2
            for (i, level) in levels.enumerated() {
                let x = step * (CGFloat(i) + 0.5)
                let h = max(4, level * size.height)
                let rect = CGRect(x: x - width / 2, y: (size.height - h) / 2, width: width, height: h)
                // 0 at the faded edge, 1 by the button.
                let t = Double(i) / Double(max(bars - 1, 1))
                let fade = fadeLeading ? t : 1 - t
                context.fill(
                    Path(roundedRect: rect, cornerRadius: width / 2),
                    with: .color(ink.opacity(0.55 * (0.25 + 0.75 * fade)))
                )
            }
        }
        .frame(height: height)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    /// The same shape every time for a seed.
    static func levels(_ n: Int, seed: UInt64) -> [Double] {
        var state = seed &* 6364136223846793005 &+ 1442695040888963407
        func next() -> Double {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Double(state >> 33) / Double(UInt64(1) << 31)
        }
        return (0..<n).map { i in
            let envelope = 0.45 + 0.55 * sin(.pi * (Double(i) + 0.5) / Double(n))
            return (0.25 + next() * 0.75) * envelope
        }
    }
}

/// Recordings, minutes and summaries in the last seven days.
struct WeeklyActivity: View {
    let recordings: [Recording]

    var body: some View {
        let weekAgo = Date().addingTimeInterval(-7 * 24 * 3600)
        let week = recordings.filter { $0.createdAt >= weekAgo }
        let minutes = Int(week.reduce(0) { $0 + $1.duration } / 60)
        VStack(alignment: .leading, spacing: 12) {
            Label(tr("weeklyActivity"), systemImage: "sparkles")
                .font(.outfit(17, .medium, relativeTo: .headline))
                .foregroundStyle(Brand.ink)
                .padding(.horizontal, 6)
            HStack(spacing: 8) {
                stat("waveform", "\(week.count)", tr("statRecordings"))
                stat("clock", tr("minutesShort", ["minutes": minutes]), tr("statRecorded"))
                stat("doc.text", "\(week.filter { $0.summary != nil }.count)", tr("summaries"))
            }
        }
        .padding(10)
        .padding(.top, 6)
        .background(Brand.surfaceCard.opacity(0.6), in: .rect(cornerRadius: 26))
        .overlay(RoundedRectangle(cornerRadius: 26).strokeBorder(Brand.surfaceCard.opacity(0.8)))
    }

    private func stat(_ icon: String, _ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Brand.ink)
                .frame(width: 30, height: 30)
                .background(Brand.surfaceCard, in: .circle)
                .padding(.bottom, 14)
            Text(value).font(.outfit(24, .medium, relativeTo: .title2)).foregroundStyle(Brand.ink)
            Text(label).font(.outfit(14, relativeTo: .caption)).foregroundStyle(Brand.inkMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Brand.surfaceMuted.opacity(0.85), in: .rect(cornerRadius: 20))
        .accessibilityElement(children: .combine)
    }
}
