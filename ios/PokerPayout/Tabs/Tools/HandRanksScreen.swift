import PokerPayoutKit
import SwiftUI

/// Hand ranks (S12, Android's HandRanksScreen.kt): the ten hands best to worst, each with an example on
/// small card faces (the cards that make the hand bright, kickers dim), how ties break, and how often it
/// comes up by the river (`SevenCardFrequencies`).
struct HandRanksScreen: View {
    @Environment(AppStore.self) private var store

    private static let hands: [(HandRank, String, String, String)] = [
        (.royalFlush, "Royal flush", "A-K-Q-J-10, one suit · the best hand there is", "As Ks Qs Js 10s"),
        (.straightFlush, "Straight flush", "Five in a row, one suit · top card breaks ties", "9h 8h 7h 6h 5h"),
        (.fourOfAKind, "Four of a kind", "Four of one rank · the kicker breaks ties", "Qc Qd Qh Qs 7c*"),
        (.fullHouse, "Full house", "Three plus a pair · higher three wins", "Ks Kh Kd 5c 5s"),
        (.flush, "Flush", "Any five of one suit · compare from the top card down", "Ah Jh 8h 4h 2h"),
        (.straight, "Straight", "Five in a row · an ace plays high or low", "10s 9d 8c 7h 6s"),
        (.threeOfAKind, "Three of a kind", "Three of one rank · two kickers", "Jc Jd Jh 9s* 4c*"),
        (.twoPair, "Two pair", "Top pair first, then the second, then the kicker", "As Ah Kc Kd 8s*"),
        (.onePair, "One pair", "The pair, then three kickers in order", "Qc Qd 10s* 7h* 3c*"),
        (.highCard, "High card", "Nothing made · highest card, then the next", "As Jd* 9c* 8h* 5s*"),
    ]

    var body: some View {
        VStack(spacing: 0) {
            PokerTopBar(title: "Hand ranks", subtitle: "Best to worst · how often by the river", back: { store.toolsPath.removeLast() })
            ScrollView {
                VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
                    VStack(spacing: 0) {
                        ForEach(Array(Self.hands.enumerated()), id: \.offset) { index, hand in
                            if index > 0 { PokerDivider() }
                            HandRow(number: index + 1, rank: hand.0, name: hand.1, rule: hand.2, cards: hand.3)
                        }
                    }
                    .padding(.horizontal, PokerDimens.spacingMedium)
                    .padding(.vertical, 4)
                    .background(PokerColors.feltGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
                    Text("Same hand? Kickers decide; suits never do. Bright cards make the hand, dim cards are kickers. Odds: share of all \(SevenCardFrequencies.total.formatted()) seven-card hands.")
                        .font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk).padding(.horizontal, 6)
                }
                .padding(.horizontal, PokerDimens.gutter)
                .padding(.bottom, 90)
            }
        }
        .background(PokerColors.pokerBlack)
        .toolbar(.hidden, for: .navigationBar)
    }

    /// "0.003", "0.17", "2.6": a share of all hands, with enough places to show.
    static func share(_ rank: HandRank) -> String {
        let percent = SevenCardFrequencies.percent(rank)
        return String(format: percent >= 1 ? "%.1f" : percent >= 0.01 ? "%.2f" : "%.3f", percent)
    }

    /// "30,940", "4.3": whole numbers from 10, one decimal below.
    static func oneIn(_ rank: HandRank) -> String {
        let n = SevenCardFrequencies.oneIn(rank)
        return n >= 10 ? Int(n.rounded()).formatted() : String(format: "%.1f", n)
    }

    private struct HandRow: View {
        let number: Int
        let rank: HandRank
        let name: String
        let rule: String
        let cards: String

        var body: some View {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top) {
                    Text("\(number)").font(PokerType.numberM).foregroundStyle(PokerColors.chalk).frame(width: 26)
                    Text(name).font(PokerType.bodyLarge.weight(.medium)).foregroundStyle(PokerColors.cardWhite)
                    Spacer()
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("\(HandRanksScreen.share(rank))%").font(PokerType.numberM).foregroundStyle(PokerColors.cardWhite)
                        Text("1 in \(HandRanksScreen.oneIn(rank))").font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                    }
                }
                HStack(spacing: 4) {
                    ForEach(Array(cards.split(separator: " ").enumerated()), id: \.offset) { _, card in
                        CardFace(text: String(card))
                    }
                }
                .padding(.leading, 34)
                Text(rule).font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk).padding(.leading, 34)
            }
            .padding(.vertical, PokerDimens.spacingMedium)
            .accessibilityElement(children: .combine)
        }
    }
}

/// A small card face: "As" is the ace of spades; a trailing "*" marks a kicker, drawn dim.
struct CardFace: View {
    let text: String

    var body: some View {
        let kicker = text.hasSuffix("*")
        let card = kicker ? String(text.dropLast()) : text
        let suit = card.last!
        let rank = String(card.dropLast())
        let red = suit == "h" || suit == "d"
        let symbol = ["s": "suit.spade.fill", "h": "suit.heart.fill", "d": "suit.diamond.fill", "c": "suit.club.fill"][String(suit)]!
        VStack(alignment: .leading, spacing: 0) {
            Text(rank).font(PokerType.barlowFixed(17))
            Spacer(minLength: 0)
            Image(systemName: symbol).font(.system(size: 13)).frame(maxWidth: .infinity, alignment: .trailing)
        }
        .foregroundStyle(red ? PokerColors.suitRed : PokerColors.suitBlack)
        .padding(4)
        .frame(width: 30, height: 42)
        .background(PokerColors.cardWhite, in: RoundedRectangle(cornerRadius: 4))
        .opacity(kicker ? 0.45 : 1)
        .accessibilityLabel(Self.spoken(rank: rank, suit: suit) + (kicker ? ", kicker" : ""))
    }

    static func spoken(rank: String, suit: Character) -> String {
        let ranks = ["A": "Ace", "K": "King", "Q": "Queen", "J": "Jack"]
        let suits: [Character: String] = ["s": "spades", "h": "hearts", "d": "diamonds", "c": "clubs"]
        return "\(ranks[rank] ?? rank) of \(suits[suit] ?? "")"
    }
}
