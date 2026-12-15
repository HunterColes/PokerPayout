import PokerPayoutKit
import SwiftUI

/// The Payouts tab (S6), ported from PayoutsScreen.kt and PayoutsParts.kt: the pool and where it came
/// from, the structure (presets with what 1st would get, rounding, places), what each place pays with
/// its share of the pool, the bubble and the bounties. Rows fill in with names as players finish. The
/// structure is locked while the clock runs, and says so.
struct PayoutsTab: View {
    @Environment(AppStore.self) private var store
    @State private var editing = false

    var body: some View {
        let state = PayoutsState(setup: store.setup, bank: store.bank, settlement: store.settlement())
        VStack(spacing: 0) {
            PokerTopBar(title: "Payouts", subtitle: PayoutsText.subtitle(places: state.places, pool: state.pool.prizePoolCents)) {
                ShareLink(item: PayoutsText.shareText(state)) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(PokerColors.chalk)
                        .frame(width: PokerDimens.minTouch, height: PokerDimens.minTouch)
                }
                .accessibilityLabel("Share the payouts")
                PokerIconButton(systemImage: "pencil", label: "Edit payout structure", tint: PokerColors.pokerGold) { editing = true }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
                    if state.isLocked { LockedNote() }
                    // PP-037: once the night is over and everyone is paid, it can go to History
                    if let tonight = store.tonight() {
                        SaveNightCard(saved: store.isSaved(tonight, prizePoolCents: state.pool.prizePoolCents)) { store.saveTonight() }
                    }
                    PoolHero(state: state)
                    StructurePicker(state: state, change: change)
                    RoundingPicker(state: state, change: change)
                    if state.stepPaysFirstAll {
                        Text(state.onSmallestStep
                            ? "The pool is too small to split in \(state.settings.rounding.label) steps, so 1st takes it all."
                            : "At the \(state.settings.rounding.label) step, 2nd would round to nothing, so 1st takes it all. Pick a smaller step to split it.")
                            .font(PokerType.bodyMedium)
                            .foregroundStyle(PokerColors.chalk)
                    }
                    PlacesCard(state: state, change: change)
                    BubbleCard(bubble: state.bubble)
                    BountiesCard(bounties: state.bounties)
                }
                .padding(.horizontal, PokerDimens.gutter)
                .padding(.bottom, 24)
            }
        }
        .background(PokerColors.pokerBlack)
        .sheet(isPresented: $editing) { PayoutStructureSheet() }
    }

    /// Saves a new structure, unless the clock is running.
    private func change(_ transform: (PayoutSettings) -> PayoutSettings) {
        guard !store.setup.clockRunning else { return }
        store.setup.payoutSettings = transform(store.setup.payoutSettings)
    }
}

/// "The night is over and everyone is paid. [Save this night]", then "Saved to History." (Android's
/// SaveNightCard, PP-037).
private struct SaveNightCard: View {
    @Environment(AppStore.self) private var store
    let saved: Bool
    let onSave: () -> Void

    var body: some View {
        PokerCard(spacing: PokerDimens.spacingMedium) {
            if saved {
                HStack(alignment: .firstTextBaseline, spacing: PokerDimens.spacingSmall) {
                    Image(systemName: "checkmark").foregroundStyle(PokerColors.live)
                    Text("Saved to History.").font(PokerType.bodyMedium).foregroundStyle(PokerColors.cardWhite)
                    Spacer()
                    PokerButton(text: "Open History", variant: .text, small: true) {
                        store.toolsPath = [.history]
                        store.tab = .tools
                    }
                }
            } else {
                Text("The night is over and everyone is paid.").font(PokerType.bodyMedium).foregroundStyle(PokerColors.cardWhite)
                PokerButton(text: "Save this night", systemImage: "trophy.fill", fullWidth: true, action: onSave)
            }
        }
    }
}

/// Why the structure controls don't respond: the clock is running.
private struct LockedNote: View {
    var body: some View {
        HStack(spacing: PokerDimens.spacingSmall) {
            Image(systemName: "lock.fill").foregroundStyle(PokerColors.pokerGold)
            Text("Locked while the clock runs. Pause it to change the payouts.")
                .font(PokerType.bodyMedium)
                .foregroundStyle(PokerColors.chalk)
        }
    }
}

