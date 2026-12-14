import SwiftUI

@main
struct ConvoraApp: App {
    @State private var auth: AuthService
    @State private var settings: AppSettings
    @State private var store: RecordingStore
    @State private var chat: ChatStore
    @State private var todos: TodoStore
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
        let store = RecordingStore(
            folder: demo ? DemoData.folder() : nil,
            ai: demo ? DemoAI() : api,
            settings: settings
        )
        if demo { DemoData.seed(store) }
        _auth = State(initialValue: auth)
        _settings = State(initialValue: settings)
        _store = State(initialValue: store)
        _chat = State(initialValue: ChatStore(store: store))
        let todos = TodoStore(store: store, settings: settings, notifier: demo ? SilentNotifier() : SystemNotifier())
        if demo {
            // A to-do typed in, due today, for screenshots.
            todos.add(text: "Call the printer about launch flyers", due: Calendar.current.date(bySettingHour: 16, minute: 30, second: 0, of: Date()), hasTime: true, repeats: .none)
            todos.add(text: "Team standup", due: Calendar.current.date(bySettingHour: 9, minute: 30, second: 0, of: Date()), hasTime: true, repeats: .weekdays)
        }
        _todos = State(initialValue: todos)
    }

    var body: some Scene {
        WindowGroup {
            RootView(demo: demo)
                .environment(auth)
                .environment(settings)
                .environment(store)
                .environment(chat)
                .environment(todos)
                .onChange(of: store.recordings) { todos.sync() }
                .onChange(of: settings.autoReminders) { todos.sync() }
                .onChange(of: settings.reminderLeadMinutes) { todos.sync() }
                .onChange(of: settings.morningSummary) { todos.sync() }
                .onChange(of: settings.morningSummaryMinutes) { todos.sync() }
                .task { if !demo { todos.sync() } }
                .environment(localizer)
                .environment(\.layoutDirection, localizer.isRightToLeft ? .rightToLeft : .leftToRight)
                .environment(\.locale, localizer.locale)
                .tint(Brand.brand)
        }
    }
}

/// Sign-in first, then the app.
struct RootView: View {
    @Environment(AuthService.self) private var auth
    let demo: Bool

    var body: some View {
        if auth.isSignedIn || demo {
            MainTabs()
        } else {
            WelcomeView()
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
    }
}

/// Which tab is showing; other screens can switch it (the profile button
/// opens Settings).
@Observable
final class AppRouter {
    var tab: String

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
