// Ports core/utils/ChipDistributionOptimizer.kt and the result types of core/utils/ChipDistributionCurve.kt
// (ChipDistributionResult, ChipDistributionOutcome, CappedStack).
import Foundation

/// An exact chip distribution: the sum of denominations[i] × quantities[i] is `totalValue`.
public struct ChipDistributionResult: Equatable, Sendable {
    /// Chip values, ascending.
    public let denominations: [Int]
    /// How many of each (each at least 1).
    public let quantities: [Int]
    /// 0 to 1, where 1 follows the curve exactly.
    public let fitScore: Double
    public let totalChips: Int
    /// The starting stack.
    public let totalValue: Int
    public let curveUsed: ChipDistributionCurve
}

/// What `ChipDistributionOptimizer.optimize` returns: an exact distribution or the reason there isn't one.
/// Every failure has a one-line `message` for the user.
public enum ChipDistributionOutcome: Equatable, Sendable {
    public enum Field: Sendable, CaseIterable { case startingChips, smallestChip, denominationCount }

    /// `requestedSmallestChip` is the smallest chip as asked for, before snapping to a standard chip.
    case success(ChipDistributionResult, requestedSmallestChip: Int)
    /// A number below 1.
    case invalidInput(Field, value: Int)
    /// The stack is smaller than one smallest chip.
    case stackSmallerThanSmallestChip(startingChips: Int, requestedSmallestChip: Int, usedSmallestChip: Int)
    /// Every allowed chip is a multiple of `unit` and the stack isn't.
    case stackNotReachable(startingChips: Int, requestedSmallestChip: Int, usedSmallestChip: Int, unit: Int)
    /// Reachable, but no breakdown with at least one of each chip fits the curve's rules (the linear
    /// curves need counts that never rise with chip value).
    case noExactBreakdown(startingChips: Int, requestedSmallestChip: Int, usedSmallestChip: Int, curve: ChipDistributionCurve)

    public var distribution: ChipDistributionResult? {
        if case let .success(result, _) = self { return result }
        return nil
    }

    public var isFailure: Bool { distribution == nil }

    /// The smallest chip a success used.
    public var usedSmallestChip: Int? { distribution?.denominations.first }

    /// A success whose smallest chip isn't the one asked for.
    public var smallestChipAdjusted: Bool {
        if case let .success(result, requested) = self { return result.denominations.first != requested }
        return false
    }

    /// One line for the user when a success changed an input, else nil.
    public var note: String? {
        guard case let .success(result, requested) = self, let used = result.denominations.first, used != requested else { return nil }
        return "\(requested) isn't a standard chip, so the smallest chip used is \(used)."
    }

    /// A `stackNotReachable`'s nearest reachable stacks below and above.
    public var nearestBelow: Int? {
        if case let .stackNotReachable(stack, _, _, unit) = self { return stack - stack % unit }
        return nil
    }

    public var nearestAbove: Int? {
        if case let .stackNotReachable(_, _, _, unit) = self, let below = nearestBelow { return below + unit }
        return nil
    }

    /// A failure's line for the user; nil for a success.
    public var message: String? {
        switch self {
        case .success: return nil
        case let .invalidInput(field, _):
            switch field {
            case .startingChips: return "Starting chips must be at least 1."
            case .smallestChip: return "Smallest chip must be at least 1."
            case .denominationCount: return "Use at least 1 chip denomination."
            }
        case let .stackSmallerThanSmallestChip(stack, _, used):
            return "Starting chips (\(stack)) must be at least the smallest chip (\(used))."
        case let .stackNotReachable(stack, _, used, _):
            return "\(stack) can't be made from chips of \(used) and up. Try \(nearestBelow ?? 0) or \(nearestAbove ?? 0)."
        case let .noExactBreakdown(stack, _, used, curve):
            return "No exact breakdown of \(stack) with chips of \(used) and up fits \(curve.displayName). "
                + "Try another curve or a multiple of \(used)."
        }
    }
}