private struct PoolHero: View {
    let state: PayoutsState

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            PokerEyebrow(text: "Prize pool")
            FittedNumber(text: PayoutsText.money(state.pool.prizePoolCents))
            Text(PayoutsText.poolSources(state))
                .font(PokerType.bodyMedium)
                .foregroundStyle(PokerColors.chalk)
            // PP-145: the house rake that came off it, on its own line
            if let rake = PayoutsText.rakeLine(state.pool) {
                Text(rake).font(PokerType.bodyMedium).foregroundStyle(PokerColors.chalk)
            }
        }
        .padding(.top, 4)
    }
}

/// A control under its section eyebrow.
private struct Labelled<Content: View>: View {
    let label: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: PokerDimens.spacingSmall) {
            PokerEyebrow(text: label)
            content()
        }
    }
}

private struct StructurePicker: View {
    let state: PayoutsState
    let change: ((PayoutSettings) -> PayoutSettings) -> Void

    var body: some View {
        Labelled(label: "Structure · what 1st gets") {
            // Hand-edited weights select no preset.
            PokerSegmentedControl(
                options: PayoutPreset.allCases,
                selected: state.settings.preset,
                label: \.label,
                secondary: { preset in state.firstPlaceByPreset[preset].map(PayoutsText.money) },
                enabled: !state.isLocked
            ) { preset in
                let places = state.places > 0 ? state.places : PayoutPlaces.recommended(state.playerCount)
                change { settings in
                    var next = settings
                    next.preset = preset
                    return next.withPlaces(places)
                }
            }
        }
    }
}

private struct RoundingPicker: View {
    let state: PayoutsState
    let change: ((PayoutSettings) -> PayoutSettings) -> Void

    var body: some View {
        Labelled(label: "Round to") {
            PokerSegmentedControl(
                options: PayoutRounding.allCases,
                selected: state.settings.rounding,
                label: \.label,
                enabled: !state.isLocked
            ) { rounding in
                change { settings in
                    var next = settings
                    next.rounding = rounding
                    return next
                }
            }
        }
    }
}

/// What each place pays, with the winner once decided ("Still playing" until then) and a bar for its
/// share of the pool, then "Adds up to $450" and the places stepper.
private struct PlacesCard: View {
    let state: PayoutsState
    let change: ((PayoutSettings) -> PayoutSettings) -> Void

    var body: some View {
        PokerCard {
            ForEach(Array(state.rows.enumerated()), id: \.element.id) { index, row in
                if index > 0 { PokerDivider() }
                PayoutRow(row: row)
            }
            PokerDivider()
            AddsUp(state: state)
            HStack(spacing: PokerDimens.spacingSmall) {
                Text("Places paid")
                    .font(PokerType.bodyMedium)
                    .foregroundStyle(PokerColors.chalk)
                    .frame(maxWidth: .infinity, alignment: .leading)
                PokerStepper(
                    value: state.places,
                    range: state.isLocked ? state.places...state.places : 1...max(state.maxPlaces, 1),
                    label: "Places paid"
                ) { places in
                    change { $0.withPlaces(min(max(places, 1), state.maxPlaces)) }
                }
            }
            if state.places != state.recommendedPlaces && !state.isLocked {
                HStack(spacing: PokerDimens.spacingSmall) {
                    Text("Recommended for \(state.playerCount) players: \(state.recommendedPlaces) \(state.recommendedPlaces == 1 ? "place" : "places").")
                        .font(PokerType.bodySmall)
                        .foregroundStyle(PokerColors.chalk)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    PokerButton(text: "Pay \(state.recommendedPlaces)", variant: .text, small: true) {
                        change { $0.withPlaces(state.recommendedPlaces) }
                    }
                }
            }
        }
    }
}

/// "✓ Adds up to $450"; with a house rake, a line under it says the places and the rake make what was
/// taken in: "With the $22.50 house rake: $450 taken in."
private struct AddsUp: View {
    let state: PayoutsState

