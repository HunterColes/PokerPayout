// Ports tools-feature's poker/HandEvaluator.kt.

/// Hold'em hand categories, weakest first; the raw value is the category number in a strength.
public enum HandCategory: Int, CaseIterable, Comparable, Sendable {
    case highCard, pair, twoPair, trips, straight, flush, fullHouse, quads, straightFlush

    public var displayName: String {
        switch self {
        case .highCard: "High card"
        case .pair: "Pair"
        case .twoPair: "Two pair"
        case .trips: "Three of a kind"
        case .straight: "Straight"
        case .flush: "Flush"
        case .fullHouse: "Full house"
        case .quads: "Four of a kind"
        case .straightFlush: "Straight flush"
        }
    }

    public static func < (a: HandCategory, b: HandCategory) -> Bool { a.rawValue < b.rawValue }
}

/// A fast evaluator for 5 to 7 cards.
///
/// A strength is an `Int`, higher wins and equal splits: bits 20...23 the category, then five 4-bit
/// ranks (bits 16...19 the first) that break ties in order. Per category they are: straight flush and
/// straight, the top card (a wheel's is the five); quads, the quad rank and kicker; full house, trips then
/// pair; flush and high card, the five cards high to low; trips, the trips and two kickers; two pair, high
/// pair, low pair, kicker; pair, the pair and three kickers. Unused positions are zero.
///
/// The work is a few bit operations on the four 13-bit suit masks plus two table lookups.
public enum HandEvaluator {
    /// Bit position of the category in a strength.
    static let categoryShift = 20
    private static let rankMask = 0x1FFF

    /// The top card of the best straight in a 13-bit rank mask (bit 0 = deuce), or -1; a wheel's is the five.
    static let straightTop: [Int] = (0..<(1 << 13)).map(straightTopSlow)

    /// The five highest ranks of a rank mask, packed as nibbles with the highest in bits 16...19.
    private static let top5: [Int] = (0..<(1 << 13)).map { topRanksSlow($0, 5) }

    /// Strength of the best five-card hand in `hand`, a card-set mask holding 5 to 7 cards.
    public static func evaluate(_ hand: UInt64) -> Int {
        let c = Int(hand & 0x1FFF)
        let d = Int((hand >> 16) & 0x1FFF)
        let h = Int((hand >> 32) & 0x1FFF)
        let s = Int((hand >> 48) & 0x1FFF)

        // With at most 7 cards a flush rules out quads and full houses, so it can return at once
        let flush = c.nonzeroBitCount >= 5 ? c : d.nonzeroBitCount >= 5 ? d : h.nonzeroBitCount >= 5 ? h : s.nonzeroBitCount >= 5 ? s : 0
        if flush != 0 {
            let top = straightTop[flush]
            return top >= 0
                ? (HandCategory.straightFlush.rawValue << 20) | (top << 16)
                : (HandCategory.flush.rawValue << 20) | top5[flush]
        }

        let ranks = c | d | h | s
        let quads = c & d & h & s
        if quads != 0 {
            let q = highest(quads)
            return (HandCategory.quads.rawValue << 20) | (q << 16) | (highest(ranks ^ (1 << q)) << 12)
        }

        // Ranks held at least twice / at least three times (no quads past this point)
        let twoPlus = (c & d) | (h & s) | ((c | d) & (h | s))
        let trips = (c & d & (h | s)) | (h & s & (c | d))
        if trips != 0 {
            let t = highest(trips)
            let fill = twoPlus ^ (1 << t) // other trips and pairs fill the boat
            if fill != 0 { return (HandCategory.fullHouse.rawValue << 20) | (t << 16) | (highest(fill) << 12) }
        }

        let straight = straightTop[ranks]
        if straight >= 0 { return (HandCategory.straight.rawValue << 20) | (straight << 16) }

        if trips != 0 {
            let t = highest(trips)
            // Two kickers: the top two nibbles of top5, moved to bits 8...15
            return (HandCategory.trips.rawValue << 20) | (t << 16) | ((top5[ranks ^ (1 << t)] >> 4) & 0xFF00)
        }

        if twoPlus != 0 {
            let p1 = highest(twoPlus)
            let rest = twoPlus ^ (1 << p1)
            if rest != 0 {
                let p2 = highest(rest)
                let kicker = highest(ranks ^ (1 << p1) ^ (1 << p2))
                return (HandCategory.twoPair.rawValue << 20) | (p1 << 16) | (p2 << 12) | (kicker << 8)
            }
            // Three kickers: the top three nibbles of top5, moved to bits 4...15
            return (HandCategory.pair.rawValue << 20) | (p1 << 16) | ((top5[ranks ^ (1 << p1)] >> 4) & 0xFFF0)
        }

        return (HandCategory.highCard.rawValue << 20) | top5[ranks]
    }

