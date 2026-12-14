import SwiftUI
import LocalAuthentication

/// How an unlock attempt ended.
enum AuthResult {
    case success, failed
    /// The phone has no passcode (any more), so there's nothing to ask.
    case unavailable
}

/// The phone's own Face ID, Touch ID or passcode. Swapped in tests.
protocol DeviceAuth {
    func authenticate(reason: String) async -> AuthResult
}

struct LocalDeviceAuth: DeviceAuth {
    func authenticate(reason: String) async -> AuthResult {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            return .unavailable
        }
        do {
            return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) ? .success : .failed
        } catch let error as LAError where error.code == .passcodeNotSet {
            return .unavailable
        } catch {
            return .failed
        }
    }
}

/// Never answers yes: keeps the demo's lock screen up for screenshots.
struct NeverUnlocks: DeviceAuth {
    func authenticate(reason: String) async -> AuthResult { .failed }
}

/// Whether the app is locked, and when it locks again: on launch, and on
/// coming back after 30 seconds away, as on Android.
@Observable
final class AppLock {
    static let relockAfter: TimeInterval = 30

    private(set) var locked: Bool
    private var asking = false
    private var leftAt: Date?
    private let settings: AppSettings
    private let auth: DeviceAuth
    private let now: () -> Date

    init(settings: AppSettings, auth: DeviceAuth = LocalDeviceAuth(), locked: Bool? = nil, now: @escaping () -> Date = Date.init) {
        self.settings = settings
        self.auth = auth
        self.now = now
        self.locked = locked ?? settings.appLock
    }

    /// The app went to the background.
    func left() {
        if !asking, leftAt == nil { leftAt = now() }
    }

    /// The app came back; locks when it was away long enough, unless it's
    /// recording.
    func returned(recording: Bool) {
        // The Face ID prompt itself takes the app away briefly.
        guard !asking, let left = leftAt else { return }
        leftAt = nil
        guard settings.appLock, !locked, !recording, now().timeIntervalSince(left) >= Self.relockAfter else { return }
        locked = true
    }

    func unlock() async {
        guard locked, !asking else { return }
        asking = true
        defer { asking = false }
        // With no passcode left on the phone, the lock can't hold.
        if await auth.authenticate(reason: tr("unlockReason")) != .failed { locked = false }
    }

    /// Turning the lock on first checks the phone can ask; turning it off
    /// never locks.
    func setEnabled(_ on: Bool) async {
        guard on else {
            settings.appLock = false
            locked = false
            return
        }
        asking = true
        defer { asking = false }
        settings.appLock = await auth.authenticate(reason: tr("unlockReason")) == .success
    }
}

/// Covers the app while it's locked; the screens underneath keep their
/// place.
struct LockGate<Content: View>: View {
    @Environment(AppLock.self) private var lock
    @Environment(\.scenePhase) private var phase
    @ViewBuilder var content: Content

    var body: some View {
        ZStack {
            content
                .accessibilityHidden(lock.locked)
            if lock.locked {
                LockedView { Task { await lock.unlock() } }
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: lock.locked)
        .task { await lock.unlock() }
        .onChange(of: phase) { _, phase in
            switch phase {
            case .background: lock.left()
            case .active:
                lock.returned(recording: Recorder.isRecordingNow)
                if lock.locked { Task { await lock.unlock() } }
            default: break
            }
        }
    }
}

struct LockedView: View {
    var onUnlock: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Spacer()
            ConvoraLogo()
            Image(systemName: "lock.fill")
                .font(.system(size: 40))
                .foregroundStyle(Brand.brand)
                .padding(.top, 20)
            Text(tr("lockedTitle"))
                .font(.outfit(24, relativeTo: .title2))
                .foregroundStyle(Brand.headline)
                .accessibilityAddTraits(.isHeader)
            Text(tr("lockedBody"))
                .multilineTextAlignment(.center)
                .foregroundStyle(Brand.inkMuted)
            Spacer()
            Button(action: onUnlock) {
                Label(tr("unlock"), systemImage: "faceid")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Brand.homeGradient.ignoresSafeArea())
    }
}