    var body: some View {
        HStack(spacing: PokerDimens.spacingSmall) {
            if state.addsUp {
                Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)).foregroundStyle(PokerColors.live)
            }
            Text("Adds up to \(PayoutsText.money(state.pool.prizePoolCents))")
                .font(PokerType.bodyMedium)
                .foregroundStyle(PokerColors.cardWhite)
        }
        if state.table.rakeCents > 0 {
            Text("With the \(PayoutsText.money(state.table.rakeCents)) house rake: \(PayoutsText.money(state.table.takenInCents)) taken in.")
                .font(PokerType.bodySmall)
                .foregroundStyle(PokerColors.chalk)
        }
    }
}

/// Place, name and amount on one line, the share bar under the name.
private struct PayoutRow: View {
    let row: PayoutRowModel
    @ScaledMetric(relativeTo: .title3) private var placeWidth: CGFloat = 44

    var body: some View {
        let first = row.place == 1
        HStack(alignment: .firstTextBaseline, spacing: PokerDimens.spacingMedium) {
            Text(ordinalOf(row.place))
                .font(PokerType.numberAmount)
                .foregroundStyle(first ? PokerColors.pokerGold : PokerColors.cardWhite)
                .frame(minWidth: placeWidth, alignment: .leading)
                .fixedSize()
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: PokerDimens.spacingSmall) {
                    Text(row.holderName ?? "Still playing")
                        .font(PokerType.bodyLarge)
                        .foregroundStyle(row.holderName != nil ? PokerColors.cardWhite : PokerColors.chalk)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(PayoutsText.money(row.amountCents))
                        .font(PokerType.numberL)
                        .foregroundStyle(first ? PokerColors.pokerGold : PokerColors.cardWhite)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
                HStack(spacing: PokerDimens.spacingSmall) {
                    ShareBar(percent: row.sharePercent)
                    Text(PayoutsText.share(row.sharePercent))
                        .font(PokerType.bodySmall)
                        .foregroundStyle(PokerColors.chalk)
                        .frame(minWidth: 34, alignment: .trailing)
                }
            }
        }
        .padding(.vertical, PokerDimens.spacingSmall)
        // VoiceOver reads the row as one: "1st, Still playing, $225, 50%".
        .accessibilityElement(children: .combine)
    }
}

private struct ShareBar: View {
    let percent: Double

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(PokerColors.feltDeep)
                Capsule().fill(PokerColors.pokerGold)
                    .frame(width: geometry.size.width * min(max(percent / 100, 0), 1))
            }
        }
        .frame(height: 8)
    }
}

/// How far the money is: every finishing place from last to 1st, decided ones marked (out, or cashed),
/// the paid places in gold, and how many more have to go out before everyone left is paid.
private struct BubbleCard: View {
    let bubble: BubbleModel
    private static let seatsPerRow = 10

    var body: some View {
        if let worst = bubble.seats.first {
            PokerCard {
                CardHeading(title: "The bubble") {
                    Text(status).font(PokerType.bodyMedium).foregroundStyle(PokerColors.cardWhite)
                }
                ForEach(Array(stride(from: 0, to: bubble.seats.count, by: Self.seatsPerRow)), id: \.self) { start in
                    let line = bubble.seats[start..<min(start + Self.seatsPerRow, bubble.seats.count)]
                    HStack(spacing: 4) {
                        ForEach(line) { Seat(seat: $0).frame(maxWidth: .infinity) }
                        ForEach(0..<(Self.seatsPerRow - line.count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                    }
                }
                Text(bubble.nextOutPlace.map { "Finishing places, \(ordinalOf(worst.place)) to 1st. The next player out finishes \(ordinalOf($0))." }
                    ?? "Finishing places, \(ordinalOf(worst.place)) to 1st.")
                    .font(PokerType.bodySmall)
                    .foregroundStyle(PokerColors.chalk)
            }
        }
    }

    private var status: String {
        if bubble.nextOutPlace == nil { return "Finished" }
        if bubble.moreOutToMoney > 0 { return "\(bubble.moreOutToMoney) more out to the money" }
        return "In the money"
    }
}

private struct Seat: View {
    let seat: SeatModel

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                switch seat.state {
                case .out:
                    Circle().fill(PokerColors.dangerWash)
                    Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(PokerColors.danger)
                case .cashed:
                    Circle().fill(PokerColors.pokerGold)
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(PokerColors.feltDeep)
                case .bubble:
                    Circle().strokeBorder(PokerColors.feltEdge, lineWidth: 1.5)
                case .money:
                    Circle().fill(PokerColors.pokerGold)
                }
            }
            .frame(width: 24, height: 24)
            // A fixed size, like the dot above it: 10 seats share a row at any text size.
            Text("\(seat.place)")
                .font(PokerType.barlowFixed(12).monospacedDigit())
                .foregroundStyle(PokerColors.chalk)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(description)
    }

