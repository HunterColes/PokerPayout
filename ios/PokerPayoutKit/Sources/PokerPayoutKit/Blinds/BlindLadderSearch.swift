// Ports core/utils/BlindLadderSearch.kt.
import Foundation

/// The search behind `BlindFittingAlgorithm`. Values are counted in smallest chips, so level 0 is 1 and
/// the last level is the target (starting stack / smallest chip). A step from k may go to any whole
/// number in ceil(1.3k)...2k. The values reachable going forward from 1 and those that can still reach
/// the target going backward each form a range per level; their intersection is that level's window.
enum BlindLadderSearch {
    /// Mantissas (trailing zeros stripped) of the values poker players expect: 1, 1.2, 1.5, 2, 2.5 ... x 10^k.
    private static let niceMantissas: Set<Int64> = [1, 2, 3, 4, 5, 6, 8, 12, 15, 25, 75]
    /// Cost of a two-digit value ending in 5 (350, 5,500), or a lone 7 or 9.
    private static let roughValuePenalty = 0.05
    /// Cost of any other value (275, 1,725).
    private static let oddValuePenalty = 0.25
    /// Windows this narrow (in chips) are searched exhaustively.
    private static let exhaustiveWindow: Int64 = 80
    /// Off the exhaustive path, candidate values stay within this factor of the ideal curve.
    private static let candidateSpread = 1.45
    /// Keeps the window arithmetic far from overflow.
    private static let cap: Int64 = 1 << 40

    /// Values the last of `numRounds` levels can take: the slowest (ceil 1.3x) to the fastest (2x) climb.
    static func feasibleTargets(_ numRounds: Int) -> ClosedRange<Int64> {
        var low: Int64 = 1
        var high: Int64 = 1
        for _ in 0..<max(numRounds - 1, 0) {
            low = min(ceilTimes13(low), cap)
            high = min(high * 2, cap)
        }
        return low...high
    }

    /// Per level, the values that lie on at least one in-band path from 1 to `target`. A window may be
    /// empty (`lowerBound > upperBound`), so they are plain pairs rather than `ClosedRange`.
    static func windows(_ numRounds: Int, _ target: Int64) -> [Window] {
        var forwardLow = [Int64](repeating: 1, count: numRounds)
        var forwardHigh = [Int64](repeating: 1, count: numRounds)
        for i in 1..<numRounds {
            forwardLow[i] = min(ceilTimes13(forwardLow[i - 1]), cap)
            forwardHigh[i] = min(forwardHigh[i - 1] * 2, target)
        }
        var backwardLow = [Int64](repeating: target, count: numRounds)
        var backwardHigh = [Int64](repeating: target, count: numRounds)
        for i in stride(from: numRounds - 2, through: 0, by: -1) {
            backwardLow[i] = (backwardLow[i + 1] + 1) / 2
            backwardHigh[i] = backwardHigh[i + 1] * 10 / 13
        }
        return (0..<numRounds).map { i in
            Window(first: max(forwardLow[i], backwardLow[i]), last: min(forwardHigh[i], backwardHigh[i]))
        }
    }

    struct Window: Equatable {
        var first: Int64
        var last: Int64

        func contains(_ value: Int64) -> Bool { first <= value && value <= last }
        func clamp(_ value: Int64) -> Int64 { max(first, min(value, last)) }
    }

    /// Lowest-cost in-band path: squared log distance from the ideal curve r^i plus `valuePenalty`.
    /// Nil if the candidate values don't connect (then `greedyLadder` is used).
    static func bestLadder(_ numRounds: Int, _ smallestChip: Int, _ target: Int64, _ windows: [Window], _ growthRate: Double) -> [Int64]? {
        let logRate = log(growthRate)
        var costs: [Int64: Double] = [1: 0.0]
        var parents: [[Int64: Int64]] = [[:]]
        for level in 1..<numRounds {
            let values = level == numRounds - 1 ? [target] : candidates(level, windows[level], smallestChip, growthRate)
            var nextCosts: [Int64: Double] = [:]
            var links: [Int64: Int64] = [:]
            for value in values {
                guard let parent = cheapestParent(value, costs) else { continue }
                let deviation = log(Double(value)) - logRate * Double(level)
                nextCosts[value] = costs[parent]! + deviation * deviation + valuePenalty(value * Int64(smallestChip))
                links[value] = parent
            }
            costs = nextCosts
            parents.append(links)
        }
        return costs[target] != nil ? tracePath(target, parents) : nil
    }

