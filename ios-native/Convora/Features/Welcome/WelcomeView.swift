import SwiftUI

/// The first screen: what Convora does, then sign up or log in.
struct WelcomeView: View {
    @State private var mode: SignInView.Mode?

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 20) {
                Spacer()
                Label(tr("voiceRecording"), systemImage: "mic.fill")
                    .font(.outfit(14, .medium, relativeTo: .footnote))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Brand.brandTint, in: .capsule)
                    .foregroundStyle(Brand.brandDeep)
                Text(tr("welcomeHeadline"))
                    .font(.outfit(40, .regular, relativeTo: .largeTitle))
                    .foregroundStyle(Brand.headline)
                    .fixedSize(horizontal: false, vertical: true)
                Text(tr("welcomeBody"))
                    .font(.outfit(17, relativeTo: .body))
                    .foregroundStyle(Brand.inkMuted)
                Spacer()
                Button {
                    mode = .signUp
                } label: {
                    Text(tr("getStarted")).frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.extraLarge)
                Button {
                    mode = .logIn
                } label: {
                    Text(tr("alreadyHaveAccount")).frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
                .controlSize(.extraLarge)
                LegalLine()
            }
            .padding(24)
            .background(Brand.homeGradient.ignoresSafeArea())
            .navigationDestination(item: $mode) { mode in
                SignInStep(mode: mode)
            }
        }
    }
}

/// The usage data question if it wasn't asked yet, then sign-in.
private struct SignInStep: View {
    @Environment(UsageData.self) private var usage
    let mode: SignInView.Mode

    var body: some View {
        if usage.shouldAsk {
            UsageQuestionView(newHere: mode == .signUp)
        } else {
            SignInView(mode: mode)
        }
    }
}

/// "By continuing you agree to the Terms of Use and Privacy Policy."
struct LegalLine: View {
    static let terms = URL(string: "https://mujtaba19938.github.io/convora-_ai-voice-recorder-and-note-taker/terms.html")!
    static let privacy = URL(string: "https://mujtaba19938.github.io/convora-_ai-voice-recorder-and-note-taker/privacy.html")!

    var body: some View {
        let text = tr("termsAgree", [
            "terms": "[\(tr("termsOfUse"))](\(Self.terms.absoluteString))",
            "privacy": "[\(tr("privacyPolicy"))](\(Self.privacy.absoluteString))",
        ])
        Text((try? AttributedString(markdown: text)) ?? AttributedString(text))
            .font(.outfit(13, relativeTo: .footnote))
            .foregroundStyle(Brand.inkMuted)
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.center)
    }
}

/// Email and password, to log in or sign up.
struct SignInView: View {
    enum Mode: Hashable, Identifiable {
        case logIn, signUp
        var id: Self { self }
    }

    @Environment(AuthService.self) private var auth
    @Environment(UsageData.self) private var usage
    @State var mode: Mode
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var busy = false
    @State private var error: String?

    private var valid: Bool {
        email.contains("@") && email.contains(".") && password.count >= (mode == .signUp ? 8 : 1)
    }

    var body: some View {
        Form {
            Section {
                Text(tr(mode == .logIn ? "logInBody" : "signUpBody"))
                    .foregroundStyle(Brand.inkMuted)
            }
            Section {
                if mode == .signUp {
                    TextField(tr("nameField"), text: $name)
                        .textContentType(.name)
                }
                TextField(tr("emailField"), text: $email)
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField(tr("password"), text: $password)
                    .textContentType(mode == .signUp ? .newPassword : .password)
            }
            if let error {
                Section {
                    Text(error).foregroundStyle(Brand.recordDot)
                }
            }
            Section {
                Button {
                    Task { await submit() }
                } label: {
                    HStack {
                        Spacer()
                        if busy { ProgressView() } else {
                            Text(tr(mode == .logIn ? "logIn" : "createAccount")).bold()
                        }
                        Spacer()
                    }
                }
                .disabled(!valid || busy)
                Button(tr(mode == .logIn ? "signUp" : "logIn")) {
                    mode = mode == .logIn ? .signUp : .logIn
                    error = nil
                }
                .frame(maxWidth: .infinity)
            }
        }
        .navigationTitle(tr(mode == .logIn ? "logIn" : "signUp"))
    }

    private func submit() async {
        busy = true
        error = nil
        defer { busy = false }
        do {
            let address = email.trimmingCharacters(in: .whitespaces)
            if mode == .logIn {
                try await auth.signIn(email: address, password: password)
                usage.count(.signedIn)
            } else {
                try await auth.signUp(email: address, password: password, name: name)
                usage.count(.signedUp)
            }
        } catch let failure as AuthError {
            error = failure.message
        } catch {
            self.error = tr("authUnknown", ["detail": ""])
        }
    }
}
