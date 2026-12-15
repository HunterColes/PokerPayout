// Ports tools-feature's poker/OddsInsights.kt (NextCard, NextCardBreakdown, the hand labels, outs and
// "By the river", DrawFinder) and RunOuts. Run-it-out boards come from SplitMix64, not Kotlin's Random,
// so a seed replays the same boards on the iPhone, though not Android's.

/// One card that can come next, and what it does: every seat's exact equity once it is out (0 for a
/// folded seat), and who leads then (nil when two or more share the top; on the river, the winner).
public struct NextCard: Equatable, Sendable {
    public var card: Int
    public var equityPct: [Double]
    public var leader: Int?
}

/// Every live next card on a flop (the turn) or a turn (the river), in deck order, and the seat whose
/// made hand is best right now (nil when made hands tie or a hand isn't fully known).
public struct NextCardBreakdown: Equatable, Sendable {
    public var cards: [NextCard]
    public var currentLeader: Int?

    /// How many next cards put `seat` in the lead.
    public func leadCount(_ seat: Int) -> Int { cards.filter { $0.leader == seat }.count }

    /// The next cards that put `seat` in the lead (its outs), in deck order.
    public func outs(_ seat: Int) -> [Int] { cards.filter { $0.leader == seat }.map(\.card) }

    /// Where `card` leads, or nil if it can't come.
    public func of(_ card: Int) -> NextCard? { cards.first { $0.card == card } }
}

/// A hand's made strength in table terms, from `OddsInsights.describe`.
public enum MadeKind: String, Sendable {
    /// Before the flop, a pocket pair; after it, a pocket pair below the board's top card.
    case pocketPair = "POCKET_PAIR"
    /// Before the flop: two different ranks (high, low); see `MadeHand.suited`.
    case unpaired = "UNPAIRED"
    case highCard = "HIGH_CARD"
    /// The only pair is on the board.
    case boardPair = "BOARD_PAIR"
    /// A pocket pair above every board card.
    case overpair = "OVERPAIR"
    case topPair = "TOP_PAIR"
    case secondPair = "SECOND_PAIR"
    case middlePair = "MIDDLE_PAIR"
    case bottomPair = "BOTTOM_PAIR"
    case twoPair = "TWO_PAIR"
    /// A pocket pair plus one on the board.
    case set = "SET"
    /// One hole card plus a pair on the board.
    case trips = "TRIPS"
    /// Three of a kind on the board alone.
    case boardTrips = "BOARD_TRIPS"
    case straight = "STRAIGHT"
    case flush = "FLUSH"
    case fullHouse = "FULL_HOUSE"
    case quads = "QUADS"
    case straightFlush = "STRAIGHT_FLUSH"
    case royalFlush = "ROYAL_FLUSH"
}

/// A made hand: what it is and the ranks that name it (0 = deuce ... 12 = ace).
public struct MadeHand: Equatable, Sendable {
    public var kind: MadeKind
    public var ranks: [Int] = []
    public var suited = false
}

/// What a hand can still become with one more card; flush draws before straight draws.
public enum Draw: String, Sendable {
    /// Four to the best flush still possible.
    case nutFlushDraw = "NUT_FLUSH_DRAW"
    case flushDraw = "FLUSH_DRAW"
    /// Four in a row, open at both ends: 8 outs.
    case openEnded = "OPEN_ENDED"
    /// Two different inside cards complete a straight: 8 outs.
    case doubleGutshot = "DOUBLE_GUTSHOT"
    /// One rank completes a straight: 4 outs.
    case gutshot = "GUTSHOT"
}

/// A hand right now: its made hand and its draws (named only on the flop and the turn), and the suit of
/// its flush draw if it has one (0...3 = c, d, h, s).
public struct HandDescription: Equatable, Sendable {
    public var made: MadeHand
    public var draws: [Draw]
    public var flushDrawSuit: Int?
}

/// A group of outs as people say them: "9 spades", "3 aces", "the Q♣".
public enum OutGroup: Equatable, Sendable {
    case suit(Int, count: Int)
    case rank(Int, count: Int)
    case single(Int)
}

/// One row of "By the river": how often a hand ends as `weakest` or, when `strongest` is higher, anything
/// from `weakest` up ("Flush+").
public struct OutlookRow: Equatable, Sendable {
    public var weakest: HandCategory
    public var strongest: HandCategory
    public var pct: Double
    public var isRange: Bool { strongest != weakest }
}

