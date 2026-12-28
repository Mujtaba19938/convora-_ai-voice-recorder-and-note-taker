import SwiftUI

@main
struct ConvoraApp: App {
    @State private var auth: AuthService
    @State private var settings: AppSettings
    @State private var store: RecordingStore
    @State private var chat: ChatStore
    @State private var todos: TodoStore
    @State private var backup: BackupStore
    @State private var chatBackup: ChatBackup
    @State private var lock: AppLock
    @State private var usage: UsageData
    @State private var localizer = Localizer.shared

    /// `-demo` (UI tests, screenshots): sample recordings, no account, and
    /// AI answers made up on the phone instead of the server's.
    private let demo = ProcessInfo.processInfo.arguments.contains("-demo")

    init() {
        AppFonts.register()
        let demo = ProcessInfo.processInfo.arguments.contains("-demo")
        let auth = AuthService()
        let settings = AppSettings(defaults: demo ? UserDefaults(suiteName: "demo") ?? .standard : .standard)
        let api = ConvoraAPI(token: { await auth.token() })
        // `-askUsage YES` shows the usage data question, for screenshots.
        let demoAsks = demo && UserDefaults.standard.bool(forKey: "askUsage")
        if demoAsks { settings.shareUsage = nil }
        let sender: (any UsageSending)? = demo ? (demoAsks ? SilentUsageSender() : nil) : PostHogSender()
        let usage = UsageData(settings: settings, sender: sender)
        _usage = State(initialValue: usage)
        let store = RecordingStore(
            folder: demo ? DemoData.folder() : nil,
            ai: demo ? DemoAI() : api,
            settings: settings,
            usage: usage
        )
        if demo { DemoData.seed(store) }
        _auth = State(initialValue: auth)
        _settings = State(initialValue: settings)
        _store = State(initialValue: store)
        let chat = ChatStore(store: store)
        if demo { DemoData.seedChats(chat) }
        _chat = State(initialValue: chat)
        _chatBackup = State(initialValue: ChatBackup(chat: chat, cloud: demo ? nil : api))
        let todos = TodoStore(store: store, settings: settings, notifier: demo ? SilentNotifier() : SystemNotifier())
        if demo {
            // A to-do typed in, due today, for screenshots.
            todos.add(text: "Call the printer about launch flyers", due: Calendar.current.date(bySettingHour: 16, minute: 30, second: 0, of: Date()), hasTime: true, repeats: .none)
            todos.add(text: "Team standup", due: Calendar.current.date(bySettingHour: 9, minute: 30, second: 0, of: Date()), hasTime: true, repeats: .weekdays)
        }
        _todos = State(initialValue: todos)
        _backup = State(initialValue: BackupStore(store: store, cloud: demo ? nil : api))
        // `-startLocked YES` shows the lock screen, for screenshots.
        let startLocked = demo && UserDefaults.standard.bool(forKey: "startLocked")
        _lock = State(initialValue: startLocked
            ? AppLock(settings: settings, auth: NeverUnlocks(), locked: true)
            : AppLock(settings: settings))
    }

    var body: some Scene {
        WindowGroup {
            LockGate {
                RootView(demo: demo)
            }
                .environment(lock)
                .environment(backup)
                .environment(auth)
                .environment(settings)
                .environment(store)
                .environment(chat)
                .environment(todos)
                .environment(usage)
                .onChange(of: store.recordings) {
                    todos.sync()
                    backup.changed()
                }
                .onChange(of: localizer.choice) { todos.sync() }
                .onChange(of: auth.user?.id) { _, id in
                    Task { await backup.signedIn(as: id) }
                    Task { await chatBackup.signedIn(as: id) }
                }
                .onChange(of: settings.autoReminders) { todos.sync() }
                .onChange(of: settings.reminderLeadMinutes) { todos.sync() }
                .onChange(of: settings.morningSummary) { todos.sync() }
                .onChange(of: settings.morningSummaryMinutes) { todos.sync() }
                .task {
                    usage.count(.appOpened)
                    if !demo {
                        todos.sync()
                        async let chats: Void = chatBackup.signedIn(as: auth.user?.id)
                        await backup.signedIn(as: auth.user?.id)
                        await chats
                    }
                }
                .environment(localizer)
                .environment(\.layoutDirection, localizer.isRightToLeft ? .rightToLeft : .leftToRight)
                .environment(\.locale, localizer.locale)
                .tint(Brand.brand)
        }
    }
}