    private var description: String {
        let place = ordinalOf(seat.place)
        return switch seat.state {
        case .out: "\(place), finished, not paid"
        case .cashed: "\(place), finished, paid"
        case .bubble: "\(place), still to play for, not paid"
        case .money: "\(place), still to play for, paid"
        }
    }
}

/// A card's eyebrow with its status at the other end; the status moves under it when the line is full.
private struct CardHeading<Status: View>: View {
    let title: String
    @ViewBuilder var status: () -> Status

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                PokerEyebrow(text: title)
                Spacer(minLength: PokerDimens.spacingSmall)
                status()
            }
            VStack(alignment: .leading, spacing: 4) {
                PokerEyebrow(text: title)
                status()
            }
        }
    }
}

/// Bounties claimed so far ("Dana · Ben" $5), what is still out there, and once there is a champion
/// their own bounty plus the unclaimed ones (PP-055). Food is noted as kept out of the prize pool.
private struct BountiesCard: View {
    let bounties: BountiesModel

    var body: some View {
        if bounties.perHeadCents > 0 || bounties.foodCents > 0 {
            PokerCard {
                if bounties.perHeadCents > 0 {
                    CardHeading(title: title) {
                        if bounties.stillOutCents > 0 {
                            Text("\(PayoutsText.money(bounties.stillOutCents)) still out there")
                                .font(PokerType.bodyMedium)
                                .foregroundStyle(PokerColors.chalk)
                        }
                    }
                    if bounties.claims.isEmpty && bounties.championName == nil {
                        Text("No knockouts yet.").font(PokerType.bodyMedium).foregroundStyle(PokerColors.chalk)
                    }
                    ForEach(bounties.claims) { claim in
                        BountyLine(name: claim.name, detail: claim.victims.joined(separator: ", "), cents: claim.cents)
                    }
                    if let champion = bounties.championName, bounties.championCents > 0 {
                        BountyLine(
                            name: champion,
                            detail: bounties.mode == .mystery ? "the envelopes left" : "own bounty and unclaimed",
                            cents: bounties.championCents
                        )
                    }
                }
                if bounties.foodCents > 0 {
                    Text("Food: \(PayoutsText.money(bounties.foodCents)), kept out of the prize pool.")
                        .font(PokerType.bodySmall)
                        .foregroundStyle(PokerColors.chalk)
                }
            }
        }
    }

    /// "Bounties · $5 a head", "Progressive bounties · $5 to start", "Mystery bounties · 9 envelopes".
    private var title: String {
        switch bounties.mode {
        case .standard: "Bounties · \(PayoutsText.money(bounties.perHeadCents)) a head"
        case .progressive: "Progressive bounties · \(PayoutsText.money(bounties.perHeadCents)) to start"
        case .mystery: "Mystery bounties · \(bounties.envelopes) \(bounties.envelopes == 1 ? "envelope" : "envelopes")"
        }
    }
}

private struct BountyLine: View {
    let name: String
    let detail: String
    let cents: Int64

    var body: some View {
        HStack(spacing: PokerDimens.spacingSmall) {
            (Text(name).foregroundStyle(PokerColors.cardWhite) + Text(" · \(detail)").foregroundStyle(PokerColors.chalk))
                .font(PokerType.bodyMedium)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(PayoutsText.money(cents)).font(PokerType.numberM).foregroundStyle(PokerColors.cardWhite)
        }
        .frame(minHeight: 32)
    }
}

#Preview {
    PayoutsTab()
        .environment(AppStore(folder: nil))
        .preferredColorScheme(.dark)
}
