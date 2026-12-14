import SwiftUI

/// The AI tab: ask about all your recordings, or one, and get answers as
/// they're written.
struct AIView: View {
    @Environment(ChatStore.self) private var chat
    @Environment(RecordingStore.self) private var store
    @State private var question = ""
    @FocusState private var typing: Bool

    private var scope: Recording? { chat.scopeId.flatMap(store.byId) }
    private var canAsk: Bool { !store.chatReady.isEmpty }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if canAsk { scopeMenu }
                        if chat.messages.isEmpty {
                            EmptyChat(canAsk: canAsk, focused: scope != nil) { chat.send($0) }
                        }
                        ForEach(chat.messages) { message in
                            if message.role == .user {
                                UserBubble(text: message.text)
                            } else {
                                AnswerCard(
                                    text: message.text,
                                    arriving: chat.streaming && message.id == chat.messages.last?.id
                                )
                            }
                        }
                        if let error = chat.error {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(error).foregroundStyle(Brand.recordDot)
                                Button(tr("tryAgain")) { chat.retry() }
                                    .buttonStyle(.glass)
                            }
                        }
                        Color.clear.frame(height: 1).id("end")
                    }
                    .padding(20)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: chat.messages.last?.text) {
                    withAnimation { proxy.scrollTo("end", anchor: .bottom) }
                }
            }
            .background(Brand.homeGradient.ignoresSafeArea())
            .safeAreaInset(edge: .bottom) { inputBar }
            .navigationTitle(tr("tabAi"))
            .task {
                // `-startQuestion "…"` asks it straight away, for screenshots.
                if chat.messages.isEmpty, let q = UserDefaults.standard.string(forKey: "startQuestion") {
                    chat.send(q)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(tr("newChat"), systemImage: "square.and.pencil") { chat.newChat() }
                        .disabled(chat.messages.isEmpty)
                }
            }
        }
    }

    /// "Ask about: All recordings" or one recording's name.
    private var scopeMenu: some View {
        Menu {
            Button(tr("allRecordings"), systemImage: "tray.full") { chat.focus(on: nil) }
            Divider()
            ForEach(store.chatReady) { r in
                Button(r.displayName) { chat.focus(on: r.id) }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: scope == nil ? "tray.full" : "waveform")
                Text("\(tr("askAbout")): \(scope?.displayName ?? tr("allRecordings"))")
                    .lineLimit(1)
                Image(systemName: "chevron.down").font(.caption)
            }
            .font(.outfit(14, .medium, relativeTo: .subheadline))
            .foregroundStyle(scope == nil ? Brand.ink : .white)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(scope == nil ? Brand.surfaceCard : Brand.brand, in: .capsule)
        }
        .accessibilityLabel(tr("chooseScope"))
        .disabled(!canAsk)
    }

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField(canAsk ? tr("chatEmptyTitle") : tr("nothingToAsk"), text: $question, axis: .vertical)
                .lineLimit(1...5)
                .focused($typing)
                .disabled(!canAsk)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .submitLabel(.send)
                .onSubmit(send)
            if chat.streaming {
                Button(tr("stop"), systemImage: "stop.fill") { chat.stop() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glassProminent)
                    .buttonBorderShape(.circle)
                    .controlSize(.large)
            } else {
                Button(tr("send"), systemImage: "arrow.up") { send() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glassProminent)
                    .buttonBorderShape(.circle)
                    .controlSize(.large)
                    .disabled(question.trimmingCharacters(in: .whitespaces).isEmpty || !canAsk)
            }
        }
        .padding(6)
        .glassEffect(.regular, in: .rect(cornerRadius: 28))
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private func send() {
        chat.send(question)
        question = ""
    }
}

/// What to ask before the first question.
private struct EmptyChat: View {
    let canAsk: Bool
    let focused: Bool
    var ask: (String) -> Void

    var body: some View {
        let suggestions = focused
            ? ["suggestThisRecording", "suggestActions", "suggestThreeBullets", "suggestOpenQuestions"]
            : ["suggestLastRecording", "suggestThisWeek", "suggestMyActions", "suggestMostTalked"]
        VStack(spacing: 14) {
            Image(systemName: "bubble.left.and.text.bubble.right")
                .font(.system(size: 40))
                .foregroundStyle(Brand.brand)
                .padding(.top, 30)
            Text(tr(canAsk ? "chatEmptyTitle" : "chatNothingTitle"))
                .font(.outfit(22, relativeTo: .title2))
                .foregroundStyle(Brand.headline)
            Text(tr(canAsk ? "chatEmptyBody" : "chatNothingBody"))
                .font(.outfit(15, relativeTo: .body))
                .foregroundStyle(Brand.inkMuted)
                .multilineTextAlignment(.center)
            if canAsk {
                VStack(spacing: 8) {
                    ForEach(suggestions, id: \.self) { key in
                        Button(tr(key)) { ask(tr(key)) }
                            .buttonStyle(.glass)
                    }
                }
                .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// The person's question, on the trailing side.
private struct UserBubble: View {
    let text: String

    var body: some View {
        HStack {
            Spacer(minLength: 48)
            Text(text)
                .font(.outfit(16, relativeTo: .body))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Brand.brand, in: .rect(cornerRadius: 18))
                .accessibilityLabel("\(tr("youAsked")): \(text)")
        }
    }
}

/// The AI's answer, with its label and Report button.
private struct AnswerCard: View {
    let text: String
    let arriving: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if text.isEmpty {
                ProgressView()
            } else {
                Text((try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text))
                    .font(.outfit(16, relativeTo: .body))
                    .foregroundStyle(Brand.ink)
                    .textSelection(.enabled)
            }
            if !arriving, !text.isEmpty {
                HStack {
                    Label(tr("aiLabel"), systemImage: "sparkles")
                        .font(.outfit(12, relativeTo: .caption))
                        .foregroundStyle(Brand.inkMuted)
                    Spacer()
                    ReportButton(kind: "chat", text: text, recordingId: nil)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

/// A small flag that reports AI-made content after asking first.
struct ReportButton: View {
    let kind: String
    let text: String
    let recordingId: String?
    @Environment(RecordingStore.self) private var store
    @State private var asking = false
    @State private var result: String?

    var body: some View {
        Button(tr("reportAi"), systemImage: "flag") { asking = true }
            .labelStyle(.iconOnly)
            .font(.caption)
            .foregroundStyle(Brand.inkMuted)
            .buttonStyle(.plain)
            .alert(tr("reportAiTitle"), isPresented: $asking) {
                Button(tr("cancel"), role: .cancel) {}
                Button(tr("reportAi")) {
                    Task {
                        do {
                            try await store.ai.report(kind: kind, text: text, recordingId: recordingId)
                            result = tr("reportSent")
                        } catch {
                            result = tr("reportFailed")
                        }
                    }
                }
            } message: {
                Text(tr("reportAiBody"))
            }
            .alert(result ?? "", isPresented: Binding(get: { result != nil }, set: { if !$0 { result = nil } })) {
                Button(tr("consentOk")) {}
            }
    }
}