/// A stack from `ChipDistributionOptimizer.optimizeWithinCaps`: exact, and within what you own.
/// `shapeRelaxed`: the caps left no stack with never-rising counts, which the linear curves ask for.
/// `moreChipsThanAsked`: no stack of the requested number of chip values fitted, so this one uses more.
public struct CappedStack: Equatable, Sendable {
    public let distribution: ChipDistributionResult
    public var shapeRelaxed = false
    public var moreChipsThanAsked = false
}

/// Picks chip values and per-player counts for a starting stack. The answer is exact: counts × values
/// always add up to the stack. Inputs with no exact answer come back as a failure that says why; nothing
/// here traps for any input.
///
/// 1. The smallest chip snaps to the nearest standard chip (ties go to the smaller chip).
/// 2. The candidates are the smallest chip plus every standard chip above it worth at most a third of
///    the stack.
/// 3. Every set of `denominationCount` candidates that holds the smallest chip is tried; if none of that
///    size has an exact answer, smaller sets are.
/// 4. For each set the curve gives an ideal real count per chip, scaled to be worth the stack. An exact
///    integer search (`ExactCountSearch`) finds the counts closest to it (least squares), at least one of
///    each, and never rising for the linear curves.
/// 5. The best fit score wins, doubled for 40 to 80 chips.
public enum ChipDistributionOptimizer {
    /// Standard chip values, ascending.
    public static let standardDenominations: [Int] = ChipDenominations.allValues.sorted()

    private static let targetTotalChipsForCalculation = 60.0
    private static let preferredChipRange = 40...80
    private static let preferredRangeFitBoost = 2.0
    /// The largest chip is at most a third of the stack.
    private static let maxChipStackDivisor = 3
    /// Where on the curve a single chip value sits.
    private static let singleDenominationX = 0.5
    /// Search nodes one call may spend improving answers that are already exact.
    private static let nodeBudgetPerCall = 200_000

    /// One player's stack worth `targetValue` with `smallestChip` (snapped to a standard chip), at most
    /// `denominationCount` chip values, following `curve`.
    public static func optimize(
        targetValue: Int, smallestChip: Int, denominationCount: Int = 5, curve: ChipDistributionCurve
    ) -> ChipDistributionOutcome {
        if targetValue < 1 { return .invalidInput(.startingChips, value: targetValue) }
        if smallestChip < 1 { return .invalidInput(.smallestChip, value: smallestChip) }
        if denominationCount < 1 { return .invalidInput(.denominationCount, value: denominationCount) }

        let smallest = snapToStandardDenomination(smallestChip)
        if targetValue < smallest {
            return .stackSmallerThanSmallestChip(startingChips: targetValue, requestedSmallestChip: smallestChip, usedSmallestChip: smallest)
        }
        // The largest chip is at most a third of the stack, but the smallest chip is always allowed
        // (100 with a smallest chip of 50 is two 50s).
        let maxDenomination = targetValue / maxChipStackDivisor
        let available = standardDenominations.filter { $0 == smallest || ($0 > smallest && $0 <= maxDenomination) }
        let unit = available.reduce(0, gcd)
        if targetValue % unit != 0 {
            return .stackNotReachable(startingChips: targetValue, requestedSmallestChip: smallestChip, usedSmallestChip: smallest, unit: unit)
        }

        let budget = SearchBudget(nodeBudgetPerCall)
        let larger = Array(available.dropFirst())
        for count in stride(from: min(denominationCount, available.count), through: 1, by: -1) {
            var best: ChipDistributionResult?
            var bestScore = -1.0
            forEachCombination(larger, count - 1) { combo in
                guard let result = solveForDenominations(targetValue, [smallest] + combo, curve, budget) else { return }
                let score = boosted(result)
                if score > bestScore {
                    best = result
                    bestScore = score
                }
            }
            if let best { return .success(best, requestedSmallestChip: smallestChip) }
        }
        return .noExactBreakdown(startingChips: targetValue, requestedSmallestChip: smallestChip, usedSmallestChip: smallest, curve: curve)
    }

    /// The nearest standard chip to `chip`; ties go to the smaller chip.
    public static func snapToStandardDenomination(_ chip: Int) -> Int {
        standardDenominations.min { (abs($0 - chip), $0) < (abs($1 - chip), $1) } ?? 1
    }

