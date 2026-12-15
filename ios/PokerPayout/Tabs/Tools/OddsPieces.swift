import PokerPayoutKit
import SwiftUI

// MARK: - Words (Android's OddsLabels.kt and OddsFormat)

/// The odds screens' English: hand labels, outs as people count them, cards in running text, numbers.
enum OddsWords {
    static let names = ["deuce", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "jack", "queen", "king", "ace"]
    static let plurals = ["deuces", "threes", "fours", "fives", "sixes", "sevens", "eights", "nines", "tens", "jacks", "queens", "kings", "aces"]
    static let suitPlurals = ["clubs", "diamonds", "hearts", "spades"]
    static let categories = ["High card", "Pair", "Two pair", "Trips", "Straight", "Flush", "Full house", "Quads", "Straight flush"]

    static func player(_ seat: Int) -> String { "Player \(seat + 1)" }

    /// "A", "K", "10", "2".
    static func rank(_ rank: Int) -> String { rank == 8 ? "10" : String(Cards.rankChars[rank]) }

    /// "Q♣", "10♦" in running text (the variation selector keeps the suit a text glyph, not an emoji).
    static func card(_ card: Int) -> String { rank(Cards.rank(card)) + ["♣", "♦", "♥", "♠"][Cards.suit(card)] + "\u{FE0E}" }

    /// "Ace of spades", as VoiceOver says a card.
    static func spoken(_ card: Int) -> String {
        let r = Cards.rank(card)
        let rank = [12: "Ace", 11: "King", 10: "Queen", 9: "Jack"][r] ?? rank(r)
        return "\(rank) of \(suitPlurals[Cards.suit(card)])"
    }

    /// "56.1", half up.
    static func oneDecimal(_ x: Double) -> String { String(format: "%.1f", (x * 10).rounded(.toNearestOrAwayFromZero) / 10) }
    /// "56.06": exact results only.
    static func twoDecimals(_ x: Double) -> String { String(format: "%.2f", (x * 100).rounded(.toNearestOrAwayFromZero) / 100) }
    /// "1,712,304".
    static func grouped(_ n: Int) -> String { n.formatted(.number.grouping(.automatic).locale(Locale(identifier: "en_US"))) }

    /// A seat's hand: "Overpair, queens"; with draws "Top pair, jacks + gutshot"; draws alone over a weak hand.
    static func hand(_ d: HandDescription) -> String {
        let draws = d.draws.map(draw)
        let weak = d.made.kind == .highCard || d.made.kind == .boardPair
        let pieces = weak && !draws.isEmpty ? draws : [made(d.made)] + draws
        let text = pieces.joined(separator: " + ")
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    private static func draw(_ draw: Draw) -> String {
        switch draw {
        case .nutFlushDraw: "nut flush draw"
        case .flushDraw: "flush draw"
        case .openEnded: "open-ended straight draw"
        case .doubleGutshot: "double gutshot"
        case .gutshot: "gutshot"
        }
    }

    /// The made hand, lower case: "overpair, queens", "ace-king suited".
    private static func made(_ m: MadeHand) -> String {
        let r = m.ranks
        switch m.kind {
        case .unpaired: return "\(names[r[0]])-\(names[r[1]]) \(m.suited ? "suited" : "offsuit")"
        case .highCard: return "\(names[r[0]]) high"
        case .straight: return "straight, \(names[r[0]]) high"
        case .flush: return "flush, \(names[r[0]]) high"
        case .straightFlush: return "straight flush, \(names[r[0]]) high"
        case .twoPair: return "two pair, \(plurals[r[0]]) and \(plurals[r[1]])"
        case .fullHouse: return "full house, \(plurals[r[0]]) full of \(plurals[r[1]])"
        case .royalFlush: return "royal flush"
        case .pocketPair: return "pocket \(plurals[r[0]])"
        case .boardPair: return "board pair, \(plurals[r[0]])"
        case .overpair: return "overpair, \(plurals[r[0]])"
        case .topPair: return "top pair, \(plurals[r[0]])"
        case .secondPair: return "second pair, \(plurals[r[0]])"
        case .middlePair: return "middle pair, \(plurals[r[0]])"
        case .bottomPair: return "bottom pair, \(plurals[r[0]])"
        case .set: return "set of \(plurals[r[0]])"
        case .trips: return "trips, \(plurals[r[0]])"
        case .boardTrips: return "three \(plurals[r[0]]) on the board"
        case .quads: return "four \(plurals[r[0]])"
        }
    }

    /// The made hand inside a sentence: "ace-high", "a pair of queens", "a flush".
    static func phrase(_ m: MadeHand) -> String {
        let r = m.ranks
        switch m.kind {
        case .highCard, .unpaired: return "\(names[r[0]])-high"
        case .twoPair: return "two pair, \(plurals[r[0]]) and \(plurals[r[1]])"
        case .set: return "a set of \(plurals[r[0]])"
        case .trips, .boardTrips: return "trip \(plurals[r[0]])"
        case .quads: return "four \(plurals[r[0]])"
        case .straight: return "a straight"
        case .flush: return "a flush"
        case .fullHouse: return "a full house"
        case .straightFlush: return "a straight flush"
        case .royalFlush: return "royal flush"
        default: return "a pair of \(plurals[r[0]])"
        }
    }

    /// "9 spades, 3 aces, 3 kings and the Q♣".
    static func outs(_ groups: [OutGroup]) -> String {
        list(groups.map { group in
            switch group {
            case let .suit(suit, count): "\(count) \(suitPlurals[suit])"
            case let .rank(rank, count): "\(count) \(plurals[rank])"
            case let .single(card): "the \(self.card(card))"
            }
        })
    }

    /// "a, b and c".
    static func list(_ items: [String]) -> String {
        guard let last = items.last else { return "" }
        return items.count == 1 ? last : "\(items.dropLast().joined(separator: ", ")) and \(last)"
    }

    /// The street a board of `cards` is on; a part-dealt flop is still "Flop".
    static func street(_ cards: Int) -> String {
        switch cards {
        case 0: "Preflop"
        case 1...3: "Flop"
        case 4: "Turn"
        default: "River"
        }
    }
}

// MARK: - Cards

enum OddsCardSize {
    case small, medium, large

