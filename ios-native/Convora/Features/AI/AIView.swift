import SwiftUI

/// The AI tab: ask about all your recordings, or one, and get answers as
/// they're written.
struct AIView: View {
    @Environment(ChatStore.self) private var chat
    @Environment(RecordingStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @State private var question = ""
    @FocusState private var typing: Bool
    @State private var showHistory = false
    @State private var importing = false
    @State private var importFailed = false
    /// The voice note or video sent with "+" that's being transcribed.
    @State private var awaiting: String?
    /// "Ready…" or "Couldn't transcribe…", under the conversation.
    @State private var notice: String?
    /// A question being asked by voice, in place of the text box.
    @State private var voice = VoiceMessage()
    @State private var micBlocked = false
    /// Whether the tab bar is away, for a voice message and its answer.
    @State private var tabBarHidden = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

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
                            if message.isUpload {
                                UploadBubble(name: message.files.first ?? "")
                            } else if message.role == .user {
                                UserBubble(text: message.text)
                            } else {
                                AnswerCard(
                                    text: message.text,
                                    arriving: chat.streaming && message.id == chat.messages.last?.id
                                )
                            }
                        }
                        if let awaiting, let r = store.byId(awaiting) {
                            Label(tr("transcribingVoiceNote", ["name": r.displayName]), systemImage: "waveform")
                                .font(.outfit(14, relativeTo: .subheadline))
                                .foregroundStyle(Brand.inkMuted)
                                .symbolEffect(.variableColor.iterative)
                        } else if let notice {
                            Text(notice)
                                .font(.outfit(14, relativeTo: .subheadline))
                                .foregroundStyle(Brand.inkMuted)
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
                // A tap or a scroll by hand brings the tab bar back.
                .simultaneousGesture(TapGesture().onEnded { showTabBar() })
                .onScrollPhaseChange { _, phase in
                    if phase == .interacting { showTabBar() }
                }
                .onChange(of: chat.messages.last?.text) {
                    withAnimation { proxy.scrollTo("end", anchor: .bottom) }
                }
            }
            .background {
                // Above the keyboard, but down to the screen's bottom edge.
                AnswerGlow(active: voice.glows, progress: chat.messages.last?.text.count ?? 0, voice: voice)
                    .ignoresSafeArea(.container)
            }
            .background(Brand.homeGradient.ignoresSafeArea())
            .safeAreaInset(edge: .bottom) { bottomBar }
            .navigationTitle(tr("tabAi"))
            .toolbarVisibility(tabBarHidden ? .hidden : .automatic, for: .tabBar)
            .onChange(of: chat.streaming) { was, now in
                if was, !now { voice.answerEnded() }
            }
            .onChange(of: voice.phase) { was, now in voiceChanged(from: was, to: now) }
            .onChange(of: voice.recorder.elapsed) { _, elapsed in
                if elapsed >= VoiceMessage.maxLength { sendVoice() }
            }
            // Another chat was opened: the message was meant for the last one.
            .onChange(of: chat.currentId) { voice.leave() }
            .onChange(of: scenePhase) { _, phase in
                // What was said until then is sent.
                if phase == .background { sendVoice() }
            }
            .onDisappear { voice.leave() }
            .alert(tr("micOffTitle"), isPresented: $micBlocked) {
                Button(tr("cancel"), role: .cancel) {}
                Button(tr("openSettings")) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            } message: {
                Text(tr("voiceMicOff"))
            }
            .onChange(of: chat.messages.isEmpty) { _, empty in
                if empty { showTabBar() }
            }
            .task {
                // `-startChats YES` opens the history, for screenshots,
                // once the tab has settled.
                if UserDefaults.standard.bool(forKey: "startChats") {
                    try? await Task.sleep(for: .seconds(1))
                    showHistory = true
                }
                // `-startQuestion "…"` asks it straight away, for screenshots.
                if chat.messages.isEmpty, let q = UserDefaults.standard.string(forKey: "startQuestion") {
                    chat.send(q)
                }
            }
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button(tr("chatHistoryButton"), systemImage: "bubble.left.and.bubble.right") { showHistory = true }
                    Button(tr("newChat"), systemImage: "square.and.pencil") { chat.newChat() }
                        .disabled(chat.messages.isEmpty)
                }
            }
            .sheet(isPresented: $showHistory) {
                ChatHistorySheet()
                    .environment(\.layoutDirection, Localizer.shared.layoutDirection)
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.audio, .movie]) { result in
                guard case .success(let url) = result else { return }
                Task {
                    do {
                        let r = try await store.importAudio(from: url)
                        chat.addUpload(r.displayName)
                        notice = nil
                        awaiting = r.id
                        checkAwaiting()
                    } catch {
                        importFailed = true
                    }
                }
            }
            .onChange(of: store.recordings) { checkAwaiting() }
            .alert(tr("importFailed"), isPresented: $importFailed) {
                Button(tr("close")) {}
            }
        }
    }

    /// The tab bar goes with the text box when a voice message starts. After
    /// the answer it stays away until the chat is touched. VoiceOver keeps
    /// it: its user couldn't tell where the tabs went.
    private func voiceChanged(from was: VoiceMessage.Phase, to now: VoiceMessage.Phase) {
        if now != .idle {
            guard was == .idle, !voiceOver else { return }
            withAnimation(.smooth(duration: 0.42)) { tabBarHidden = true }
        } else if was != .answering || chat.error != nil || chat.messages.last?.role != .assistant {
            showTabBar()
        }
    }

    private func showTabBar() {
        guard tabBarHidden, !voice.isActive else { return }
        withAnimation(.smooth(duration: 0.42)) { tabBarHidden = false }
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

    /// Turns the chat to the voice note sent with "+" once it's ready.
    private func checkAwaiting() {
        guard let id = awaiting else { return }
        guard let r = store.byId(id) else {
            awaiting = nil
            return
        }
        if r.aiStatus == .failed {
            awaiting = nil
            notice = tr("voiceNoteFailed")
        } else if store.chatReady.contains(where: { $0.id == id }) {
            awaiting = nil
            chat.focus(on: id)
            notice = tr("voiceNoteReady")
            typing = true
        }
    }

    /// The text box, or a voice message in its place: one fades into the other.
    private var bottomBar: some View {
        ZStack(alignment: .bottom) {
            if voice.isActive {
                voiceBar.transition(.opacity)
            } else {
                inputBar.transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 24)))
            }
        }
        .animation(.smooth(duration: 0.42), value: voice.isActive)
    }

    /// A voice message under way: cancel, how far it has got, and send.
    private var voiceBar: some View {
        HStack(spacing: 10) {
            if voice.phase == .answering {
                Color.clear.frame(width: 50, height: 50)
            } else {
                Button(tr("cancel"), systemImage: "xmark") { voice.leave() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .controlSize(.extraLarge)
            }
            VStack(spacing: 2) {
                switch voice.phase {
                case .idle, .listening:
                    Text(tr("voiceListening"))
                    Text(Duration.seconds(voice.recorder.elapsed), format: .time(pattern: .minuteSecond))
                        .font(.outfit(13, relativeTo: .caption))
                        .monospacedDigit()
                        .foregroundStyle(Brand.inkMuted)
                case .transcribing:
                    Text(tr("voiceTranscribing"))
                case .answering:
                    Text(tr("voiceAnswering"))
                case .failed(let message):
                    Text(message).foregroundStyle(Brand.recordDot)
                }
            }
            .font(.outfit(15, relativeTo: .body))
            .foregroundStyle(Brand.ink)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .glassEffect(.regular, in: .rect(cornerRadius: 18))
            .frame(maxWidth: .infinity)
            voiceAction
                .labelStyle(.iconOnly)
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.circle)
                .controlSize(.extraLarge)
                .tint(Brand.brand)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private var voiceAction: some View {
        switch voice.phase {
        case .listening:
            Button(tr("send"), systemImage: "arrow.up") { sendVoice() }
        case .answering:
            Button(tr("stop"), systemImage: "stop.fill") { chat.stop() }
        case .failed:
            if voice.file == nil {
                Button(tr("tryAgain"), systemImage: "mic.fill") { speak() }
            } else {
                Button(tr("tryAgain"), systemImage: "arrow.clockwise") {
                    voice.retry(for: chat, ai: store.ai, language: settings.spokenLanguage)
                }
            }
        case .idle, .transcribing:
            Color.clear.frame(width: 50, height: 50)
        }
    }

    private func speak() {
        typing = false
        Task {
            if await !voice.start() { micBlocked = true }
        }
    }

    private func sendVoice() {
        voice.send(to: chat, ai: store.ai, language: settings.spokenLanguage)
    }

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 10) {
            Button(tr("voiceNoteFromFiles"), systemImage: "plus") { importing = true }
                .labelStyle(.iconOnly)
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .controlSize(.large)
                .disabled(chat.streaming)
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
            } else if canSend {
                Button(tr("send"), systemImage: "arrow.up") { send() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glassProminent)
                    .buttonBorderShape(.circle)
                    .controlSize(.large)
                    .tint(Brand.brand)
            } else {
                // The microphone makes way for Send once there's text.
                Button(tr("voiceMessage"), systemImage: "mic.fill") { speak() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .controlSize(.large)
                    .disabled(!canAsk)
            }
        }
        .padding(6)
        .glassEffect(.regular, in: .rect(cornerRadius: 28))
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private var canSend: Bool {
        canAsk && !question.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private func send() {
        guard canSend else { return }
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

/// A voice note or video the person sent with "+".
private struct UploadBubble: View {
    let name: String

    var body: some View {
        HStack {
            Spacer(minLength: 48)
            Label(name, systemImage: "waveform")
                .font(.outfit(15, .medium, relativeTo: .body))
                .foregroundStyle(Brand.brand)
                .lineLimit(2)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Brand.surfaceCard, in: .rect(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Brand.brand.opacity(0.35)))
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