    /// How closely `quantities` (relative to the largest) follow `curve`: 1 exactly, 0 as far as can be.
    public static func calculateFitScoreForDistribution(denominations: [Int], quantities: [Int], curve: ChipDistributionCurve) -> Double {
        precondition(denominations.count == quantities.count)
        let pairs = zip(denominations, quantities).sorted { $0.0 < $1.0 }
        let idealY = idealCurveValues(pairs.map(\.0), curve)
        let maxQty = Double(pairs.map(\.1).max() ?? 1)
        let normalized = maxQty > 0 ? pairs.map { Double($0.1) / maxQty } : Array(repeating: 0.0, count: pairs.count)
        return calculateFitScore(idealY, normalized)
    }

    private static func boosted(_ result: ChipDistributionResult) -> Double {
        preferredChipRange.contains(result.totalChips) ? result.fitScore * preferredRangeFitBoost : result.fitScore
    }

    /// Exact counts for one ascending set of chips, or nil when the set can't make `targetValue` exactly.
    private static func solveForDenominations(
        _ targetValue: Int, _ denominations: [Int], _ curve: ChipDistributionCurve, _ budget: SearchBudget
    ) -> ChipDistributionResult? {
        let idealY = idealCurveValues(denominations, curve)
        let ideal = idealQuantities(targetValue, denominations, idealY)
        guard let quantities = ExactCountSearch(d: denominations, ideal: ideal, monotone: isMonotone(curve), budget: budget)
            .solve(targetValue) else { return nil }
        return result(targetValue, denominations, quantities, idealY, curve)
    }

    private static func result(
        _ targetValue: Int, _ denominations: [Int], _ quantities: [Int], _ idealY: [Double], _ curve: ChipDistributionCurve
    ) -> ChipDistributionResult {
        let maxQty = Double(quantities.max() ?? 1)
        return ChipDistributionResult(
            denominations: denominations, quantities: quantities,
            fitScore: calculateFitScore(idealY, quantities.map { Double($0) / maxQty }),
            totalChips: quantities.reduce(0, +), totalValue: targetValue, curveUsed: curve
        )
    }

    // MARK: - Chips you own (PP-033)

    /// Most smallest-chip units a capped stack may be worth; the reachability tables are bitsets this long.
    public static let maxCappedUnits = 200_000
    /// Nodes one never-rising search under caps may visit before the shape is relaxed instead.
    private static let deadEndBudgetPerSet = 20_000

    /// One player's stack from the chips you own: like `optimize`, but the candidates are `chips`
    /// (ascending, distinct; `chips[0]` is the smallest chip in play and always in the stack) and a stack
    /// holds at most `caps[i]` of `chips[i]`. Chips with a cap of 0 are left out. The stack adding up
    /// exactly and staying under the caps come first: when the caps leave no never-rising stack for a
    /// linear curve the shape is relaxed, and when no stack of up to `denominationCount` values fits,
    /// more are used. Nil when no exact stack fits at all, or the stack is worth more than
    /// `maxCappedUnits` units.
    public static func optimizeWithinCaps(
        targetValue: Int, chips: [Int], caps: [Int], denominationCount: Int, curve: ChipDistributionCurve
    ) -> CappedStack? {
        guard let usable = usableChips(targetValue, chips, caps) else { return nil }
        let budget = SearchBudget(nodeBudgetPerCall)
        let linear = isMonotone(curve)
        let wanted = max(denominationCount, 1)
        let larger = Array(usable.dropFirst())

        func bestOfSize(_ count: Int, monotone: Bool) -> ChipDistributionResult? {
            var best: ChipDistributionResult?
            var bestScore = -1.0
            forEachCombination(larger, count - 1) { combo in
                let denominations = [chips[0]] + combo.map { chips[$0] }
                let subsetCaps = [caps[0]] + combo.map { caps[$0] }
                guard let result = solveWithinCaps(targetValue, denominations, subsetCaps, curve, monotone, budget) else { return }
                let score = boosted(result)
                if score > bestScore {
                    best = result
                    bestScore = score
                }
            }
            return best
        }

        for monotone in linear ? [true, false] : [false] {
            for count in stride(from: min(wanted, usable.count), through: 1, by: -1) {
                if let found = bestOfSize(count, monotone: monotone) {
                    return CappedStack(distribution: found, shapeRelaxed: linear && !isNonIncreasing(found))
                }
            }
        }
        if wanted + 1 <= usable.count {
            for count in (wanted + 1)...usable.count {
                if let found = bestOfSize(count, monotone: false) {
                    return CappedStack(distribution: found, shapeRelaxed: linear && !isNonIncreasing(found), moreChipsThanAsked: true)
                }
            }
        }
        return nil
    }