    /// The cheapest predecessor of `value`; on a tie, the smallest (Kotlin's HashMap of small Longs
    /// iterates in ascending order, and `minByOrNull` keeps the first).
    private static func cheapestParent(_ value: Int64, _ costs: [Int64: Double]) -> Int64? {
        let low = (value + 1) / 2
        let high = value * 10 / 13
        var best: (key: Int64, cost: Double)?
        for (key, cost) in costs where low <= key && key <= high {
            if best == nil || cost < best!.cost || (cost == best!.cost && key < best!.key) { best = (key, cost) }
        }
        return best?.key
    }

    private static func tracePath(_ target: Int64, _ parents: [[Int64: Int64]]) -> [Int64] {
        var path: [Int64] = []
        var value = target
        for level in stride(from: parents.count - 1, through: 1, by: -1) {
            path.append(value)
            value = parents[level][value]!
        }
        path.append(value)
        return path.reversed()
    }

    /// The whole window if it's small, else nice values near the curve plus the window's ends.
    private static func candidates(_ level: Int, _ window: Window, _ smallestChip: Int, _ growthRate: Double) -> [Int64] {
        if window.last - window.first <= exhaustiveWindow { return window.first <= window.last ? Array(window.first...window.last) : [] }
        let ideal = pow(growthRate, Double(level))
        var result: Set<Int64> = [
            window.first, window.last,
            window.clamp(Int64(floor(ideal))), window.clamp(Int64(ceil(ideal))),
        ]
        let nearFirst = max(window.first, Int64(ideal / candidateSpread))
        let nearLast = min(window.last, Int64(ideal * candidateSpread) + 1)
        let chip = Int64(smallestChip)
        var scale: Int64 = 1
        while scale <= nearLast * chip {
            for mantissa in niceMantissas {
                let value = mantissa * scale
                if value % chip == 0, nearFirst <= value / chip, value / chip <= nearLast { result.insert(value / chip) }
            }
            scale *= 10
        }
        return result.sorted()
    }

    /// Always succeeds on a feasible configuration: each chosen value is in its window, so some in-band
    /// successor of it can still reach the target.
    static func greedyLadder(_ numRounds: Int, _ smallestChip: Int, _ target: Int64, _ windows: [Window]? = nil, _ growthRate: Double? = nil) -> [Int64] {
        let windows = windows ?? self.windows(numRounds, target)
        let growthRate = growthRate ?? pow(Double(target), 1.0 / Double(numRounds - 1))
        var path: [Int64] = [1]
        for level in 1..<numRounds {
            let previous = path[path.count - 1]
            let low = max(ceilTimes13(previous), windows[level].first)
            let high = min(previous * 2, windows[level].last)
            precondition(low <= high, "no in-band successor of \(previous) at level \(level)")
            let ideal = pow(growthRate, Double(level))
            path.append((low...high).min { a, b in
                score(a, ideal, smallestChip) < score(b, ideal, smallestChip)
            }!)
        }
        precondition(path[path.count - 1] == target, "greedy ladder ended at \(path[path.count - 1]), not \(target)")
        return path
    }

    private static func score(_ value: Int64, _ ideal: Double, _ smallestChip: Int) -> Double {
        abs(log(Double(value) / ideal)) + valuePenalty(value * Int64(smallestChip))
    }

    /// 0 for values on a normal blind sheet, more for values players would find odd.
    private static func valuePenalty(_ value: Int64) -> Double {
        var mantissa = value
        while mantissa >= 10 && mantissa % 10 == 0 { mantissa /= 10 }
        if niceMantissas.contains(mantissa) { return 0.0 }
        if mantissa < 10 || (mantissa < 100 && mantissa % 5 == 0) { return roughValuePenalty }
        return oddValuePenalty
    }

    /// ceil(1.3 x k) in exact integer arithmetic.
    private static func ceilTimes13(_ k: Int64) -> Int64 { (k * 13 + 9) / 10 }
}
