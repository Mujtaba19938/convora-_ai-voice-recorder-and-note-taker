import SwiftUI

/// Asks once whether to share usage data. Yes and No weigh the same.
struct UsageQuestionView: View {
    @Environment(UsageData.self) private var usage
    /// On the way to signing up, rather than already using Convora.
    let newHere: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(tr("usageTitle"))
                    .font(.outfit(34, relativeTo: .largeTitle))
                    .foregroundStyle(Brand.headline)
                    .accessibilityAddTraits(.isHeader)
                Text(tr("usageBody"))
                    .font(.outfit(17, relativeTo: .body))
                    .foregroundStyle(Brand.inkMuted)
                VStack(alignment: .leading, spacing: 18) {
                    point("mic.slash", tr("usageNever"))
                    point("shuffle", tr("usageRandom"))
                    point("gearshape", tr("usageChange"))
                }
                .padding(.top, 20)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(24)
            .padding(.top, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 12) {
                answer("usageYes", share: true)
                answer("usageNo", share: false)
            }
            .padding(24)
        }
        .background(Brand.homeGradient.ignoresSafeArea())
    }

    private func point(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Image(systemName: icon)
                .foregroundStyle(Brand.brand)
                .frame(width: 26)
                .accessibilityHidden(true)
            Text(text)
                .font(.outfit(16, relativeTo: .body))
                .foregroundStyle(Brand.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func answer(_ key: String, share: Bool) -> some View {
        Button {
            usage.setSharing(share)
            usage.count(newHere ? .setupFinished : .appOpened)
        } label: {
            Text(tr(key)).frame(maxWidth: .infinity)
        }
        .buttonStyle(.glass)
        .controlSize(.extraLarge)
    }
}
