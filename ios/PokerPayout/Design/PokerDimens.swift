import CoreGraphics

/// Spacing, touch targets, control heights and corner radii, ported from core/design/PokerDimens.kt
/// (Android dp map to iOS points one for one). The minimum touch target is Apple's 44 pt rather than
/// Android's 48 dp, as PLAN.md asks.
enum PokerDimens {
    static let spacingSmall: CGFloat = 8
    static let spacingMedium: CGFloat = 12
    static let spacingDefault: CGFloat = 16
    /// The screen gutter.
    static let gutter: CGFloat = 16
    /// Every tappable thing is at least this big in both directions, whatever its visual size.
    static let minTouch: CGFloat = 44
    /// Fields, steppers, segmented controls.
    static let controlHeight: CGFloat = 48
    /// Primary and secondary buttons.
    static let buttonHeight: CGFloat = 52
    /// Small buttons: a 40 pt visual inside a 44 pt touch box.
    static let buttonHeightSmall: CGFloat = 40
    static let rowMinHeight: CGFloat = 56
    /// Fields, keys, segmented track, small buttons.
    static let cornerControl: CGFloat = 12
    /// Regular buttons.
    static let cornerButton: CGFloat = 14
    /// Cards and sections.
    static let cornerCard: CGFloat = 16
    static let cornerSheet: CGFloat = 28
}
