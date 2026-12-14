import SwiftUI

/// The open to-dos from every recording's summary; tick one off to mark it
/// done. Due dates, reminders and to-dos added by hand come in stage 3.
struct TodosView: View {
    @Environment(RecordingStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(withOpenTodos) { r in
                    Section(r.displayName) {
                        ForEach(Array((r.summary?.actionItems ?? []).enumerated()), id: \.offset) { index, item in
                            if !item.done {
                                Button {
                                    withAnimation {
                                        store.update(r.id) { $0.summary?.actionItems[index].done = true }
                                    }
                                } label: {
                                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                                        Image(systemName: "circle").foregroundStyle(Brand.brand)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.text).foregroundStyle(Brand.ink)
                                            if let due = item.due {
                                                Text(due).font(.caption).foregroundStyle(Brand.inkMuted)
                                            }
                                        }
                                    }
                                }
                                .accessibilityHint(tr("markDone"))
                            }
                        }
                    }
                }
            }
            .overlay {
                if withOpenTodos.isEmpty {
                    ContentUnavailableView(tr("todosTitle"), systemImage: "checklist", description: Text(tr("todosEmpty")))
                }
            }
            .navigationTitle(tr("todosTitle"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("close")) { dismiss() }
                }
            }
        }
    }

    private var withOpenTodos: [Recording] {
        store.sorted.filter { r in r.summary?.actionItems.contains { !$0.done } ?? false }
    }
}