    var size: CGSize {
        switch self {
        case .small: CGSize(width: 28, height: 40)
        case .medium: CGSize(width: 44, height: 62)
        case .large: CGSize(width: 58, height: 82)
        }
    }

    var corner: CGFloat { self == .small ? 4 : self == .medium ? 6 : 7 }
    var rank: CGFloat { self == .small ? 15 : self == .medium ? 22 : 30 }
    var pip: CGFloat { self == .small ? 12 : self == .medium ? 20 : 27 }
}

/// A card face: the rank top left and the pip bottom right, red and black or the four-colour deck's blue
/// diamonds and green clubs. Dimmed for a folded hand; a gold edge for a card just dealt.
struct OddsCard: View {
    let card: Int
    var size: OddsCardSize = .medium
    var fourColour = false
    var dim = false
    var fresh = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size.corner)
        VStack(alignment: .leading, spacing: 0) {
            Text(OddsWords.rank(Cards.rank(card)))
                .font(PokerType.barlowFixed(size.rank, .bold))
                .minimumScaleFactor(0.6).lineLimit(1)
            Spacer(minLength: 0)
            Image(systemName: Self.symbol(Cards.suit(card)))
                .font(.system(size: size.pip))
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .foregroundStyle(Self.ink(Cards.suit(card), fourColour))
        .padding(size == .small ? 3 : 5)
        .frame(width: size.size.width, height: size.size.height)
        .background(PokerColors.cardWhite, in: shape)
        .overlay { if fresh { shape.strokeBorder(PokerColors.pokerGold, lineWidth: 2) } }
        .opacity(dim ? 0.4 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(OddsWords.spoken(card))
    }

    static func symbol(_ suit: Int) -> String { ["suit.club.fill", "suit.diamond.fill", "suit.heart.fill", "suit.spade.fill"][suit] }

    /// Red and black, or blue diamonds and green clubs in the four-colour deck.
    static func ink(_ suit: Int, _ fourColour: Bool) -> Color {
        switch suit {
        case 1: fourColour ? Color(hex: 0x1A5FD0) : PokerColors.suitRed
        case 0: fourColour ? Color(hex: 0x0A7A3D) : PokerColors.suitBlack
        case 2: PokerColors.suitRed
        default: PokerColors.suitBlack
        }
    }
}

/// A place for a card that isn't there: empty (dashed), the next to fill (gold, pulsing), or random (a card
/// back with "?").
struct CardSlotView: View {
    enum State { case empty, next, random }
    let state: State
    var size: OddsCardSize = .medium
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @SwiftUI.State private var pulse = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size.corner)
        ZStack {
            switch state {
            case .empty:
                shape.strokeBorder(PokerColors.chalkDim, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            case .next:
                shape.fill(PokerColors.pokerGold.opacity(0.08))
                shape.strokeBorder(PokerColors.pokerGold.opacity(pulse ? 1 : 0.4), lineWidth: reduceMotion ? 3 : 2)
                Image(systemName: "plus").font(.system(size: 18, weight: .bold)).foregroundStyle(PokerColors.pokerGold)
            case .random:
                shape.fill(PokerColors.feltHigh)
                shape.strokeBorder(PokerColors.darkGold, lineWidth: 1.5)
                Text("?").font(PokerType.barlowFixed(20, .bold)).foregroundStyle(PokerColors.pokerGold)
            }
        }
        .frame(width: size.size.width, height: size.size.height)
        .onAppear {
            guard state == .next, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) { pulse = true }
        }
    }
}