/// Plain-language insight on a hand: what it is and its draws, who is ahead right now, outs as people
/// count them, and a short "by the river".
public enum OddsInsights {
    private static let boardFlop = 3
    private static let boardTurn = 4
    private static let boardMax = 5
    /// Rows in "By the river".
    public static let outlookRows = 4
    /// The strongest categories merge into one "X+" row until it holds at least this many percent.
    public static let outlookBucketPct = 5.0
    /// Categories rarer than this many percent are left out of "By the river".
    private static let outlookMinPct = 0.05

    /// Names `hole` (two cards) on `board` (0 to 5): before the flop, the starting hand (a pocket pair, or
    /// two ranks suited or not). Nil unless `hole` has two cards and every card is different.
    public static func describe(hole: [Int], board: [Int]) -> HandDescription? {
        guard hole.count == 2, board.count <= boardMax, Set(hole + board).count == hole.count + board.count else { return nil }
        return board.count < boardFlop ? startingHand(hole) : postflop(hole, board)
    }

    /// The seat whose made hand is best right now; nil before the flop, when a contestant's hand isn't
    /// fully known, or when the best hands tie. Folded seats don't count.
    public static func madeLeader(_ request: OddsRequest) -> Int? {
        let contestants = request.seats.indices.filter { !request.seats[$0].folded }
        guard request.board.count >= boardFlop, !contestants.isEmpty, contestants.allSatisfy({ request.seats[$0].cards.count == 2 }) else { return nil }
        let boardMask = Cards.mask(request.board)
        let strengths = contestants.map { ($0, HandEvaluator.evaluate(Cards.mask(request.seats[$0].cards) | boardMask)) }
        let best = strengths.map(\.1).max()!
        let top = strengths.filter { $0.1 == best }
        return top.count == 1 ? top[0].0 : nil
    }

    /// The seat the next-card grid is drawn for: of the contestants not ahead right now, the one with the
    /// most cards that put it in the lead (then the higher equity, then the lower seat). Nil with fewer
    /// than two contestants.
    public static func focusSeat(_ breakdown: NextCardBreakdown, _ request: OddsRequest, equityPct: [Double]) -> Int? {
        let contestants = request.seats.indices.filter { !request.seats[$0].folded }
        guard contestants.count >= 2 else { return nil }
        let candidates = contestants.filter { $0 != breakdown.currentLeader }
        func key(_ seat: Int) -> (Int, Double, Int) { (breakdown.leadCount(seat), seat < equityPct.count ? equityPct[seat] : 0, -seat) }
        return candidates.max { key($0) < key($1) }
    }

    /// Groups `outs` the way people count them: the flush draw's suit first ("9 spades"), then the rest by
    /// rank, highest first ("3 aces"), then lone cards named ("the Q♣"). A suit or rank with one card left
    /// is named as a card.
    public static func groupOuts(_ outs: [Int], flushSuit: Int?) -> [OutGroup] {
        let suited = outs.filter { Cards.suit($0) == flushSuit }
        var groups: [OutGroup] = []
        var rest = outs
        if let flushSuit, suited.count >= 2 {
            groups.append(.suit(flushSuit, count: suited.count))
            rest = outs.filter { !suited.contains($0) }
        }
        let byRank = Dictionary(grouping: rest, by: Cards.rank)
        let ranks = byRank.keys.sorted(by: >)
        for rank in ranks where byRank[rank]!.count >= 2 { groups.append(.rank(rank, count: byRank[rank]!.count)) }
        for rank in ranks where byRank[rank]!.count == 1 { groups.append(.single(byRank[rank]![0])) }
        return groups
    }