    /// Whether any exact stack worth `targetValue` fits under `caps` (at least one `chips[0]`, up to
    /// `caps[i]` of each `chips[i]`): exactly when `optimizeWithinCaps` has an answer, but one
    /// bounded-knapsack bitset pass.
    public static func canMakeWithinCaps(targetValue: Int, chips: [Int], caps: [Int]) -> Bool {
        guard let usable = usableChips(targetValue, chips, caps) else { return false }
        let unit = usable.reduce(0) { gcd($0, chips[$1]) }
        let reach = CappedReach(
            d: usable.map { chips[$0] }, caps: usable.map { caps[$0] }, unit: unit,
            maxAmount: targetValue, atLeastOne: usable.indices.map { $0 == 0 }
        )
        return reach.canMake(usable.count, targetValue)
    }

    /// Indexes of the chips a stack may use (a cap of at least 1), or nil when `targetValue` can't be
    /// planned at all.
    private static func usableChips(_ targetValue: Int, _ chips: [Int], _ caps: [Int]) -> [Int]? {
        guard targetValue >= 1, !chips.isEmpty, chips.count == caps.count, caps[0] >= 1 else { return nil }
        let usable = chips.indices.filter { caps[$0] >= 1 }
        let unit = usable.reduce(0) { gcd($0, chips[$1]) }
        return targetValue % unit == 0 && targetValue / unit <= maxCappedUnits ? usable : nil
    }

    private static func isNonIncreasing(_ result: ChipDistributionResult) -> Bool {
        zip(result.quantities, result.quantities.dropFirst()).allSatisfy { $0 >= $1 }
    }

    private static func solveWithinCaps(
        _ targetValue: Int, _ denominations: [Int], _ caps: [Int], _ curve: ChipDistributionCurve, _ monotone: Bool,
        _ budget: SearchBudget
    ) -> ChipDistributionResult? {
        // An unreachable target fails the reachability check at once
        let unit = denominations.reduce(0, gcd)
        let idealY = idealCurveValues(denominations, curve)
        let ideal = idealQuantities(targetValue, denominations, idealY)
        let reach = CappedReach(
            d: denominations, caps: caps, unit: unit, maxAmount: targetValue,
            atLeastOne: Array(repeating: true, count: denominations.count)
        )
        let limits = SearchLimits(caps: caps, reach: reach, deadEnds: monotone ? SearchBudget(deadEndBudgetPerSet) : nil)
        guard let quantities = ExactCountSearch(d: denominations, ideal: ideal, monotone: monotone, budget: budget, limits: limits)
            .solve(targetValue) else { return nil }
        return result(targetValue, denominations, quantities, idealY, curve)
    }

    private static func idealCurveValues(_ denominations: [Int], _ curve: ChipDistributionCurve) -> [Double] {
        guard let first = denominations.first, let last = denominations.last else { return [] }
        let low = Double(first), high = Double(last)
        return denominations.map { value in
            let x = low == high ? singleDenominationX : (Double(value) - low) / (high - low)
            return min(max(curve.value(at: x), 0.0), 1.0)
        }
    }

    /// Ideal real count per chip: in proportion to the curve, scaled to be worth exactly `targetValue`.
    private static func idealQuantities(_ targetValue: Int, _ denominations: [Int], _ idealY: [Double]) -> [Double] {
        let ySum = idealY.reduce(0, +)
        let chipCounts = idealY.map { $0 / ySum * targetTotalChipsForCalculation }
        var value = 0.0
        for i in denominations.indices { value += Double(denominations[i]) * chipCounts[i] }
        let scale = Double(targetValue) / value
        return chipCounts.map { $0 * scale }
    }