/// A slot's card, or the slot standing in for it.
struct CardOrSlot: View {
    let value: SlotValue
    var isTarget = false
    var fourColour = false
    var dim = false
    var size: OddsCardSize = .medium

    var body: some View {
        switch value {
        case let .known(card): OddsCard(card: card, size: size, fourColour: fourColour, dim: dim)
        case .random: CardSlotView(state: isTarget ? .next : .random, size: size).id(isTarget)
        case .empty: CardSlotView(state: isTarget ? .next : .empty, size: size).id(isTarget)
        }
    }
}

// MARK: - Equity

/// "56.1%" with a smaller chalk "%", "≈67.1%" while estimating, or a dash with no number yet.
struct EquityText: View {
    let equityPct: Double?
    let estimate: Bool
    var size: CGFloat = 32

    var body: some View {
        Group {
            if let equityPct {
                Text("\(estimate ? "≈" : "")\(OddsWords.oneDecimal(equityPct))")
                    .foregroundStyle(PokerColors.cardWhite)
                + Text("%").font(PokerType.barlowFixed(size * 0.53, .semiBold)).foregroundStyle(PokerColors.chalk)
            } else {
                Text("—").foregroundStyle(PokerColors.chalkDim)
            }
        }
        .font(PokerType.barlowFixed(size, .semiBold).monospacedDigit())
        .lineLimit(1)
        .fixedSize()
    }
}

/// Win in gold and the tie share in a lighter gold on a deep track; an estimate is a little faded.
struct EquityBar: View {
    let win: Double
    let tie: Double
    var estimate = false
    var large = false

    var body: some View {
        let height: CGFloat = large ? 10 : 6
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(PokerColors.feltDeep)
                HStack(spacing: 0) {
                    Rectangle().fill(PokerColors.pokerGold).frame(width: geo.size.width * min(max(win, 0), 1))
                    Rectangle().fill(PokerColors.pokerGold.opacity(0.45)).frame(width: geo.size.width * min(max(tie, 0), 1))
                }
                .clipShape(Capsule())
                .opacity(estimate ? 0.75 : 1)
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// A small rounded label: gold ("Favourite") or muted ("Folded").
struct OddsPill: View {
    let text: String
    var gold = true

    var body: some View {
        Text(text)
            .font(PokerType.barlow(13, .semiBold, relativeTo: .caption))
            .foregroundStyle(gold ? PokerColors.feltDeep : PokerColors.chalk)
            .padding(.horizontal, 8).padding(.vertical, 2)
            .background(gold ? PokerColors.pokerGold : PokerColors.feltDeep, in: Capsule())
    }
}

/// A felt card holding one part of the screen.
struct OddsSection<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .padding(.horizontal, 14).padding(.vertical, PokerDimens.spacingMedium)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PokerColors.feltGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
    }
}

/// A gold eyebrow and a short chalk note on the right, wrapping under it if it must.
struct OddsSectionHeader: View {
    let title: String
    let note: String?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                PokerEyebrow(text: title, color: PokerColors.pokerGold).fixedSize()
                Spacer(minLength: PokerDimens.spacingMedium)
                if let note { Text(note).font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk).fixedSize() }
            }
            VStack(alignment: .leading, spacing: 2) {
                PokerEyebrow(text: title, color: PokerColors.pokerGold)
                if let note { Text(note).font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk) }
            }
        }
    }
}

// MARK: - Keypad

/// The docked rank-then-suit keypad (S8): pick a rank (it turns gold), then a suit, and the card goes in the
/// slot being filled; the keypad moves to the next empty slot. A suit already on the table for that rank is
/// greyed and struck, and so is a rank with all four out.
struct CardKeypad: View {
    let model: OddsModel
    let target: SlotRef