    /// Strength of the best five of `cards` (5 to 7 distinct cards); nil for anything else.
    public static func evaluate(_ cards: [Int]) -> Int? {
        guard (5...7).contains(cards.count), cards.allSatisfy({ (0..<Cards.count).contains($0) }) else { return nil }
        let mask = Cards.mask(cards)
        return Cards.count(mask) == cards.count ? evaluate(mask) : nil
    }

    public static func category(_ strength: Int) -> HandCategory { HandCategory(rawValue: strength >> categoryShift)! }

    /// The tie-break ranks of `strength` in use for its category, most significant first.
    public static func ranks(_ strength: Int) -> [Int] {
        let used = switch category(strength) {
        case .straightFlush, .straight: 1
        case .quads, .fullHouse: 2
        case .trips, .twoPair: 3
        case .pair: 4
        case .flush, .highCard: 5
        }
        return (0..<used).map { (strength >> (16 - 4 * $0)) & 0xF }
    }

    /// "Two pair, kings and fives", "Straight, nine high".
    public static func describe(_ strength: Int) -> String {
        let r = ranks(strength)
        switch category(strength) {
        case .straightFlush: return r[0] == Cards.ace ? "Royal flush" : "Straight flush, \(names[r[0]]) high"
        case .quads: return "Four \(plurals[r[0]])"
        case .fullHouse: return "Full house, \(plurals[r[0]]) full of \(plurals[r[1]])"
        case .flush: return "Flush, \(names[r[0]]) high"
        case .straight: return "Straight, \(names[r[0]]) high"
        case .trips: return "Three \(plurals[r[0]])"
        case .twoPair: return "Two pair, \(plurals[r[0]]) and \(plurals[r[1]])"
        case .pair: return "Pair of \(plurals[r[0]])"
        case .highCard: return names[r[0]].prefix(1).uppercased() + names[r[0]].dropFirst() + " high"
        }
    }

    static let names = ["deuce", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "jack", "queen", "king", "ace"]
    static let plurals = ["deuces", "threes", "fours", "fives", "sixes", "sevens", "eights", "nines", "tens", "jacks", "queens", "kings", "aces"]

    private static func highest(_ mask: Int) -> Int { Int.bitWidth - 1 - mask.leadingZeroBitCount }

    private static func straightTopSlow(_ mask: Int) -> Int {
        for top in stride(from: Cards.ace, through: 4, by: -1) where (0...4).allSatisfy({ mask & (1 << (top - $0)) != 0 }) {
            return top
        }
        let wheel = (1 << Cards.ace) | 0b1111 // A-2-3-4-5
        return mask & wheel == wheel ? 3 : -1
    }

    private static func topRanksSlow(_ mask: Int, _ k: Int) -> Int {
        var m = mask
        var packed = 0
        for _ in 0..<k {
            let r = m == 0 ? 0 : highest(m)
            packed = (packed << 4) | r
            if m != 0 { m ^= 1 << r }
        }
        return packed
    }
}
