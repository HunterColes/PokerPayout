import PokerPayoutKit
import SwiftUI

/// The clock's moment slot (Android's MomentSlot.kt): the champion once there is one, with "See the
/// results"; otherwise the big moment just reached ("Heads-up · Dana against Marcus") for half a minute.
struct MomentSlot: View {
    @Environment(AppStore.self) private var store
    @Environment(ClockModel.self) private var clock
    let state: ClockState
    let onResults: () -> Void

    var body: some View {
        if let champion = state.settlement.championId, state.settlement.players.count > 1 {
            card {
                Label {
                    Text("\(store.bank.name(champion)) is the champion")
                } icon: {
                    Image(systemName: "crown.fill")
                }
                .font(PokerType.barlow(26, relativeTo: .title2))
                .foregroundStyle(PokerColors.pokerGold)
                PokerButton(text: "See the results", variant: .text, small: true, action: onResults)
            }
        } else if let shown = clock.moment {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                if context.date < shown.until {
                    card {
                        HStack(spacing: PokerDimens.spacingMedium) {
                            Image(systemName: icon(shown.moment)).font(.system(size: 28)).foregroundStyle(PokerColors.pokerGold)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(title(shown.moment)).font(PokerType.barlow(26, relativeTo: .title2)).foregroundStyle(PokerColors.pokerGold)
                                Text(line(shown.moment)).font(PokerType.bodyMedium).foregroundStyle(PokerColors.cardWhite)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                    .onTapGesture { clock.dismissMoment() }
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint("Dismisses")
                }
            }
        }
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(PokerDimens.spacingDefault)
            .background(PokerColors.goldWash, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
            .overlay(RoundedRectangle(cornerRadius: PokerDimens.cornerCard).strokeBorder(PokerColors.pokerGold, lineWidth: 2))
            .accessibilityElement(children: .combine)
    }

    private func icon(_ moment: BigMoment) -> String {
        switch moment {
        case .bubble: "drop.fill"
        case .inTheMoney: "dollarsign.circle.fill"
        case .finalTable: "tablecells.fill"
        case .headsUp: "suit.spade.fill"
        case .champion: "crown.fill"
        }
    }

    private func title(_ moment: BigMoment) -> String {
        switch moment {
        case .bubble: "On the bubble"
        case .inTheMoney: "In the money!"
        case .finalTable: "Final table"
        case .headsUp: "Heads-up"
        case .champion: "Champion"
        }
    }

    private func line(_ moment: BigMoment) -> String {
        switch moment {
        case .bubble: return "One more out, then everyone left is paid."
        case .inTheMoney:
            let lowest = state.settlement.payoutTable.places.map(\.amountCents).min() ?? 0
            return "Everyone left wins at least \(SetupText.money(lowest))."
        case .finalTable:
            return "\(state.playersLeft) \(state.playersLeft == 1 ? "player left, at one table." : "players left, all at one table.")"
        case .headsUp:
            let left = state.settlement.players.map(\.playerId).filter { state.settlement.standings.placeOf($0) == nil }
            return left.count == 2 ? "\(store.bank.name(left[0])) against \(store.bank.name(left[1]))" : "Two players left."
        case .champion: return ""
        }
    }
}

/// The champion's screen (S29, Android's WinnerScreen.kt): the champion, what they win, the places
/// paid, and the way to the Bank to pay everyone.
struct WinnerScreen: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let settlement = store.settlement()
        let champion = settlement.championId.flatMap { settlement.forPlayer($0) }
        ScrollView {
            VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
                HStack {
                    Spacer()
                    PokerIconButton(systemImage: "xmark", label: "Back to the clock", tint: PokerColors.cardWhite) { dismiss() }
                }
                if let champion {
                    VStack(spacing: 8) {
                        Image(systemName: "crown.fill").font(.system(size: 52)).foregroundStyle(PokerColors.pokerGold)
                        PokerEyebrow(text: "Champion", color: PokerColors.pokerGold)
                        Text(store.bank.name(champion.playerId))
                            .font(PokerType.barlowFixed(64))
                            .foregroundStyle(PokerColors.pokerGold)
                            .lineLimit(1)
                            .minimumScaleFactor(0.4)
                        Text("Wins \(SetupText.money(champion.prizeCents))").font(PokerType.barlow(34, relativeTo: .title)).foregroundStyle(PokerColors.cardWhite)
                        let bounties = champion.knockoutBountyCents + champion.kingsBountyCents + champion.unclaimedBountyCents
                        if bounties > 0 {
                            Text("Plus \(SetupText.money(bounties)) in bounties").font(PokerType.bodyMedium).foregroundStyle(PokerColors.chalk)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 28)
                    .background(PokerColors.feltDeep, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
                    .overlay(RoundedRectangle(cornerRadius: PokerDimens.cornerCard).strokeBorder(PokerColors.pokerGold, lineWidth: 2))
                    .accessibilityElement(children: .combine)
                }
                PokerEyebrow(text: "Payouts")
                ForEach(Array(settlement.payoutTable.places.enumerated()), id: \.offset) { index, place in
                    if index > 0 { PokerDivider() }
                    HStack(spacing: PokerDimens.spacingMedium) {
                        Text(ordinalOf(place.place)).font(PokerType.numberAmount)
                            .foregroundStyle(place.place == 1 ? PokerColors.pokerGold : PokerColors.cardWhite)
                            .frame(width: 52, alignment: .leading)
                        Text(settlement.standings.playerAt(place.place).map { store.bank.name($0) } ?? "")
                            .font(PokerType.bodyLarge).foregroundStyle(PokerColors.cardWhite)
                        Spacer()
                        Text(SetupText.money(place.amountCents)).font(PokerType.numberL)
                            .foregroundStyle(place.place == 1 ? PokerColors.pokerGold : PokerColors.cardWhite)
                    }
                    .padding(.vertical, 6)
                    .accessibilityElement(children: .combine)
                }
                Text("Pay everyone in the Bank, then save this night to History.")
                    .font(PokerType.bodyMedium).foregroundStyle(PokerColors.chalk)
                PokerButton(text: "Pay out in the Bank", systemImage: "banknote", fullWidth: true) {
                    store.tab = .bank
                    dismiss()
                }
            }
            .padding(PokerDimens.gutter)
        }
        .background(PokerColors.pokerBlack)
    }
}