    var body: some View {
        VStack(spacing: 4) {
            header
            let ranks = Array((0...12).reversed())
            VStack(spacing: 4) {
                HStack(spacing: 4) { ForEach(ranks.prefix(7), id: \.self) { rankKey($0) } }
                HStack(spacing: 4) {
                    ForEach(ranks.suffix(6), id: \.self) { rankKey($0) }
                    key(background: PokerColors.darkGreen, enabled: true, label: "Delete card", action: model.backspace) {
                        Image(systemName: "delete.left").font(.system(size: 20)).foregroundStyle(PokerColors.chalk)
                    }
                }
                HStack(spacing: 4) { ForEach([3, 2, 1, 0], id: \.self) { suitKey($0) } }
            }
        }
        .padding(.horizontal, 6).padding(.top, 6).padding(.bottom, 10)
        .background(PokerColors.feltDeep, in: UnevenRoundedRectangle(topLeadingRadius: 24, topTrailingRadius: 24))
        .overlay(alignment: .top) { Rectangle().fill(PokerColors.darkGold).frame(height: 1).padding(.horizontal, 20) }
    }

    /// "Player 2 · card 2" (the card number in gold), then Random and Done.
    private var header: some View {
        let (what, which): (String, String?) = switch target {
        case let .hole(seat, index): (OddsWords.player(seat), "card \(index + 1)")
        case let .board(index): index < 3 ? ("Flop", "card \(index + 1)") : (index == 3 ? "Turn" : "River", nil)
        }
        return HStack(spacing: 4) {
            (Text(what).foregroundStyle(PokerColors.cardWhite) + Text(which.map { " · \($0)" } ?? "").foregroundStyle(PokerColors.pokerGold))
                .font(PokerType.titleMedium)
                .frame(maxWidth: .infinity, minHeight: PokerDimens.minTouch, alignment: .leading)
                .padding(.leading, 8)
            if case .hole = target {
                PokerButton(text: "Random", systemImage: "dice", variant: .text, small: true) { model.randomHand() }
            }
            PokerButton(text: "Done", variant: .text, small: true) { model.closeKeypad() }
        }
    }

    private func rankKey(_ rank: Int) -> some View {
        let free = (0..<4).contains { model.table.canPlace(target, Cards.of(rank: rank, suit: $0)) }
        let picked = model.keypad.rank == rank
        let spoken = [12: "Ace", 11: "King", 10: "Queen", 9: "Jack"][rank] ?? OddsWords.rank(rank)
        return key(background: picked ? PokerColors.pokerGold : PokerColors.darkGreen, enabled: free,
                   label: free ? spoken : "\(spoken), all four are out", selected: picked) { model.pickRank(rank) } content: {
            Text(OddsWords.rank(rank))
                .font(PokerType.barlowFixed(24, .semiBold))
                .strikethrough(!free)
                .foregroundStyle(picked ? PokerColors.feltDeep : free ? PokerColors.cardWhite : PokerColors.chalkDim)
        }
    }

    private func suitKey(_ suit: Int) -> some View {
        let rank = model.keypad.rank
        let used = rank.map { !model.table.canPlace(target, Cards.of(rank: $0, suit: suit)) } ?? false
        let name = OddsWords.suitPlurals[suit].capitalized
        let label = rank == nil ? "\(name), pick a rank first" : used ? "\(name), already out" : name
        let ink = used ? PokerColors.chalkDim : OddsCard.ink(suit, model.fourColourDeck)
        return key(background: used ? PokerColors.darkGreen : PokerColors.cardWhite, enabled: rank != nil && !used,
                   label: label, height: 56, corner: PokerDimens.cornerControl) { model.pickSuit(suit) } content: {
            ZStack {
                Image(systemName: OddsCard.symbol(suit)).font(.system(size: 28)).foregroundStyle(ink.opacity(rank == nil ? 0.55 : 1))
                if used { Rectangle().fill(PokerColors.chalkDim).frame(width: 30, height: 2).rotationEffect(.degrees(-35)) }
            }
        }
    }

    private func key<Content: View>(background: Color, enabled: Bool, label: String, selected: Bool = false, height: CGFloat = 48,
                                     corner: CGFloat = 10, action: @escaping () -> Void, @ViewBuilder content: () -> Content) -> some View {
        Button(action: action) {
            content()
                .frame(maxWidth: .infinity, minHeight: height)
                .background(background, in: RoundedRectangle(cornerRadius: corner))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}
