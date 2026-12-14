import SwiftUI

/// The Record tab: a greeting, the big record button, and the week so far.
struct HomeView: View {
    @Environment(AuthService.self) private var auth
    @Environment(RecordingStore.self) private var store
    @Environment(AppRouter.self) private var router
    @State private var recording = false
    @State private var showTodos = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    HomeHeader(
                        name: auth.user?.name,
                        openTodos: store.openTodoCount,
                        onTodos: { showTodos = true },
                        onProfile: { router.tab = "settings" }
                    )
                    VStack(alignment: .leading, spacing: 4) {
                        Text(Self.greeting(Date()))
                            .font(.outfit(17, relativeTo: .headline))
                            .foregroundStyle(Brand.inkMuted)
                        Text(auth.user?.name ?? tr("welcomeToConvora"))
                            .font(.outfit(34, relativeTo: .largeTitle))
                            .foregroundStyle(Brand.headline)
                    }
                    RecordButton { recording = true }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                    WeeklyActivity(recordings: store.recordings)
                }
                .padding(20)
            }
            .background(Brand.homeGradient.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showTodos) {
                TodosView()
            }
            .fullScreenCover(isPresented: $recording) {
                RecorderView()
            }
            .task {
                // `-startRecorder YES` opens the recorder, for screenshots.
                if UserDefaults.standard.bool(forKey: "startRecorder") { recording = true }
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

/// The round microphone button with a soft halo.
struct RecordButton: View {
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(Brand.brand.opacity(0.12))
                    .frame(width: 190, height: 190)
                Circle()
                    .fill(Brand.brand)
                    .frame(width: 124, height: 124)
                    .shadow(color: Brand.brand.opacity(0.35), radius: 24, y: 10)
                Image(systemName: "mic.fill")
                    .font(.system(size: 44, weight: .semibold))
                    .foregroundStyle(.white)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tr("startRecording"))
        .overlay(alignment: .bottom) {
            Text(tr("tapToStart"))
                .font(.outfit(15, .medium, relativeTo: .subheadline))
                .foregroundStyle(Brand.ink)
                .offset(y: 34)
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
        VStack(alignment: .leading, spacing: 14) {
            Label(tr("weeklyActivity"), systemImage: "sparkles")
                .font(.outfit(16, .medium, relativeTo: .headline))
            HStack(spacing: 10) {
                stat("waveform", "\(week.count)", tr("statRecordings"))
                stat("clock", tr("minutesShort", ["minutes": minutes]), tr("statRecorded"))
                stat("doc.text", "\(week.filter { $0.summary != nil }.count)", tr("summary"))
            }
        }
        .card()
    }

    private func stat(_ icon: String, _ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icon).foregroundStyle(Brand.brand)
            Text(value).font(.outfit(24, .medium, relativeTo: .title2))
            Text(label).font(.outfit(13, relativeTo: .caption)).foregroundStyle(Brand.inkMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Brand.surfaceMuted, in: .rect(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}