    /// "By the river" from `categoryPct` (by `HandCategory` raw value, in percent): the strongest categories
    /// merged into one "X+" row until it holds at least `outlookBucketPct`, plus the most likely of the
    /// rest, `outlookRows` in all, most likely first. Categories under 0.05% are left out.
    public static func riverOutlook(_ categoryPct: [Double]) -> [OutlookRow] {
        func pct(_ c: HandCategory) -> Double { c.rawValue < categoryPct.count ? categoryPct[c.rawValue] : 0 }
        let present = HandCategory.allCases.filter { pct($0) >= outlookMinPct }.sorted(by: >)
        var rows: [OutlookRow]
        if present.count <= outlookRows {
            rows = present.map { OutlookRow(weakest: $0, strongest: $0, pct: pct($0)) }
        } else {
            // Merge from the strongest down, leaving outlookRows - 1 categories for their own rows
            var merged = 0
            var bucket = 0.0
            while merged < present.count - (outlookRows - 1) && (merged == 0 || bucket < outlookBucketPct) {
                bucket += pct(present[merged])
                merged += 1
            }
            let others = Array(present.dropFirst(merged)).sortedStable { pct($0) > pct($1) }.prefix(outlookRows - 1)
            rows = [OutlookRow(weakest: present[merged - 1], strongest: present[0], pct: bucket)]
                + others.map { OutlookRow(weakest: $0, strongest: $0, pct: pct($0)) }
        }
        return rows.sortedStable { $0.pct > $1.pct }
    }

    // MARK: - Made hands

    private static func startingHand(_ hole: [Int]) -> HandDescription {
        let ranks = hole.map(Cards.rank).sorted(by: >)
        let made = ranks[0] == ranks[1]
            ? MadeHand(kind: .pocketPair, ranks: [ranks[0]])
            : MadeHand(kind: .unpaired, ranks: ranks, suited: Cards.suit(hole[0]) == Cards.suit(hole[1]))
        return HandDescription(made: made, draws: [])
    }

    private static func postflop(_ hole: [Int], _ board: [Int]) -> HandDescription {
        let strength = HandEvaluator.evaluate(Cards.mask(hole + board))
        let category = HandEvaluator.category(strength)
        let made = madeHand(category, HandEvaluator.ranks(strength), hole, board)
        if board.count > boardTurn || category >= .flush { return HandDescription(made: made, draws: []) }
        let flush = DrawFinder.flushDraw(hole, board)
        var draws: [Draw] = []
        if let flush { draws.append(flush.nut ? .nutFlushDraw : .flushDraw) }
        if category < .straight, let straight = DrawFinder.straightDraw(hole, board) { draws.append(straight) }
        return HandDescription(made: made, draws: draws, flushDrawSuit: flush?.suit)
    }

    private static func madeHand(_ category: HandCategory, _ ranks: [Int], _ hole: [Int], _ board: [Int]) -> MadeHand {
        let holeRanks = hole.map(Cards.rank)
        switch category {
        case .pair:
            var seen = Set<Int>()
            let boardRanks = board.map(Cards.rank).filter { seen.insert($0).inserted }.sorted(by: >)
            return pairHand(ranks[0], holeRanks, boardRanks)
        case .trips: return tripsHand(ranks[0], holeRanks)
        case .twoPair: return MadeHand(kind: .twoPair, ranks: Array(ranks.prefix(2)))
        case .fullHouse: return MadeHand(kind: .fullHouse, ranks: Array(ranks.prefix(2)))
        case .straightFlush: return ranks[0] == Cards.ace ? MadeHand(kind: .royalFlush) : MadeHand(kind: .straightFlush, ranks: [ranks[0]])
        case .highCard: return MadeHand(kind: .highCard, ranks: [ranks[0]])
        case .straight: return MadeHand(kind: .straight, ranks: [ranks[0]])
        case .flush: return MadeHand(kind: .flush, ranks: [ranks[0]])
        case .quads: return MadeHand(kind: .quads, ranks: [ranks[0]])
        }
    }

    private static func pairHand(_ pair: Int, _ holeRanks: [Int], _ boardRanks: [Int]) -> MadeHand {
        let pocket = holeRanks[0] == holeRanks[1]
        let kind: MadeKind
        if pocket && holeRanks[0] == pair {
            kind = pair > boardRanks[0] ? .overpair : .pocketPair
        } else if !holeRanks.contains(pair) {
            kind = .boardPair
        } else if pair == boardRanks[0] {
            kind = .topPair
        } else if boardRanks.count > 1 && pair == boardRanks[1] {
            kind = .secondPair
        } else if pair == boardRanks.last {
            kind = .bottomPair
        } else {
            kind = .middlePair
        }
        return MadeHand(kind: kind, ranks: [pair])
    }

