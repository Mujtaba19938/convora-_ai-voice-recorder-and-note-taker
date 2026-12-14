import WidgetKit
import SwiftUI
import AppIntents

@main
struct ConvoraWidgets: WidgetBundle {
    var body: some Widget {
        RecordWidget()
        RecordControl()
    }
}

// MARK: Home screen and Lock Screen

struct SnapshotEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

struct SnapshotProvider: TimelineProvider {
    func placeholder(in context: Context) -> SnapshotEntry {
        SnapshotEntry(date: Date(), snapshot: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        completion(SnapshotEntry(date: Date(), snapshot: SharedFolder.read() ?? .placeholder))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        // The app reloads the widget when its to-dos change.
        let entry = SnapshotEntry(date: Date(), snapshot: SharedFolder.read() ?? .placeholder)
        completion(Timeline(entries: [entry], policy: .never))
    }
}

/// Record in one tap, with the open to-dos beside it.
struct RecordWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ConvoraRecord", provider: SnapshotProvider()) { entry in
            RecordWidgetView(snapshot: entry.snapshot)
                .containerBackground(for: .widget) { WidgetColors.background }
        }
        .configurationDisplayName("Convora")
        .description("Start a recording in one tap and see your open to-dos.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

enum WidgetColors {
    static let brand = Color(UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0x86 / 255, green: 0xB5 / 255, blue: 0xA3 / 255, alpha: 1)
        : UIColor(red: 0x2F / 255, green: 0x5D / 255, blue: 0x4E / 255, alpha: 1) })
    static let ink = Color(UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0xEE / 255, green: 0xF3 / 255, blue: 0xF0 / 255, alpha: 1)
        : UIColor(red: 0x11 / 255, green: 0x14 / 255, blue: 0x13 / 255, alpha: 1) })
    static let muted = Color(UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0xA2 / 255, green: 0xAF / 255, blue: 0xAA / 255, alpha: 1)
        : UIColor(red: 0x5F / 255, green: 0x66 / 255, blue: 0x64 / 255, alpha: 1) })
    static let background = LinearGradient(
        colors: [
            Color(UIColor { $0.userInterfaceStyle == .dark
                ? UIColor(red: 0x16 / 255, green: 0x21 / 255, blue: 0x1D / 255, alpha: 1) : .white }),
            Color(UIColor { $0.userInterfaceStyle == .dark
                ? UIColor(red: 0x1F / 255, green: 0x36 / 255, blue: 0x2E / 255, alpha: 1)
                : UIColor(red: 0xDC / 255, green: 0xE7 / 255, blue: 0xE2 / 255, alpha: 1) }),
        ],
        startPoint: .top, endPoint: .bottom
    )
}

struct RecordWidgetView: View {
    let snapshot: WidgetSnapshot
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: "mic.fill").font(.title2)
                }
                .widgetURL(DeepLink.record)
                .accessibilityLabel(snapshot.recordLabel)
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2) {
                    Label("Convora", systemImage: "mic.fill").font(.headline).widgetAccentable()
                    Text(snapshot.next.first ?? snapshot.countText).lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .widgetURL(snapshot.next.isEmpty ? DeepLink.record : DeepLink.todos)
            case .systemMedium:
                HStack(spacing: 16) {
                    RecordButton(label: snapshot.recordLabel)
                    Link(destination: DeepLink.todos) { todoList }
                }
            default:
                VStack(alignment: .leading) {
                    Logo()
                    Spacer()
                    RecordButton(label: snapshot.recordLabel)
                        .frame(maxWidth: .infinity)
                    Spacer()
                    Text(snapshot.countText)
                        .font(.caption)
                        .foregroundStyle(WidgetColors.muted)
                        .frame(maxWidth: .infinity)
                }
                .widgetURL(DeepLink.record)
            }
        }
        .environment(\.layoutDirection, snapshot.rightToLeft ? .rightToLeft : .leftToRight)
    }

    private var todoList: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(snapshot.todosTitle)
                .font(.headline)
                .foregroundStyle(WidgetColors.ink)
            if snapshot.next.isEmpty {
                Text(snapshot.emptyText)
                    .font(.caption)
                    .foregroundStyle(WidgetColors.muted)
            } else {
                ForEach(Array(snapshot.next.prefix(3).enumerated()), id: \.offset) { _, text in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Image(systemName: "circle")
                            .font(.caption2)
                            .foregroundStyle(WidgetColors.brand)
                        Text(text)
                            .font(.caption)
                            .foregroundStyle(WidgetColors.ink)
                            .lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// The four bars and the name, as in the app's header.
private struct Logo: View {
    var body: some View {
        HStack(spacing: 5) {
            HStack(alignment: .center, spacing: 2) {
                ForEach([8.0, 14, 10, 6], id: \.self) { h in
                    Capsule().fill(WidgetColors.brand).frame(width: 2.5, height: h)
                }
            }
            Text("Convora")
                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                .foregroundStyle(WidgetColors.ink)
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}

private struct RecordButton: View {
    let label: String

    var body: some View {
        Link(destination: DeepLink.record) {
            VStack(spacing: 6) {
                Image(systemName: "mic.fill")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 64, height: 64)
                    .background(WidgetColors.brand, in: .circle)
                Text(label)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(WidgetColors.ink)
            }
        }
    }
}

// MARK: Control Center

/// A Control Center, Lock Screen and Action button control that opens
/// the recorder.
struct RecordControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "ConvoraRecordControl") {
            ControlWidgetButton(action: StartRecordingIntent()) {
                Label("Record", systemImage: "mic.fill")
            }
        }
        .displayName("Convora: Record")
        .description("Opens Convora and starts recording.")
    }
}
