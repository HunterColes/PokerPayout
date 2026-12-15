// Ports ColorUpPlanner from core/utils/ChipColorUp.kt, and core/utils/KeptBackEstimate.kt.

/// When to color up: the smallest chip in play is no longer needed once every blind and ante from some
/// level on is a multiple of the next chip up.
public enum ColorUpPlanner {
    /// Chips a common home set colors up into, from the smallest.
    private static let colorUpChain = [1, 5, 25, 100, 500, 1_000, 5_000, 25_000, 100_000]

    public static func nextChipUp(_ chip: Int) -> Int? { nextChipUp(chip, colorUpChain) }

    /// The first chip of `chain` above `chip` that is a multiple of it, or nil.
    public static func nextChipUp(_ chip: Int, _ chain: [Int]) -> Int? { chain.first { $0 > chip && $0 % chip == 0 } }

    /// Level index -> chip values no longer needed from that level on (in the order they drop out). Level
    /// 0 never appears. `chain` is the chips to color up into, ascending; a common home set's by default.
    public static func plan(_ levels: [BlindLevel], smallestChip: Int, chain: [Int]? = nil) -> [Int: [Int]] {
        let chain = chain ?? colorUpChain
        if levels.isEmpty || smallestChip <= 0 { return [:] }
        var result: [Int: [Int]] = [:]
        var chip = smallestChip
        var from = 1
        var dropsAt = nextChipUp(chip, chain).flatMap { firstLevelPayable(levels, $0, from) }
        while let level = dropsAt {
            result[level, default: []].append(chip)
            guard let next = nextChipUp(chip, chain) else { break }
            chip = next
            from = level
            dropsAt = nextChipUp(chip, chain).flatMap { firstLevelPayable(levels, $0, from) }
        }
        return result
    }

    /// `plan` for a whole set of chips: every chip (ascending) that has a larger multiple in the set drops
    /// out at the first level, no earlier than the chip before it, from which every amount is a multiple
    /// of that larger chip. Chips off the smallest chip's path count too.
    public static func planFor(_ levels: [BlindLevel], chips: [Int]) -> [Int: [Int]] {
        if levels.isEmpty { return [:] }
        var result: [Int: [Int]] = [:]
        var from = 1
        let set = Array(Set(chips.filter { $0 > 0 })).sorted()
        for chip in set {
            guard let next = nextChipUp(chip, set), let dropsAt = firstLevelPayable(levels, next, from) else { continue }
            result[dropsAt, default: []].append(chip)
            from = dropsAt
        }
        return result
    }

    /// When the clock colors up a chip that drops out from level index `levelIndex`: at the first break
    /// whose next level is that level or later, else on the level itself. The 0-based index into
    /// `breaksAfterLevelIndex`, or -1 for "on the level".
    public static func breakFor(_ levelIndex: Int, _ breaksAfterLevelIndex: [Int]) -> Int {
        breaksAfterLevelIndex.firstIndex { $0 + 1 >= levelIndex } ?? -1
    }

    /// First index >= `from` after which every amount is a multiple of `chip`, or nil if none.
    private static func firstLevelPayable(_ levels: [BlindLevel], _ chip: Int, _ from: Int) -> Int? {
        var index = levels.count
        while index > from && amounts(levels[index - 1]).allSatisfy({ $0 % chip == 0 }) { index -= 1 }
        return index < levels.count ? index : nil
    }

    private static func amounts(_ level: BlindLevel) -> [Int] { [level.smallBlind, level.bigBlind, level.ante].filter { $0 > 0 } }
}

/// How many stacks the chip set keeps back for rebuys and add-ons: an estimate from the Tournament's
/// settings. A rebuy or add-on counts as one starting stack. Rebuys with a cutoff: about half the players
/// rebuy once (players / 2, rounded up); with no cutoff, one each. Add-ons: one each. Together at most
/// `ChipSetSettings.reserveRange`'s top.
public struct KeptBackEstimate: Equatable, Sendable {
    public var rebuyStacks: Int
    public var addOnStacks: Int
    public var rebuyCutoff: Bool

    public init(rebuyStacks: Int, addOnStacks: Int, rebuyCutoff: Bool) {
        self.rebuyStacks = rebuyStacks
        self.addOnStacks = addOnStacks
        self.rebuyCutoff = rebuyCutoff
    }

    /// Rebuys and add-ons together, before the cap.
    public var wanted: Int { rebuyStacks + addOnStacks }
    /// The stacks to keep back: `wanted`, at most `maxStacks`.
    public var stacks: Int { min(wanted, Self.maxStacks) }
    /// `wanted` was more than the chip set keeps back.
    public var capped: Bool { wanted > Self.maxStacks }

    public static let maxStacks = ChipSetSettings.reserveRange.upperBound
    public static let none = KeptBackEstimate(rebuyStacks: 0, addOnStacks: 0, rebuyCutoff: false)

    /// The estimate for `players` with rebuys at `rebuyCents` and add-ons at `addOnCents` (0 = off), and
    /// rebuys until level `rebuyUntilLevel` (0 = no cutoff).
    public static func of(players: Int, rebuyCents: Int64, addOnCents: Int64, rebuyUntilLevel: Int) -> KeptBackEstimate {
        let seats = max(players, 0)
        let cutoff = rebuyUntilLevel > 0
        let rebuys = rebuyCents <= 0 ? 0 : (cutoff ? (seats + 1) / 2 : seats)
        let addOns = addOnCents > 0 ? seats : 0
        return KeptBackEstimate(rebuyStacks: rebuys, addOnStacks: addOns, rebuyCutoff: cutoff)
    }
}