/// Sign-in first, then the app. People already signed in are asked about
/// usage data once, on the way in.
struct RootView: View {
    @Environment(AuthService.self) private var auth
    @Environment(UsageData.self) private var usage
    @Environment(\.scenePhase) private var phase
    let demo: Bool
    /// The app is showing, or a link wants it: the question waits for the
    /// next launch.
    @State private var entered = false

    var body: some View {
        Group {
            if !auth.isSignedIn && !demo {
                WelcomeView()
            } else if usage.shouldAsk && !entered && IntentInbox.pending == nil {
                UsageQuestionView(newHere: false)
                    // One-tap recording and shared files never wait for an
                    // answer: `MainTabs` opens what's in the inbox.
                    .onOpenURL { url in
                        IntentInbox.pending = url
                        entered = true
                    }
                    .onReceive(NotificationCenter.default.publisher(for: IntentInbox.notification)) { _ in
                        entered = true
                    }
            } else {
                MainTabs()
                    .onAppear { entered = true }
            }
        }
        .onChange(of: phase) { _, phase in
            switch phase {
            case .background: usage.left()
            case .active: usage.returned()
            default: break
            }
        }
    }
}

/// The five sections, in the system tab bar: Liquid Glass on iOS 26.
struct MainTabs: View {
    /// The tab to open on; `-startTab history` (a launch argument) for
    /// screenshots.
    @State private var router = AppRouter(tab: UserDefaults.standard.string(forKey: "startTab") ?? "record")

    var body: some View {
        TabView(selection: $router.tab) {
            Tab(tr("tabRecord"), systemImage: "record.circle", value: "record") {
                HomeView()
            }
            Tab(tr("tabHistory"), systemImage: "clock.arrow.circlepath", value: "history") {
                HistoryView()
            }
            Tab(tr("tabCalendar"), systemImage: "calendar", value: "calendar") {
                CalendarView()
            }
            Tab(tr("tabAi"), systemImage: "sparkles", value: "ai") {
                AIView()
            }
            Tab(tr("tabSettings"), systemImage: "gearshape", value: "settings") {
                SettingsView()
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .environment(router)
        .onOpenURL { open($0) }
        .onReceive(NotificationCenter.default.publisher(for: IntentInbox.notification)) { _ in
            if let url = IntentInbox.take() { open(url) }
        }
        .onAppear {
            if let url = IntentInbox.take() { open(url) }
        }
        .alert(tr("importFailed"), isPresented: $importFailed) {
            Button(tr("close")) {}
        }
    }

    @Environment(RecordingStore.self) private var store
    @State private var importFailed = false

    /// Links from the widget and Control Center, and audio files shared
    /// from other apps.
    private func open(_ url: URL) {
        if url.isFileURL {
            router.tab = "history"
            Task {
                do {
                    try await store.importAudio(from: url)
                } catch {
                    importFailed = true
                }
                // Files handed over by other apps are copies in our Inbox.
                if url.path.contains("/Inbox/") { try? FileManager.default.removeItem(at: url) }
            }
            return
        }
        guard url.scheme == "convora" else { return }
        switch url.host {
        case "record":
            router.tab = "record"
            if !Recorder.isRecordingNow { router.recording = true }
        case "todos":
            router.tab = "record"
            router.showTodos = true
        default:
            break
        }
    }
}

/// Which tab is showing; other screens can switch it (the profile button
/// opens Settings).
@Observable
final class AppRouter {
    var tab: String
    /// The recorder is open.
    var recording = false
    /// The to-dos sheet is open.
    var showTodos = false

    init(tab: String) {
        self.tab = tab
    }
}

/// A section the native app doesn't have yet (stage 2 and 3).
struct ComingSoonView: View {
    let title: String
    let systemImage: String

    var body: some View {
        NavigationStack {
            ContentUnavailableView {
                Label(title, systemImage: systemImage)
            } description: {
                Text("Coming in the next stage of the native iPhone app.")
            }
            .navigationTitle(title)
        }
    }
}
