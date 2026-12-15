import PokerPayoutKit
import SwiftUI

// The setup's fields, ported from SetupFields.kt, MoneyTextField.kt, RakeField.kt and BlindsPickers.kt:
// the label above a 48 pt DarkGreen box with a FeltEdge outline and a 2 pt gold edge while typing in it.

/// What a setup field's label and box look like.
enum SetupFieldStyle {
    static let label = Font.system(size: 12.5, weight: .medium)
    static let number = PokerType.numberAmount
    static let text = Font.system(size: 16)
    static let suffix = Font.system(size: 13)
}

/// The label, then the box around `content`.
struct SetupFieldBox<Content: View>: View {
    let label: String
    var focused = false
    var prefix: String?
    var suffix: String?
    var symbolAfter: String?
    @ViewBuilder var content: () -> Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: PokerDimens.cornerControl)
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(SetupFieldStyle.label).foregroundStyle(PokerColors.chalk)
            HStack(spacing: 4) {
                if let prefix { Text(prefix).font(SetupFieldStyle.number).foregroundStyle(PokerColors.chalk) }
                content().frame(maxWidth: .infinity, alignment: .leading)
                if let symbolAfter { Text(symbolAfter).font(SetupFieldStyle.number).foregroundStyle(PokerColors.chalk) }
                if let suffix { Text(suffix).font(SetupFieldStyle.suffix).foregroundStyle(PokerColors.chalk) }
            }
            .padding(.horizontal, PokerDimens.spacingMedium)
            .padding(.vertical, 6)
            .frame(minHeight: PokerDimens.controlHeight)
            .background(PokerColors.darkGreen, in: shape)
            .overlay(shape.strokeBorder(focused ? PokerColors.pokerGold : PokerColors.feltEdge, lineWidth: focused ? 2 : 1))
        }
    }
}

/// An amount in the picked currency. Each amount typed goes out at once, so the totals under the money
/// follow it; leaving the field shows what was saved. Empty means 0.
struct MoneyField: View {
    let label: String
    let cents: Int64
    var locked = false
    /// PP-014: $0 isn't saved while typing; leaving the field at $0 calls `onZeroLeft` with the amount
    /// from before the edit, for the caller to ask about.
    var zeroAsks = false
    var onZeroLeft: (Int64) -> Void = { _ in }
    let onChange: (Int64) -> Void

    @State private var text = ""
    @State private var beforeEdit: Int64 = 0
    @FocusState private var focused: Bool

    var body: some View {
        let currency = MoneyFormat.current
        SetupFieldBox(label: label, focused: focused, prefix: currency.fieldPrefix, symbolAfter: currency.fieldSuffix) {
            TextField("0", text: $text)
                .font(SetupFieldStyle.number)
                .foregroundStyle(locked ? PokerColors.chalkDim : PokerColors.cardWhite)
                .keyboardType(currency.hasCents ? .decimalPad : .numberPad)
                .focused($focused)
                .disabled(locked)
                .tint(PokerColors.pokerGold)
                .accessibilityLabel(label)
        }
        .onAppear { text = shown(cents) }
        .onChange(of: cents) { _, saved in if !focused { text = shown(saved) } }
        .onChange(of: text) { _, typed in
            guard focused else { return }
            if !MoneyInput.isAcceptable(typed) {
                text = String(typed.dropLast())
            } else if let parsed = MoneyInput.parseCents(typed), parsed != cents {
                if parsed > 0 || !zeroAsks { onChange(parsed) }
            } else if typed.isEmpty, cents != 0, !zeroAsks {
                onChange(0)
            }
        }
        .onChange(of: focused) { _, now in
            // Focusing a $0 field empties it, so the first digit replaces the 0
            if now { beforeEdit = cents }
            if now, cents == 0 { text = "" }
            if !now {
                if zeroAsks, (MoneyInput.parseCents(text) ?? 0) == 0 {
                    onZeroLeft(beforeEdit > 0 ? beforeEdit : cents)
                }
                text = shown(cents)
            }
        }
    }

    private func shown(_ cents: Int64) -> String { MoneyInput.format(cents) }
}

