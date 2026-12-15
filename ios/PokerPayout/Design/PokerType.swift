import CoreText
import SwiftUI

/// The number and heading styles, ported from core/design/Type.kt. Barlow Condensed (SIL OFL 1.1, in
/// `Fonts/` with its licence) for numbers, titles and eyebrow labels; running text stays in the system
/// font. Every numeric style uses tabular figures, so a ticking clock never wobbles.
///
/// Android's sizes are in sp, which iOS points match one for one. Each style scales with Dynamic Type
/// from its size, as sp does with the system font size.
enum PokerType {
    /// Registers the bundled Barlow Condensed files once, at launch.
    static func registerFonts() {
        let names = ["barlow_condensed_medium", "barlow_condensed_semibold", "barlow_condensed_bold"]
        for name in names {
            guard let url = Bundle.main.url(forResource: name, withExtension: "ttf") else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }

    enum Weight: String {
        case medium = "BarlowCondensed-Medium"
        case semiBold = "BarlowCondensed-SemiBold"
        case bold = "BarlowCondensed-Bold"
    }

    /// Barlow Condensed at `size`, scaling with Dynamic Type relative to `style`.
    static func barlow(_ size: CGFloat, _ weight: Weight = .semiBold, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom(weight.rawValue, size: size, relativeTo: style)
    }

    /// Barlow Condensed at a fixed `size`, for heroes that are fitted to the width instead.
    static func barlowFixed(_ size: CGFloat, _ weight: Weight = .semiBold) -> Font {
        .custom(weight.rawValue, fixedSize: size)
    }

    /// The portrait clock hero: "12:41".
    static let clock = barlow(112, relativeTo: .largeTitle).monospacedDigit()
    /// Current blinds, prize pool.
    static let displayL = barlow(56, relativeTo: .largeTitle).monospacedDigit()
    /// Equity %, the Payouts hero.
    static let displayM = barlow(40, relativeTo: .largeTitle).monospacedDigit()
    /// Stats, next blinds.
    static let numberL = barlow(28, relativeTo: .title).monospacedDigit()
    /// Table cells, amounts, field values.
    static let numberM = barlow(20, relativeTo: .title3).monospacedDigit()
    /// Money amounts in rows and sheets: payouts, settle up, field values.
    static let numberAmount = barlow(22, relativeTo: .title3).monospacedDigit()
    /// Small numbers: pills, segmented previews, chip values.
    static let numberS = barlow(15, relativeTo: .subheadline).monospacedDigit()
    /// Screen titles (the top bar).
    static let title = barlow(26, relativeTo: .title)
    /// Section labels, uppercased by the caller ("LEVEL TIME LEFT").
    static let eyebrow = barlow(13, relativeTo: .caption)
    /// The letter spacing that goes with `eyebrow`.
    static let eyebrowTracking: CGFloat = 1.4

    // The running-text scale (Android's PokerTypography), in the system font.
    static let titleMedium = Font.system(size: 16, weight: .medium)
    static let bodyLarge = Font.body
    /// 14 pt running text, scaling as `.subheadline` does.
    static let bodyMedium = Font.system(.subheadline)
    /// 12 pt notes and captions.
    static let bodySmall = Font.system(.caption)
    static let labelLarge = Font.system(.subheadline, weight: .medium)
}
