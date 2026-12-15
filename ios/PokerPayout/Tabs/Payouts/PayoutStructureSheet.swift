import PokerPayoutKit
import SwiftUI

/// The payout structure editor (Android's PayoutStructureSheet): a preset (with what 1st would get), the
/// rounding, the places paid, and the weight of each place, hand-editable. Each place needs a lower
/// weight than the one above it. The draft is saved only on Save; while the clock runs it only shows.
struct PayoutStructureSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var draft = PayoutSettings(weights: [1], preset: nil, rounding: .default)
    @State private var loaded = false

    var body: some View {
        let setup = store.setup
        let pool = store.settlement().pool
        // Late entries and re-entries count, as on the Payouts tab
        let players = store.bank.entries(playerCount: setup.playerCount).count
        let locked = setup.clockRunning
        let invalid = Self.invalid(draft.weights)
        let calculate = CalculatePayouts()
        let table = calculate(pool: pool, weights: draft.weights, playerCount: players, rounding: draft.rounding)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(locked ? "Locked while the clock runs. Pause it to change the payouts."
                         : "Higher weights pay more. Places below 1st are rounded, and 1st gets what's left, so it always adds up.")
                        .font(PokerType.bodyMedium)
                        .foregroundStyle(PokerColors.chalk)
                    PokerEyebrow(text: "Preset · what 1st gets")
                    PokerSegmentedControl(
                        options: PayoutPreset.allCases, selected: draft.preset, label: \.label,
                        secondary: { preset in
                            PayoutsText.money(calculate(pool: pool, weights: preset.weightsFor(draft.weights.count), playerCount: players, rounding: draft.rounding).amountFor(1))
                        },
                        enabled: !locked
                    ) { preset in
                        var next = draft
                        next.preset = preset
                        draft = next.withPlaces(draft.weights.count)
                    }
                    PokerEyebrow(text: "Round to")
                    PokerSegmentedControl(options: PayoutRounding.allCases, selected: draft.rounding, label: \.label, enabled: !locked) {
                        draft.rounding = $0
                    }
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Places paid").font(PokerType.bodyLarge).foregroundStyle(PokerColors.cardWhite)
                            let recommended = PayoutPlaces.recommended(players)
                            Text("Recommended for \(players) players: \(recommended) \(recommended == 1 ? "place" : "places").")
                                .font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                        }
                        Spacer()
                        PokerStepper(value: draft.weights.count,
                                     range: locked || invalid.contains(true) ? draft.weights.count...draft.weights.count : 1...PayoutPlaces.maxFor(players),
                                     label: "Places paid") { draft = draft.withPlaces($0) }
                    }
                    PokerEyebrow(text: "Weight of each place")
                    ForEach(Array(draft.weights.enumerated()), id: \.offset) { index, weight in
                        WeightRow(place: index + 1, weight: weight, amount: table.amountFor(index + 1), invalid: invalid[index], enabled: !locked) { value in
                            var weights = draft.weights
                            weights[index] = value
                            draft.weights = weights
                            draft.preset = nil
                        }
                    }
                    if invalid.contains(true) {
                        Text("Each place needs a lower weight than the one above it.")
                            .font(PokerType.bodySmall).foregroundStyle(PokerColors.danger)
                    }
                    Text("Prize pool \(PayoutsText.money(table.prizePoolCents))").font(PokerType.bodyMedium).foregroundStyle(PokerColors.chalk)
                }
                .padding(PokerDimens.gutter)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: PokerDimens.spacingMedium) {
                    PokerButton(text: locked ? "Close" : "Cancel", variant: .text, fullWidth: true) { dismiss() }
                    if !locked {
                        PokerButton(text: "Save structure", fullWidth: true) {
                            var saved = draft
                            if let preset = saved.preset, preset.weightsFor(saved.weights.count) != saved.weights { saved.preset = nil }
                            store.setup.payoutSettings = saved
                            dismiss()
                        }
                        .disabled(invalid.contains(true))
                        .opacity(invalid.contains(true) ? 0.4 : 1)
                    }
                }
                .padding(.horizontal, PokerDimens.gutter)
                .padding(.vertical, 10)
                .background(PokerColors.feltGreen)
            }
            .background(PokerColors.feltGreen)
            .navigationTitle("Payout structure")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { hideKeyboard() }.foregroundStyle(PokerColors.pokerGold)
                }
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            let current = setup.payoutSettings
            let weights = Array(current.weights.prefix(PayoutPlaces.maxFor(players)))
            draft = PayoutSettings(weights: weights.isEmpty ? [1] : weights, preset: current.preset, rounding: current.rounding)
        }
        .presentationBackground(PokerColors.feltGreen)
        .presentationDragIndicator(.visible)
    }

    /// Android's detectInvalidWeights: a weight not below the one above it, or not above the one below.
    static func invalid(_ weights: [Int]) -> [Bool] {
        weights.indices.map { index in
            (index > 0 && weights[index] >= weights[index - 1]) || (index < weights.count - 1 && weights[index] <= weights[index + 1])
        }
    }
}

/// "2nd  [ 25 ]  $130": a place's weight, typed, and what it pays with it.
private struct WeightRow: View {
    let place: Int
    let weight: Int
    let amount: Int64
    let invalid: Bool
    let enabled: Bool
    let onChange: (Int) -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: PokerDimens.cornerControl)
        HStack(spacing: PokerDimens.spacingMedium) {
            Text(ordinalOf(place)).font(PokerType.numberAmount).foregroundStyle(place == 1 ? PokerColors.pokerGold : PokerColors.cardWhite)
                .frame(width: 48, alignment: .leading)
            TextField("", text: $text)
                .font(PokerType.numberAmount)
                .foregroundStyle(enabled ? PokerColors.cardWhite : PokerColors.chalkDim)
                .keyboardType(.numberPad)
                .focused($focused)
                .disabled(!enabled)
                .padding(.horizontal, PokerDimens.spacingMedium)
                .frame(width: 96, height: PokerDimens.controlHeight)
                .background(PokerColors.darkGreen, in: shape)
                .overlay(shape.strokeBorder(invalid ? PokerColors.danger : focused ? PokerColors.pokerGold : PokerColors.feltEdge, lineWidth: invalid || focused ? 2 : 1))
                .accessibilityLabel("\(ordinalOf(place)) weight")
            Spacer()
            Text(PayoutsText.money(amount)).font(PokerType.numberAmount).foregroundStyle(PokerColors.cardWhite)
        }
        .onAppear { text = "\(weight)" }
        .onChange(of: weight) { _, saved in if !focused { text = "\(saved)" } }
        .onChange(of: text) { _, typed in
            let digits = String(typed.filter(\.isNumber).prefix(3))
            if digits != typed { text = digits; return }
            if let value = Int(digits), value >= 1, value != weight { onChange(min(value, 999)) }
        }
        .onChange(of: focused) { _, now in if !now { text = "\(weight)" } }
    }
}