/// The house rake (PP-145): a percentage of the prize pool, "%" after it. Each rate typed goes out at
/// once; leaving the field shows what was saved, on the 0% to 25% scale in 0.5% steps.
struct RakeField: View {
    let rake: HouseRake
    let onChange: (HouseRake) -> Void

    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        SetupFieldBox(label: "House rake", focused: focused, symbolAfter: "%") {
            TextField("0", text: $text)
                .font(SetupFieldStyle.number)
                .foregroundStyle(PokerColors.cardWhite)
                .keyboardType(.decimalPad)
                .focused($focused)
                .tint(PokerColors.pokerGold)
                .accessibilityLabel("House rake, percent")
        }
        .onAppear { text = shown(rake) }
        .onChange(of: rake) { _, saved in if !focused { text = shown(saved) } }
        .onChange(of: text) { _, typed in
            guard focused else { return }
            if !HouseRake.isTypable(typed) { text = String(typed.dropLast()); return }
            if let parsed = HouseRake.parse(typed), parsed != rake { onChange(parsed) }
        }
        .onChange(of: focused) { _, now in
            if now, rake.isNone { text = "" }
            if !now { text = shown(rake) }
        }
    }

    /// "5", "2.5": the rate without its "%".
    private func shown(_ rake: HouseRake) -> String { String(rake.label.dropLast()) }
}

/// A whole number (hours, minutes, chips) that is saved when the field is left. Out-of-range or empty
/// input puts the saved value back. Away from the field, thousands are grouped ("5,000").
struct NumberField: View {
    let label: String
    let value: Int
    var suffix: String?
    var range: ClosedRange<Int> = 1...999_999_999
    let onCommit: (Int) -> Void

    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        SetupFieldBox(label: label, focused: focused, suffix: suffix) {
            TextField("", text: $text)
                .font(SetupFieldStyle.number)
                .foregroundStyle(PokerColors.cardWhite)
                .keyboardType(.numberPad)
                .focused($focused)
                .tint(PokerColors.pokerGold)
                .accessibilityLabel(label)
        }
        .onAppear { text = grouped(value) }
        .onChange(of: value) { _, saved in if !focused { text = grouped(saved) } }
        .onChange(of: text) { _, typed in
            let digits = String(typed.filter(\.isNumber).prefix(9))
            if focused, digits != typed { text = digits }
        }
        .onChange(of: focused) { _, now in
            if now {
                text = "\(value)"
            } else {
                if let parsed = Int(text.filter(\.isNumber)), parsed >= range.lowerBound {
                    onCommit(min(parsed, range.upperBound))
                }
                text = grouped(value)
            }
        }
    }

    private func grouped(_ value: Int) -> String { value.formatted(.number.grouping(.automatic)) }
}

/// A line of text, such as the note shown on the clock during each break.
struct NoteField: View {
    let label: String
    let placeholder: String
    let text: String
    var maxLength = BreakSettings.maxMessageLength
    let onChange: (String) -> Void

    @State private var typed = ""
    @FocusState private var focused: Bool

    var body: some View {
        SetupFieldBox(label: label, focused: focused) {
            TextField(placeholder, text: $typed, prompt: Text(placeholder).foregroundStyle(PokerColors.chalkDim))
                .font(SetupFieldStyle.text)
                .foregroundStyle(PokerColors.cardWhite)
                .textInputAutocapitalization(.sentences)
                .submitLabel(.done)
                .focused($focused)
                .tint(PokerColors.pokerGold)
                .accessibilityLabel(label)
        }
        .onAppear { typed = text }
        .onChange(of: text) { _, saved in if !focused { typed = saved } }
        .onChange(of: typed) { _, now in
            let cut = String(now.prefix(maxLength))
            if cut != now { typed = cut }
            if cut != text { onChange(cut) }
        }
    }
}

/// One choice from a short list ("Every 4", "End of L4", "From L5"), in a menu from the field. The
/// current one is ticked in the menu.
struct SelectField<Option: Hashable>: View {
    let label: String
    let options: [Option]
    let selected: Option
    let text: (Option) -> String
    let onPick: (Option) -> Void

