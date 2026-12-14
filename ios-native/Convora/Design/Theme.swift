import CoreText
import SwiftUI
import UIKit

extension UIColor {
    /// A colour from 0xRRGGBB.
    nonisolated convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }
}

extension Color {
    /// One colour in light mode and another in dark mode. SwiftUI may
    /// resolve it off the main thread, so nothing here is tied to it.
    nonisolated static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { @Sendable traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

/// Convora's colours, the same values as `lib/theme/tokens.dart` in the
/// Android app.
enum Brand {
    static let brand = Color.dynamic(0x2F5D4E, 0x86B5A3)
    static let brandDeep = Color.dynamic(0x234A3D, 0x2F5D4E)
    static let ink = Color.dynamic(0x111413, 0xEEF3F0)
    static let inkMuted = Color.dynamic(0x5F6664, 0xA2AFAA)
    static let recordDot = Color.dynamic(0xE5532D, 0xF0704F)
    static let headline = Color.dynamic(0x234A3D, 0xCFE4DA)
    static let surfaceCard = Color.dynamic(0xFFFFFF, 0x1B2723)
    static let surfaceMuted = Color.dynamic(0xF4F6F5, 0x24332D)
    static let brandTint = Color.dynamic(0xDCE7E2, 0x24332D)

    /// The background behind the tabs, top to bottom.
    static let homeGradient = LinearGradient(
        colors: [
            .dynamic(0xFFFFFF, 0x0D1311),
            .dynamic(0xF4F6F5, 0x131C19),
            .dynamic(0x9DB8AD, 0x1B2723),
            .dynamic(0x5C8676, 0x234A3D),
        ],
        startPoint: .top,
        endPoint: .bottom
    )

    /// The background of the recorder.
    static let recordingGradient = LinearGradient(
        colors: [
            .dynamic(0xFFFFFF, 0x0D1311),
            .dynamic(0xF4F6F5, 0x131C19),
            .dynamic(0x5C8676, 0x2F5D4E),
            .dynamic(0x2F5D4E, 0x234A3D),
        ],
        startPoint: .top,
        endPoint: .bottom
    )
}

/// The bundled Outfit font (Latin) and Noto Naskh Arabic (Urdu, Arabic).
enum AppFonts {
    private static let files = [
        "Outfit-300", "Outfit-400", "Outfit-500", "Outfit-600",
        "NotoNaskhArabic-Regular", "NotoNaskhArabic-Bold",
    ]

    /// Makes the bundled fonts available to the app. Call once at launch.
    static func register() {
        for name in files {
            guard let url = Bundle.main.url(forResource: name, withExtension: "ttf") else {
                continue
            }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}

extension Font {
    /// Outfit at [size], scaling with Dynamic Type like [style]. Letters
    /// Outfit lacks, such as Urdu and Arabic, fall back to the system font.
    static func outfit(
        _ size: CGFloat,
        _ weight: Font.Weight = .regular,
        relativeTo style: Font.TextStyle = .body
    ) -> Font {
        let name: String
        if weight == .light || weight == .thin || weight == .ultraLight {
            name = "OutfitThin-Light"
        } else if weight == .medium {
            name = "OutfitThin-Medium"
        } else if weight == .semibold || weight == .bold || weight == .heavy || weight == .black {
            name = "OutfitThin-SemiBold"
        } else {
            name = "OutfitThin-Regular"
        }
        return .custom(name, size: size, relativeTo: style)
    }
}

/// A card for content: solid, rounded, with a hairline. Glass is kept for
/// the system's floating controls (tab bar, toolbars), as Apple asks.
struct CardBackground: ViewModifier {
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(Brand.surfaceCard, in: .rect(cornerRadius: 22))
            .overlay(
                RoundedRectangle(cornerRadius: 22)
                    .strokeBorder(Brand.ink.opacity(0.06))
            )
    }
}

extension View {
    func card(padding: CGFloat = 16) -> some View {
        modifier(CardBackground(padding: padding))
    }
}