    private static func tripsHand(_ rank: Int, _ holeRanks: [Int]) -> MadeHand {
        let kind: MadeKind = holeRanks[0] == rank && holeRanks[1] == rank ? .set : holeRanks.contains(rank) ? .trips : .boardTrips
        return MadeHand(kind: kind, ranks: [rank])
    }
}

/// Flush and straight draws that use at least one hole card.
private enum DrawFinder {
    /// The suit of a four-card flush draw that uses a hole card, and whether it draws to the nuts; or nil.
    static func flushDraw(_ hole: [Int], _ board: [Int]) -> (suit: Int, nut: Bool)? {
        let all = hole + board
        guard let suit = (0..<Cards.suits).first(where: { s in
            all.filter { Cards.suit($0) == s }.count == 4 && hole.contains { Cards.suit($0) == s }
        }) else { return nil }
        let onBoard = Set(board.filter { Cards.suit($0) == suit }.map(Cards.rank))
        let bestUnseen = stride(from: Cards.ace, through: Cards.deuce, by: -1).first { !onBoard.contains($0) }!
        return (suit, hole.contains { Cards.suit($0) == suit && Cards.rank($0) == bestUnseen })
    }

    /// The straight draw that uses a hole card, if any.
    static func straightDraw(_ hole: [Int], _ board: [Int]) -> Draw? {
        let all = rankMask(hole + board)
        let boardOnly = rankMask(board)
        let completing = (Cards.deuce...Cards.ace).filter { r in
            let bit = 1 << r
            let top = HandEvaluator.straightTop[all | bit]
            return all & bit == 0 && top >= 0 && top != HandEvaluator.straightTop[boardOnly | bit]
        }
        if completing.isEmpty { return nil }
        if completing.count == 1 { return .gutshot }
        return isOpenEnded(all, completing) ? .openEnded : .doubleGutshot
    }

    /// Four ranks in a row (the ace also plays low) with a completing rank at each end.
    private static func isOpenEnded(_ ranks: Int, _ completing: [Int]) -> Bool {
        // Ace-low view: bit 0 is the ace as a one, bit r + 1 is rank r
        let ext = (ranks << 1) | (ranks & (1 << Cards.ace) != 0 ? 1 : 0)
        func rankAt(_ i: Int) -> Int { i == 0 ? Cards.ace : i - 1 }
        let window = (1 << 4) - 1
        return (1...(Cards.ranks + 1 - 4)).contains { start in
            ext & (window << start) == window << start
                && completing.contains(rankAt(start - 1))
                && start + 4 <= Cards.ranks && completing.contains(rankAt(start + 4))
        }
    }

    private static func rankMask(_ cards: [Int]) -> Int { cards.reduce(0) { $0 | (1 << Cards.rank($1)) } & 0x1FFF }
}

/// Run-it-out boards from a seeded shuffle, so a run can be replayed: the same request, seed and run
/// number always give the same cards.
public enum RunOuts {
    /// The rest of the board for run `run`, `count` times over (run it twice), dealt from one shuffle of
    /// the live deck without replacement: `count` lists of `5 - board.count` cards. Throws an
    /// `OddsInputError` if a hand isn't fully known, a card repeats, or the deck runs out.
    public static func deal(_ request: OddsRequest, seed: UInt64, run: Int, count: Int = 1) throws -> [[Int]] {
        precondition(count >= 1)
        let contestants = request.seats.filter { !$0.folded }
        let used = request.seats.flatMap(\.cards) + request.board + request.dead
        var deck = (0..<Cards.count).filter { !used.contains($0) }
        let per = 5 - request.board.count
        let problem: String? = contestants.count < 2 ? "At least two players must stay in the hand."
            : contestants.contains(where: { $0.cards.count != 2 }) ? "Every hand must be known to run it out."
            : Set(used).count != used.count ? "A card is used twice."
            : per * count > deck.count ? "Not enough cards left to deal."
            : nil
        if let problem { throw OddsInputError(message: problem) }
        var rng = SplitMix64(seed: OddsEngine.mix(seed, run))
        for j in 0..<(per * count) {
            let r = j + Int.random(in: 0..<(deck.count - j), using: &rng)
            deck.swapAt(j, r)
        }
        return (0..<count).map { Array(deck[($0 * per)..<(($0 + 1) * per)]) }
    }
}
