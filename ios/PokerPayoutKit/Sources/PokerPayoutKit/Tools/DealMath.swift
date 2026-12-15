// Ports tools-feature's table/DealMath.kt (Deal, DealProblem, DealMath, Icm, Apportion).
import Foundation

/// A deal at the end of a tournament (the chop): what each player still in takes now. `icm` and
/// `chipChop` are in cents, one per player in the order the stacks were given; both add up to `splitCents`
/// (the prizes left, less `forWinnerCents`, which is kept back and played for). `floorCents` is the
/// smallest prize left.
public struct Deal: Equatable, Sendable {
    public var icm: [Int64]
    public var chipChop: [Int64]
    public var splitCents: Int64
    public var forWinnerCents: Int64
    public var floorCents: Int64
}

/// Why a deal can't be worked out yet.
public enum DealProblem: Equatable, Sendable {
    /// A player has no chips entered (or none at all).
    case missingChips
    /// The prizes add up to nothing.
    case noPrizes
    /// `place` pays more than the place above it.
    case prizesGoUp(place: Int)
    /// More kept back for the winner than 1st pays over 2nd.
    case tooMuchForWinner(maxCents: Int64)
}

/// The deal maker's maths, in whole cents: ICM (Malmuth-Harville) and a chip chop, side by side. Saving
/// some for the winner takes it off 1st before the split. Both splits add up to the money shared out to the
/// cent: each amount is rounded down and the cents left go to the largest remainders.
public enum DealMath {
    public static let minPlayers = 2
    public static let maxPlayers = 10

    /// The most that can be kept back for the winner: what 1st pays over 2nd.
    public static func maxForWinner(_ prizes: [Int64]) -> Int64 {
        max((prizes.first ?? 0) - (prizes.count > 1 ? prizes[1] : 0), 0)
    }

    /// What stops a deal for these stacks and prizes (1st first), or nil if nothing does.
    public static func problem(stacks: [Int64?], prizes: [Int64], forWinnerCents: Int64) -> DealProblem? {
        if stacks.contains(where: { ($0 ?? 0) <= 0 }) { return .missingChips }
        if prizes.reduce(0, +) <= 0 { return .noPrizes }
        if let up = (1..<max(prizes.count, 1)).first(where: { prizes[$0] > prizes[$0 - 1] }) { return .prizesGoUp(place: up + 1) }
        if forWinnerCents > maxForWinner(prizes) { return .tooMuchForWinner(maxCents: maxForWinner(prizes)) }
        return nil
    }

    /// The deal for `stacks` (chips, all above 0) and `prizes` (cents, 1st first; places past the end pay
    /// nothing), keeping `forWinnerCents` back. Check `problem` first.
    public static func deal(stacks: [Int64], prizes: [Int64], forWinnerCents: Int64 = 0) -> Deal {
        precondition((minPlayers...maxPlayers).contains(stacks.count) && stacks.allSatisfy { $0 > 0 })
        let places = stacks.indices.map { $0 < prizes.count ? prizes[$0] : 0 }
        let shared = places.enumerated().map { $0.offset == 0 ? $0.element - forWinnerCents : $0.element }
        let split = shared.reduce(0, +)
        let floor = shared.min()!
        let byChips = Apportion.byWeights(split - floor * Int64(stacks.count), stacks).map { $0 + floor }
        return Deal(icm: Apportion.byShares(split, Icm.expectedPrizes(stacks: stacks, prizes: shared)), chipChop: byChips,
                    splitCents: split, forWinnerCents: forWinnerCents, floorCents: floor)
    }
}

/// The Independent Chip Model, Malmuth-Harville.
public enum Icm {
    /// Each player's expected prize for `stacks` (all above 0) and `prizes` (1st first), through every set of
    /// players that can fill the top places, once each: at most 2^10 sets for the 10 players a deal allows.
    public static func expectedPrizes(stacks: [Int64], prizes: [Int64]) -> [Double] {
        let count = stacks.count
        let sets = 1 << count
        let allChips = Double(stacks.reduce(0, +))
        var chipsIn = [Double](repeating: 0, count: sets)
        for set in 1..<sets { chipsIn[set] = chipsIn[set & (set - 1)] + Double(stacks[set.trailingZeroBitCount]) }
        var chance = [Double](repeating: 0, count: sets)
        chance[0] = 1
        var expected = [Double](repeating: 0, count: count)
        let places = min(prizes.count, count)
        for set in 0..<sets {
            let placed = set.nonzeroBitCount
            guard chance[set] > 0, placed < places else { continue }
            let prize = Double(prizes[placed])
            let chipsLeft = allChips - chipsIn[set]
            for player in 0..<count where set & (1 << player) == 0 {
                let p = chance[set] * Double(stacks[player]) / chipsLeft
                expected[player] += p * prize
                chance[set | (1 << player)] += p
            }
        }
        return expected
    }
}

/// Splits whole cents in shares that add up to the total exactly.
enum Apportion {
    /// `total` in proportion to `weights`, exactly: each part rounded down, then a cent each to the largest
    /// remainders (ties: the larger weight, then the earlier).
    static func byWeights(_ total: Int64, _ weights: [Int64]) -> [Int64] {
        if total == 0 { return weights.map { _ in 0 } }
        let sum = weights.reduce(0, +)
        let exact = weights.map { weight -> (Int64, Int64) in
            let product = total.multipliedFullWidth(by: weight)
            let (quotient, remainder) = sum.dividingFullWidth(product)
            return (quotient, remainder)
        }
        var parts = exact.map(\.0)
        let order = weights.indices.sorted { a, b in
            if exact[a].1 != exact[b].1 { return exact[a].1 > exact[b].1 }
            if weights[a] != weights[b] { return weights[a] > weights[b] }
            return a < b
        }
        handOut(&parts, total - parts.reduce(0, +), order)
        return parts
    }

    /// `total` in proportion to floating-point `shares`: rounded down, then a cent each to the largest
    /// remainders; remainders within a millionth of a cent count as equal (the earlier first).
    static func byShares(_ total: Int64, _ shares: [Double]) -> [Int64] {
        let sum = shares.reduce(0, +)
        if total == 0 || sum <= 0 { return shares.map { _ in 0 } }
        let exact = shares.map { Double(total) * ($0 / sum) }
        var parts = exact.map { Int64($0.rounded(.down)) }
        let keys = exact.indices.map { Int64(((exact[$0] - Double(parts[$0])) * 1_000_000).rounded()) }
        let order = shares.indices.sorted { keys[$0] != keys[$1] ? keys[$0] > keys[$1] : $0 < $1 }
        handOut(&parts, total - parts.reduce(0, +), order)
        return parts
    }

    private static func handOut(_ parts: inout [Int64], _ cents: Int64, _ order: [Int]) {
        guard cents > 0 else { return }
        for cent in 0..<cents { parts[order[Int(cent % Int64(order.count))]] += 1 }
    }
}
