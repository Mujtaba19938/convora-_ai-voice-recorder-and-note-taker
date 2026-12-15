import SwiftUI

/// The saved chats, from the AI tab: search, Pinned / Today / Yesterday /
/// Previous 7 days / Older, tap to open, swipe or hold for Rename, Pin and
/// Delete (with Undo). The same history as the Android app's sheet.
struct ChatHistorySheet: View {
    @Environment(ChatStore.self) private var chat
    @Environment(RecordingStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var renaming: ChatThread?
    @State private var newName = ""
    @State private var deleted: ChatThread?

    private var groups: [(ChatGroup, [ChatThread])] {
        ChatGroup.group(chat.threads.filter { $0.matches(query) })
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(groups, id: \.0) { group, threads in
                    Section(tr(group.titleKey)) {
                        ForEach(threads) { t in
                            row(t)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Brand.homeGradient.ignoresSafeArea())
            .overlay {
                if chat.threads.isEmpty {
                    ContentUnavailableView(tr("chatHistory"), systemImage: "bubble.left.and.bubble.right", description: Text(tr("chatsEmpty")))
                } else if groups.isEmpty {
                    ContentUnavailableView.search(text: query)
                }
            }
            .searchable(text: $query, prompt: tr("searchChats"))
            .navigationTitle(tr("chatHistory"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(tr("close"), systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button(tr("newChat"), systemImage: "square.and.pencil") {
                        chat.newChat()
                        dismiss()
                    }
                }
            }
            .alert(tr("renameChat"), isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField(tr("chatName"), text: $newName)
                Button(tr("cancel"), role: .cancel) {}
                Button(tr("save")) {
                    if let t = renaming { chat.rename(t.id, to: newName) }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if let gone = deleted {
                    HStack {
                        Text(tr("chatDeleted"))
                        Spacer()
                        Button(tr("undo")) {
                            withAnimation {
                                chat.restore(gone)
                                deleted = nil
                            }
                        }
                        .bold()
                    }
                    .padding()
                    .glassEffect(.regular, in: .capsule)
                    .padding(.horizontal)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .task(id: gone.id) {
                        try? await Task.sleep(for: .seconds(5))
                        withAnimation { if deleted?.id == gone.id { deleted = nil } }
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func row(_ t: ChatThread) -> some View {
        Button {
            chat.open(t.id)
            dismiss()
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    if t.pinned {
                        Image(systemName: "pin.fill").font(.caption).foregroundStyle(Brand.brand)
                    }
                    Text(t.title ?? tr("untitledChat"))
                        .font(.outfit(16, .medium, relativeTo: .body))
                        .foregroundStyle(Brand.ink)
                        .lineLimit(1)
                }
                HStack(spacing: 6) {
                    if let id = t.scopeId, let r = store.byId(id) {
                        Image(systemName: "waveform")
                        Text(r.displayName).lineLimit(1)
                        Text("·")
                    }
                    Text(t.updatedAt, format: .relative(presentation: .named))
                }
                .font(.outfit(13, relativeTo: .caption))
                .foregroundStyle(Brand.inkMuted)
            }
            .padding(.vertical, 2)
        }
        .listRowBackground(t.id == chat.currentId ? Brand.brand.opacity(0.12) : Brand.surfaceCard)
        .accessibilityHint(tr("openChat"))
        .swipeActions(edge: .trailing) {
            Button(tr("deleteChat"), systemImage: "trash", role: .destructive) { remove(t) }
        }
        .swipeActions(edge: .leading) {
            Button(tr(t.pinned ? "unpinChat" : "pinChat"), systemImage: t.pinned ? "pin.slash" : "pin") {
                withAnimation { chat.togglePin(t.id) }
            }
            .tint(Brand.brand)
        }
        .contextMenu {
            Button(tr("renameChat"), systemImage: "pencil") {
                newName = t.customTitle ?? t.title ?? ""
                renaming = t
            }
            Button(tr(t.pinned ? "unpinChat" : "pinChat"), systemImage: t.pinned ? "pin.slash" : "pin") {
                withAnimation { chat.togglePin(t.id) }
            }
            Divider()
            Button(tr("deleteChat"), systemImage: "trash", role: .destructive) { remove(t) }
        }
    }

    private func remove(_ t: ChatThread) {
        withAnimation { deleted = chat.delete(t.id) }
    }
}
