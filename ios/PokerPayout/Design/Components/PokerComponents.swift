import SwiftUI

// The shared components, ported from core/design/components: the top bar, eyebrow labels, felt cards,
// the segmented control, the stepper and buttons. Screens build from these and PokerColors, never raw
// colours.

/// A screen's top bar: the title in gold, a subtitle under it, and icon buttons at the end.
struct PokerTopBar<Actions: View>: View {
    let title: String
    var subtitle: String?
    /// A page inside a tab (Tools' tools): ← goes back.
    var back: (() -> Void)?
    @ViewBuilder var actions: () -> Actions

    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            if let back {
                PokerIconButton(systemImage: "arrow.left", label: "Back", tint: PokerColors.cardWhite, action: back)
                    .padding(.leading, -PokerDimens.gutter + 4)
                    .padding(.top, 4)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(PokerType.title)
                    .foregroundStyle(PokerColors.pokerGold)
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(subtitle)
                        .font(PokerType.bodyMedium)
                        .foregroundStyle(PokerColors.chalk)
                }
            }
            .padding(.vertical, 6)
            Spacer(minLength: 0)
            actions()
        }
        .padding(.leading, PokerDimens.gutter)
        .padding(.trailing, 4)
    }
}

extension PokerTopBar where Actions == EmptyView {
    init(title: String, subtitle: String? = nil, back: (() -> Void)? = nil) {
        self.init(title: title, subtitle: subtitle, back: back) { EmptyView() }
    }
}

/// A 44 pt icon-only button. `label` is what VoiceOver reads.
struct PokerIconButton: View {
    let systemImage: String
    let label: String
    var tint: Color = PokerColors.chalk
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(enabled ? tint : PokerColors.chalkDim)
                .frame(width: PokerDimens.minTouch, height: PokerDimens.minTouch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }
}

/// A section label: Barlow, upper case, spaced out.
struct PokerEyebrow: View {
    let text: String
    var color: Color = PokerColors.chalk

    var body: some View {
        Text(text.uppercased())
            .font(PokerType.eyebrow)
            .tracking(PokerType.eyebrowTracking)
            .foregroundStyle(color)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A felt card, as the mockups' `.card`.
struct PokerCard<Content: View>: View {
    var spacing: CGFloat = PokerDimens.spacingSmall
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: spacing, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, PokerDimens.spacingDefault)
            .padding(.vertical, PokerDimens.spacingMedium)
            .background(PokerColors.feltGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
    }
}

/// A thin line between rows in a card.
struct PokerDivider: View {
    var body: some View {
        Rectangle().fill(PokerColors.feltLine).frame(height: 1)
    }
}

/// One row of choices on a felt track: the picked one on a raised thumb with a gold edge. Each option
/// is a button VoiceOver reads as selected or not; `secondary` adds a small number under a label.
/// While disabled, the picked one stays readable and the others dim.
struct PokerSegmentedControl<Option: Hashable>: View {
    let options: [Option]
    let selected: Option?
    let label: (Option) -> String
    var secondary: ((Option) -> String?)?
    var enabled = true
    let onSelect: (Option) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.self) { option in
                segment(option)
            }
        }
        .padding(.horizontal, 1.5)
        .padding(.vertical, 3)
        .background(PokerColors.feltDeep, in: RoundedRectangle(cornerRadius: PokerDimens.cornerControl))
    }

    private func segment(_ option: Option) -> some View {
        let isSelected = option == selected
        let color: Color = switch (enabled, isSelected) {
        case (false, true): PokerColors.cardWhite
        case (false, false): PokerColors.chalkDim
        case (true, true): PokerColors.pokerGold
        case (true, false): PokerColors.chalk
        }
        let detail = secondary?(option)
        let shape = RoundedRectangle(cornerRadius: 9)
        return Button { onSelect(option) } label: {
            VStack(spacing: 2) {
                Text(label(option))
                    .font(PokerType.labelLarge)
                    .multilineTextAlignment(.center)
                if let detail {
                    Text(detail).font(PokerType.numberS)
                }
            }
            .foregroundStyle(color)
            .padding(.horizontal, 4)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, minHeight: detail == nil ? PokerDimens.controlHeight : 58)
            .background(isSelected ? PokerColors.feltHigh : .clear, in: shape)
            .overlay { if isSelected { shape.stroke(PokerColors.darkGold, lineWidth: 1) } }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityLabel([label(option), detail].compactMap { $0 }.joined(separator: ", "))
    }
}

/// − value +: each button stops at the ends of `range`. VoiceOver reads it as one adjustable value.
struct PokerStepper: View {
    let value: Int
    let range: ClosedRange<Int>
    let label: String
    let onChange: (Int) -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: PokerDimens.cornerControl)
        HStack(spacing: 0) {
            step("minus", enabled: value > range.lowerBound) { onChange(value - 1) }
            Text("\(value)")
                .font(PokerType.numberM)
                .foregroundStyle(PokerColors.cardWhite)
                .frame(minWidth: 44)
            step("plus", enabled: value < range.upperBound) { onChange(value + 1) }
        }
        .frame(height: PokerDimens.controlHeight)
        .background(PokerColors.darkGreen, in: shape)
        .overlay(shape.stroke(PokerColors.feltEdge, lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue("\(value)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment where value < range.upperBound: onChange(value + 1)
            case .decrement where value > range.lowerBound: onChange(value - 1)
            default: break
            }
        }
    }

    private func step(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(enabled ? PokerColors.pokerGold : PokerColors.chalkDim)
                .frame(width: PokerDimens.controlHeight, height: PokerDimens.controlHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

enum PokerButtonVariant {
    /// Gold, for the one main action on a screen.
    case primary
    /// Words only, in gold.
    case text
}

/// A button in one of the app's looks; `small` is a 40 pt visual in a 44 pt touch box.
struct PokerButton: View {
    let text: String
    var systemImage: String?
    var variant: PokerButtonVariant = .primary
    var small = false
    var fullWidth = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let systemImage { Image(systemName: systemImage) }
                Text(text).font(PokerType.labelLarge)
            }
            .foregroundStyle(variant == .primary ? PokerColors.feltDeep : PokerColors.pokerGold)
            .padding(.horizontal, variant == .text ? 12 : 20)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .frame(height: small ? PokerDimens.buttonHeightSmall : PokerDimens.buttonHeight)
            .background(variant == .primary ? PokerColors.pokerGold : .clear,
                        in: RoundedRectangle(cornerRadius: small ? PokerDimens.cornerControl : PokerDimens.cornerButton))
            .frame(minHeight: PokerDimens.minTouch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A one-line number that shrinks to fit the width, at most `maxSize` and not growing with Dynamic Type
/// (Android's FittedHero: the pool on Payouts, the clock).
struct FittedNumber: View {
    let text: String
    var maxSize: CGFloat = 64
    var color: Color = PokerColors.pokerGold

    var body: some View {
        Text(text)
            .font(PokerType.barlowFixed(maxSize).monospacedDigit())
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.3)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