    /// The linear curves need counts that never rise with chip value.
    private static func isMonotone(_ curve: ChipDistributionCurve) -> Bool { curve == .linearSteep || curve == .linearModerate }

    /// RMS distance between the counts and the curve, mapped so 1 is perfect.
    private static func calculateFitScore(_ idealY: [Double], _ normalized: [Double]) -> Double {
        if idealY.isEmpty { return 0 }
        var sum = 0.0
        for i in idealY.indices {
            let diff = idealY[i] - normalized[i]
            sum += diff * diff
        }
        let rms = (sum / Double(idealY.count)).squareRoot()
        // The largest possible RMS distance is the square root of 2
        return min(max(1.0 - rms / 2.0.squareRoot(), 0.0), 1.0)
    }

    /// Calls `action` with every `k`-element combination of `items`, in lexicographic order.
    private static func forEachCombination(_ items: [Int], _ k: Int, _ action: ([Int]) -> Void) {
        if k > items.count { return }
        var idx = Array(0..<k)
        var combo = Array(repeating: 0, count: k)
        while true {
            for j in 0..<k { combo[j] = items[idx[j]] }
            action(combo)
            var j = k - 1
            while j >= 0 && idx[j] == items.count - k + j { j -= 1 }
            if j < 0 { return }
            idx[j] += 1
            var m = j + 1
            while m < k {
                idx[m] = idx[m - 1] + 1
                m += 1
            }
        }
    }

    static func gcd(_ a: Int, _ b: Int) -> Int {
        var x = abs(a), y = abs(b)
        while y != 0 { (x, y) = (y, x % y) }
        return x
    }
}

// MARK: - The search

private final class SearchBudget {
    var remaining: Int
    init(_ remaining: Int) { self.remaining = remaining }
}

/// A capped search's limits: at most `caps` of each chip, `reach` (exact reachability of each free prefix
/// under them), and `deadEnds`, the nodes it may visit at all (nil for no limit). Only the never-rising
/// search under caps can walk into dead ends, because `reach` ignores the order.
private struct SearchLimits {
    let caps: [Int]
    let reach: CappedReach
    let deadEnds: SearchBudget?
}

/// Exact reachability under caps, as bitsets over amounts in `unit`s: table k holds every amount the
/// first k chips make with 1...caps[j] of chip j (0...caps[j] where `atLeastOne` is false). Built by
/// binary splitting, so a cap of c costs about log2(c) shifted ORs per table.
private final class CappedReach {
    private static let wordBits = 64
    private let unit: Int
    private let bits: Int
    private let words: Int
    private var tables: [[UInt64]]

    init(d: [Int], caps: [Int], unit: Int, maxAmount: Int, atLeastOne: [Bool]) {
        self.unit = unit
        bits = maxAmount / unit + 1
        words = (bits + Self.wordBits - 1) / Self.wordBits
        var table = Array(repeating: UInt64(0), count: words)
        table[0] = 1
        tables = [table]
        for k in d.indices {
            let step = d[k] / unit
            var optional = caps[k]
            if atLeastOne[k] {
                table = shifted(table, step)
                optional -= 1
            }
            var chunk = 1
            while optional > 0 {
                let take = min(chunk, optional)
                let shift = take * step
                if shift < bits { table = orShifted(table, shift) }
                optional -= take
                chunk *= 2
            }
            tables.append(table)
        }
    }

    /// Whether the first `k` chips make `amount` exactly.
    func canMake(_ k: Int, _ amount: Int) -> Bool {
        guard amount >= 0, amount % unit == 0, k < tables.count else { return false }
        let index = amount / unit
        guard index < bits else { return false }
        return (tables[k][index / Self.wordBits] >> UInt64(index % Self.wordBits)) & 1 == 1
    }