    var body: some View {
        Menu {
            Picker(label, selection: Binding(get: { selected }, set: { onPick($0) })) {
                ForEach(options, id: \.self) { Text(text($0)).tag($0) }
            }
        } label: {
            SetupFieldBox(label: label) {
                HStack {
                    Text(text(selected))
                        .font(SetupFieldStyle.number)
                        .foregroundStyle(PokerColors.cardWhite)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(PokerColors.chalk)
                }
            }
        }
        .accessibilityLabel(label)
        .accessibilityValue(text(selected))
    }
}

/// A poker chip of `value`: its colour, eight edge spots, and the value in the middle ("1K" for 1,000).
/// `selected` puts a gold ring round it. Ported from PokerChip.kt.
struct PokerChipView: View {
    let value: Int
    var size: CGFloat = 38
    var selected = false
    /// The chip's colour in your set; nil draws the standard chip's.
    var colour: ChipColour?

    var body: some View {
        let colour = colour ?? ChipColour.forStandardValue(value)
        let face = colour.map(Self.face) ?? Color(hex: 0x808080)
        let light = colour.map { [.white, .yellow, .lightBlue, .orange, .pink].contains($0) } ?? false
        let spots = colour == .white ? Color(hex: 0x2E7D9A) : Color(hex: 0xEDEDED)
        ZStack {
            Circle().fill(face)
            ForEach(0..<8, id: \.self) { index in
                Capsule()
                    .fill(spots)
                    .frame(width: size * 0.12, height: size * 0.16)
                    .offset(y: -size * 0.42)
                    .rotationEffect(.degrees(Double(index) * 45))
            }
            Circle().strokeBorder(spots.opacity(0.5), lineWidth: 1).padding(size * 0.2)
            Text(Self.label(value))
                .font(PokerType.barlowFixed(size * 0.36, .bold).monospacedDigit())
                .foregroundStyle(light ? PokerColors.suitBlack : PokerColors.cardWhite)
                .minimumScaleFactor(0.5)
                .padding(size * 0.22)
        }
        .frame(width: size, height: size)
        .padding(selected ? 4 : 0)
        .overlay { if selected { Circle().strokeBorder(PokerColors.pokerGold, lineWidth: 3) } }
    }

    static func label(_ value: Int) -> String {
        value >= 1_000 && value % 1_000 == 0 ? "\(value / 1_000)K" : "\(value)"
    }

    /// The chip colours from core/design/ChipDenominations.kt.
    static func face(_ colour: ChipColour) -> Color {
        switch colour {
        case .white: Color(hex: 0xFFFFFF)
        case .red: Color(hex: 0xDC143C)
        case .blue: Color(hex: 0x4169E1)
        case .grey: Color(hex: 0x808080)
        case .green: Color(hex: 0x228B22)
        case .orange: Color(hex: 0xFF8C00)
        case .black: Color(hex: 0x000000)
        case .pink: Color(hex: 0xFF69B4)
        case .purple: Color(hex: 0x800080)
        case .yellow: Color(hex: 0xFFD700)
        case .lightBlue: Color(hex: 0x87CEEB)
        case .brown: Color(hex: 0x8B4513)
        }
    }
}

/// A 44 pt radio chip; the chosen one on FeltHigh with a gold edge and a tick.
struct RadioChip: View {
    let label: String
    let selected: Bool
    var enabled = true
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: PokerDimens.cornerControl)
        let color = selected ? PokerColors.pokerGold : enabled ? PokerColors.cardWhite : PokerColors.chalkDim
        Button(action: action) {
            HStack(spacing: 6) {
                if selected { Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)) }
                Text(label).font(PokerType.bodyLarge)
            }
            .foregroundStyle(color)
            .padding(.horizontal, PokerDimens.spacingMedium)
            .frame(minHeight: PokerDimens.minTouch + 4)
            .background(selected ? PokerColors.feltHigh : PokerColors.darkGreen, in: shape)
            .overlay(shape.strokeBorder(selected ? PokerColors.pokerGold : PokerColors.feltEdge, lineWidth: selected ? 2 : 1))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
