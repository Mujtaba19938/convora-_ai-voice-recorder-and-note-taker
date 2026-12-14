import SwiftUI

/// The top of the Record tab, as in the Android app: the Convora logo on
/// the content (no glass behind it), then the to-dos button with a count
/// of open ones, and the profile circle with the person's initials.
struct HomeHeader: View {
    let name: String?
    let openTodos: Int
    var onTodos: () -> Void
    var onProfile: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            ConvoraLogo()
            Spacer()
            Button(action: onTodos) {
                Image(systemName: "checklist")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Brand.ink)
                    .frame(width: 44, height: 44)
                    .background(Brand.surfaceCard, in: .circle)
                    .shadow(color: .black.opacity(0.06), radius: 10, y: 4)
                    .overlay(alignment: .topTrailing) {
                        if openTodos > 0 {
                            Text("\(openTodos)")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 5)
                                .frame(minWidth: 18, minHeight: 18)
                                .background(Brand.recordDot, in: .capsule)
                                .offset(x: 2, y: -2)
                        }
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("todosTitle"))
            .accessibilityValue(openTodos > 0 ? tr("todosOpenCount", ["count": openTodos]) : "")
            Button(action: onProfile) {
                ZStack {
                    Circle().fill(Brand.brandDeep)
                    if initials.isEmpty {
                        Image(systemName: "person.fill").foregroundStyle(.white)
                    } else {
                        Text(initials)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: 44, height: 44)
                .overlay(Circle().strokeBorder(Brand.surfaceCard, lineWidth: 2))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("profile"))
        }
    }

    private var initials: String {
        (name ?? "")
            .split(separator: " ")
            .prefix(2)
            .compactMap { $0.first.map { String($0).uppercased() } }
            .joined()
    }
}

/// Convora's mark: four waveform bars, as in the app icon, then the name.
struct ConvoraLogo: View {
    var body: some View {
        HStack(spacing: 7) {
            HStack(alignment: .center, spacing: 2.5) {
                ForEach([0.35, 0.75, 1.0, 0.55], id: \.self) { height in
                    Capsule()
                        .fill(Brand.ink)
                        .frame(width: 2.6, height: 20 * height)
                }
            }
            .frame(height: 20)
            Text("Convora")
                .font(.outfit(22, .medium, relativeTo: .title3))
                .italic()
                .foregroundStyle(Brand.ink)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Convora")
        .accessibilityAddTraits(.isHeader)
    }
}