    private func shifted(_ source: [UInt64], _ shift: Int) -> [UInt64] {
        var result = Array(repeating: UInt64(0), count: words)
        if shift >= bits { return result }
        let wordShift = shift / Self.wordBits
        let bitShift = shift % Self.wordBits
        var w = words - 1
        while w >= wordShift {
            let from = w - wordShift
            var value = source[from] << UInt64(bitShift)
            if bitShift != 0 && from > 0 { value |= source[from - 1] >> UInt64(Self.wordBits - bitShift) }
            result[w] = value
            w -= 1
        }
        return result
    }

    private func orShifted(_ source: [UInt64], _ shift: Int) -> [UInt64] {
        var moved = shifted(source, shift)
        for w in moved.indices { moved[w] |= source[w] }
        return moved
    }
}

/// Least-squares exact count search for one set of chips.
///
/// Variables q[0..n-1] for ascending values d. Rules: the sum of d[i]·q[i] is the target, every q[i] is
/// at least 1, and q[0] >= q[1] >= ... when `monotone`. Cost: the sum of (q[i] − ideal[i])².
///
/// It fixes q[n-1], q[n-2], ..., q[1] in turn; q[0] follows from the target. Whether the free prefix
/// q[0..k-1] can still make what is left is exact and O(1): with a lower bound L on each (1, or q[k] when
/// monotone), the prefix must make W = rest − L·P[k-1] (P[j] = d[0] + ... + d[j]) from non-negative steps
/// (one more chip of d[j]; or, when monotone, a prefix sum P[j]). The steps always hold d[0], so W is
/// reachable when W >= table[W mod d[0]], the smallest reachable amount in each residue class, built with
/// the round-robin shortest-path algorithm.
///
/// Pruning uses two lower bounds on the free prefix's cost: the continuous relaxation (convex in q[k],
/// deciding when to stop walking out from its best real value) and a tighter one that keeps q[0] whole
/// within its residue class.
private final class ExactCountSearch {
    private static let unreachable = Int.max

    private let d: [Int]
    private let ideal: [Double]
    private let monotone: Bool
    private let budget: SearchBudget
    private let caps: [Int]?
    private let cappedReach: CappedReach?
    private let deadEnds: SearchBudget?
    private let n: Int
    private let base: Int

    /// P[k] = d[0] + ... + d[k], E[k] = the sum of d[j]·ideal[j] for j <= k, S[k] = the sum of d[j]².
    private var prefixValue: [Int]
    private var prefixIdealValue: [Double]
    private var prefixSquares: [Double]
    /// reach[k]: the residue table for the first k free variables (k = 1...n).
    private var reach: [[Int]]
    /// With k free variables (k >= 2), q[0] ≡ (W / q0Divisor[k]) · q0Inverse[k] (mod q0Period[k]).
    private var q0Period: [Int]
    private var q0Divisor: [Int]
    private var q0Inverse: [Int]
    /// The sum of d[j]·ideal[j] and of d[j]² for j = 1...k-1, for the tighter bound.
    private var othersIdealValue: [Double]
    private var othersSquares: [Double]

    private var current: [Int]
    private var best: [Int]?
    private var bestCost = Double.infinity
    private var budgetExhausted = false

