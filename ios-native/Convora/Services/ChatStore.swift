import Foundation
import Observation

/// The AI chat: the conversation, what it's about (all recordings or one),
/// and the answer as it streams in.
@Observable
final class ChatStore {
    private(set) var messages: [ChatMessage] = []
    /// The recording the chat is about; nil for all of them.
    private(set) var scopeId: String?
    private(set) var streaming = false
    private(set) var error: String?

    private let store: RecordingStore
    private var task: Task<Void, Never>?

    init(store: RecordingStore) {
        self.store = store
    }

    /// Talks about [id] from now on, or about everything (nil). A new
    /// subject starts a new conversation.
    func focus(on id: String?) {
        guard id != scopeId else { return }
        scopeId = id
        newChat()
    }

    func newChat() {
        stop()
        messages = []
        error = nil
    }

    /// Asks [question] and streams the answer into the last message.
    func send(_ question: String) {
        let text = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !streaming else { return }
        messages.append(ChatMessage(role: .user, text: text))
        answer()
    }

    /// Asks the last question again after a failure.
    func retry() {
        guard !streaming, messages.last?.role == .user else { return }
        answer()
    }

    func stop() {
        task?.cancel()
        task = nil
        streaming = false
        // An answer cut off before any of it came is dropped.
        if messages.last?.role == .assistant, messages.last?.text.isEmpty == true {
            messages.removeLast()
        }
    }

    private func answer() {
        error = nil
        let recordings: [Recording]
        // A chat about one video sends its stills too.
        var frames: [VideoStill] = []
        if let scopeId, let r = store.byId(scopeId) {
            recordings = [r]
            frames = store.stills(of: r)
        } else {
            recordings = store.chatReady
        }
        let asked = messages
        messages.append(ChatMessage(role: .assistant, text: ""))
        streaming = true
        task = Task {
            do {
                for try await piece in store.ai.chat(
                    messages: asked,
                    recordings: recordings,
                    focused: scopeId != nil,
                    frames: frames
                ) {
                    guard let last = messages.indices.last else { break }
                    messages[last].text += piece
                }
            } catch {
                if messages.last?.role == .assistant, messages.last?.text.isEmpty == true {
                    messages.removeLast()
                }
                self.error = (error as? APIError)?.message ?? tr("errAiFailed")
            }
            streaming = false
        }
    }
}
