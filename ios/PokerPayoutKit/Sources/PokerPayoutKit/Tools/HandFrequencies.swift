// Ports tools-feature's poker/HandFrequencies.kt.

/// The ten poker hands, best first.
public enum HandRank: CaseIterable, Sendable {
    case royalFlush, straightFlush, fourOfAKind, fullHouse, flush, straight, threeOfAKind, twoPair, onePair, highCard
}

/// How often each hand is the best five of seven cards (your two and the five on the board): the counts of
/// all 133,784,560 seven-card hands.
public enum SevenCardFrequencies {
    public static let total: Int64 = 133_784_560

    public static let counts: [(HandRank, Int64)] = [
        (.royalFlush, 4_324), (.straightFlush, 37_260), (.fourOfAKind, 224_848), (.fullHouse, 3_473_184),
        (.flush, 4_047_644), (.straight, 6_180_020), (.threeOfAKind, 6_461_620), (.twoPair, 31_433_400),
        (.onePair, 58_627_800), (.highCard, 23_294_460),
    ]

    public static func count(_ rank: HandRank) -> Int64 { counts.first { $0.0 == rank }!.1 }

    /// Share of all seven-card hands, in percent.
    public static func percent(_ rank: HandRank) -> Double { Double(count(rank)) * 100 / Double(total) }

    /// "1 in N": how many seven-card hands per one of these.
    public static func oneIn(_ rank: HandRank) -> Double { Double(total) / Double(count(rank)) }
}