    init(d: [Int], ideal: [Double], monotone: Bool, budget: SearchBudget, limits: SearchLimits? = nil) {
        self.d = d
        self.ideal = ideal
        self.monotone = monotone
        self.budget = budget
        caps = limits?.caps
        cappedReach = limits?.reach
        deadEnds = limits?.deadEnds
        n = d.count
        base = d[0]
        prefixValue = Array(repeating: 0, count: n)
        prefixIdealValue = Array(repeating: 0, count: n)
        prefixSquares = Array(repeating: 0, count: n)
        q0Period = Array(repeating: 1, count: n + 1)
        q0Divisor = Array(repeating: 1, count: n + 1)
        q0Inverse = Array(repeating: 0, count: n + 1)
        othersIdealValue = Array(repeating: 0, count: n + 1)
        othersSquares = Array(repeating: 0, count: n + 1)
        current = Array(repeating: 0, count: n)
        reach = Array(repeating: [], count: n + 1)

        var p = 0, e = 0.0, s = 0.0
        for k in 0..<n {
            p += d[k]
            e += Double(d[k]) * ideal[k]
            s += Double(d[k]) * Double(d[k])
            prefixValue[k] = p
            prefixIdealValue[k] = e
            prefixSquares[k] = s
        }

        var table = (0..<d[0]).map { $0 == 0 ? 0 : Self.unreachable }
        reach[1] = table
        for k in stride(from: 1, to: n, by: 1) {
            table = Self.addStep(table, monotone ? prefixValue[k] : d[k])
            reach[k + 1] = table
        }

        var othersGcd = 0
        if n >= 2 {
            for k in 2...n {
                let j = k - 1
                othersGcd = ChipDistributionOptimizer.gcd(othersGcd, d[j])
                othersIdealValue[k] = othersIdealValue[k - 1] + Double(d[j]) * ideal[j]
                othersSquares[k] = othersSquares[k - 1] + Double(d[j]) * Double(d[j])
                let h = ChipDistributionOptimizer.gcd(d[0], othersGcd)
                let period = othersGcd / h
                q0Divisor[k] = h
                q0Period[k] = period
                if period > 1 { q0Inverse[k] = Self.modInverse((d[0] / h) % period, period) }
            }
        }
    }

    func solve(_ target: Int) -> [Int]? {
        // All n variables free, each at least 1
        let capped = cappedReach?.canMake(n, target) ?? true
        guard capped, canMake(n, target - prefixValue[n - 1]) else { return nil }
        search(n - 1, target, 0, 1)
        return best
    }

    private func canMake(_ freeVariables: Int, _ amount: Int) -> Bool {
        amount >= 0 && reach[freeVariables][amount % base] <= amount
    }

    // Branch and bound: every return and continue below is a pruning rule.
    private func search(_ i: Int, _ remaining: Int, _ costSoFar: Double, _ lowerBound: Int) {
        if i == 0 {
            // canMake one level up makes sure of divisibility and q[0] >= lowerBound
            let q0 = remaining / base
            if let caps, q0 > caps[0] { return }
            let cost = costSoFar + Self.square(Double(q0) - ideal[0])
            if cost < bestCost {
                bestCost = cost
                current[0] = q0
                best = current
            }
            return
        }

        let di = d[i]
        let belowValue = prefixValue[i - 1]
        let uncapped = monotone ? remaining / prefixValue[i] : (remaining - belowValue) / di
        let high = caps.map { min(uncapped, $0[i]) } ?? uncapped
        let low = lowerBound
        if high < low { return }

        // Walk out from the real optimum of q[i]. The relaxed bound is a convex quadratic in q[i] centred
        // there, so each direction stops at the first value that can't win.
        let center = ideal[i] + Double(d[i]) * (Double(remaining) - prefixIdealValue[i]) / prefixSquares[i]
        let start = Self.clampRound(center, low, high)
        var down = start
        var up = start + 1
        while down >= low || up <= high {
            let downBound = down >= low ? relaxedBound(costSoFar, i, down, remaining) : Double.infinity
            let upBound = up <= high ? relaxedBound(costSoFar, i, up, remaining) : Double.infinity
            if min(downBound, upBound) >= bestCost { return }
            let qi: Int
            if downBound <= upBound {
                qi = down
                down -= 1
            } else {
                qi = up
                up += 1
            }

            if best != nil {
                budget.remaining -= 1
                if budget.remaining < 0 { budgetExhausted = true }
            }
            if let deadEnds {
                deadEnds.remaining -= 1
                if deadEnds.remaining < 0 { budgetExhausted = true }
            }
            if budgetExhausted { return }

            let nextRemaining = remaining - di * qi
            let nextLowerBound = monotone ? qi : 1
            if !canMake(i, nextRemaining - nextLowerBound * belowValue) { continue }
            if let cappedReach, !cappedReach.canMake(i, nextRemaining) { continue }
            let cost = costSoFar + Self.square(Double(qi) - ideal[i])
            if cost + residueBound(i, nextRemaining, nextLowerBound) >= bestCost { continue }
            current[i] = qi
            search(i - 1, nextRemaining, cost, nextLowerBound)
            if budgetExhausted { return }
        }
    }

    /// Cost so far + q[i]'s term + the continuous relaxation of q[0..i-1] making the rest.
    private func relaxedBound(_ costSoFar: Double, _ i: Int, _ qi: Int, _ remaining: Int) -> Double {
        let rest = Double(remaining - d[i] * qi) - prefixIdealValue[i - 1]
        return costSoFar + Self.square(Double(qi) - ideal[i]) + rest * rest / prefixSquares[i - 1]
    }

    /// Lower bound on the cost of k free variables q[0..k-1] making exactly `w`, with q[0] >= `low`: q[0]
    /// kept whole within its residue class, q[1..k-1] relaxed to real values.
    private func residueBound(_ k: Int, _ w: Int, _ low: Int) -> Double {
        if k == 1 { return Self.square(Double(w) / Double(base) - ideal[0]) }
        let period = q0Period[k]
        if period == 1 { return Self.square(Double(w) - prefixIdealValue[k - 1]) / prefixSquares[k - 1] }
        let divisor = q0Divisor[k]
        if w < 0 || w % divisor != 0 { return Double.infinity }
        let residue = Self.floorMod((w / divisor) % period * q0Inverse[k], period)

        // f(q) = (q − ideal[0])² + (w − d[0]·q − E')² / S', least at qc over the reals
        let sOthers = othersSquares[k]
        let eOthers = othersIdealValue[k]
        let b = Double(base)
        let qc = (ideal[0] * sOthers + b * (Double(w) - eOthers)) / (sOthers + b * b)
        var lower = residue + period * Int(((qc - Double(residue)) / Double(period)).rounded(.down))
        if lower < low {
            lower = residue + period * Int((Double(low - residue) / Double(period)).rounded(.up))
            return f(lower, w, eOthers, sOthers)
        }
        return min(f(lower, w, eOthers, sOthers), f(lower + period, w, eOthers, sOthers))
    }

    private func f(_ q0: Int, _ w: Int, _ eOthers: Double, _ sOthers: Double) -> Double {
        let rest = Double(w - base * q0) - eOthers
        return Self.square(Double(q0) - ideal[0]) + rest * rest / sOthers
    }

    private static func square(_ x: Double) -> Double { x * x }

    private static func clampRound(_ x: Double, _ low: Int, _ high: Int) -> Int {
        if x.isNaN || x <= Double(low) { return low }
        if x >= Double(high) { return high }
        // Kotlin's roundToLong: halves round up
        return min(max(Int((x + 0.5).rounded(.down)), low), high)
    }

    private static func floorMod(_ a: Int, _ m: Int) -> Int { ((a % m) + m) % m }

    /// Adds a step to a residue table (round-robin): table[r] is the smallest reachable amount ≡ r modulo
    /// the table's size.
    private static func addStep(_ table: [Int], _ step: Int) -> [Int] {
        let modulus = table.count
        var result = table
        let stepMod = step % modulus
        if stepMod == 0 { return result }
        let cycles = ChipDistributionOptimizer.gcd(modulus, stepMod)
        let cycleLength = modulus / cycles
        for start in 0..<cycles {
            // Start each cycle at its least value and relax once around it
            var minResidue = start
            var r = start
            for _ in 0..<cycleLength {
                if result[r] < result[minResidue] { minResidue = r }
                r = (r + stepMod) % modulus
            }
            if result[minResidue] == unreachable { continue }
            r = minResidue
            for _ in 0..<(cycleLength - 1) {
                let next = (r + stepMod) % modulus
                let candidate = result[r] + step
                if candidate < result[next] { result[next] = candidate }
                r = next
            }
        }
        return result
    }

    /// x⁻¹ mod m, for gcd(x, m) = 1 and m > 1.
    private static func modInverse(_ x: Int, _ m: Int) -> Int {
        var (oldR, r) = (floorMod(x, m), m)
        var (oldS, s) = (1, 0)
        while r != 0 {
            let q = oldR / r
            (oldR, r) = (r, oldR - q * r)
            (oldS, s) = (s, oldS - q * s)
        }
        return floorMod(oldS, m)
    }
}
