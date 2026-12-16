// Ports core/src/test/.../utils/ChipDistributionOptimizerTest.kt and PlanStacksUseCaseTest.kt.
// Difference: a call over the per-call budget is timed again (`budgetMilliseconds`) and its fastest
// run counts, so a busy machine can't fail the hang guard; a genuinely slow call is slow every time.
import Foundation
import Testing
@testable import PokerPayoutKit

private let steep = ChipDistributionCurve.linearSteep
private let moderate = ChipDistributionCurve.linearModerate
private let bell = ChipDistributionCurve.bellCurve
private let positive = ChipDistributionCurve.positiveLinear
private let exponential = ChipDistributionCurve.exponentialDecay
private let standard = [1, 5, 10, 20, 25, 50, 100, 250, 500, 1_000, 2_000, 5_000]
/// Hang guard, not a benchmark: the old optimizer took more than 60 s on these inputs.
#if canImport(Darwin)
private let perCallBudgetMs = 500.0
#else
private let perCallBudgetMs = 5_000.0  // the forge's shared CI machine, where one call was seen to take 900 ms
#endif

private func optimize(_ target: Int, _ smallest: Int, _ count: Int, _ curve: ChipDistributionCurve) -> ChipDistributionOutcome {
    ChipDistributionOptimizer.optimize(targetValue: target, smallestChip: smallest, denominationCount: count, curve: curve)
}

private func pairs(_ result: ChipDistributionResult) -> [[Int]] { zip(result.denominations, result.quantities).map { [$0, $1] } }

private func gcd(_ a: Int, _ b: Int) -> Int { b == 0 ? a : gcd(b, a % b) }

private func milliseconds(_ body: () -> Void) -> Double {
    let start = DispatchTime.now().uptimeNanoseconds
    body()
    return Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6
}

/// Times `body`; if it ran over the budget, runs it up to three more times and gives the fastest.
private func budgetMilliseconds(_ body: () -> Void) -> Double {
    var best = milliseconds(body)
    var retries = 0
    while best > perCallBudgetMs && retries < 3 {
        best = min(best, milliseconds(body))
        retries += 1
    }
    return best
}

private func allowedChips(_ t: Int, _ s: Int) -> [Int] {
    let smallest = ChipDistributionOptimizer.snapToStandardDenomination(s)
    return standard.filter { $0 == smallest || ($0 > smallest && $0 <= t / 3) }
}

/// Checks a success is exact, within the rules, and returns its distribution.
@discardableResult
private func assertExactBreakdown(_ outcome: ChipDistributionOutcome, _ t: Int, _ s: Int, _ k: Int, _ curve: ChipDistributionCurve) -> ChipDistributionResult? {
    let label = "\(t)/\(s)/\(k)/\(curve.displayName)"
    guard case let .success(r, requested) = outcome else {
        Issue.record("\(label): expected a breakdown, got \(outcome)")
        return nil
    }
    let d = r.denominations, q = r.quantities
    #expect(d.count == q.count, "\(label)")
    #expect(d.indices.reduce(0) { $0 + d[$1] * q[$1] } == t, "\(label): value of \(d) × \(q)")
    #expect(r.totalValue == t, "\(label)")
    #expect(q.reduce(0, +) == r.totalChips, "\(label)")
    #expect(requested == s, "\(label)")
    #expect(d.first == ChipDistributionOptimizer.snapToStandardDenomination(s), "\(label): smallest chip included")
    #expect((1...k).contains(d.count), "\(label): \(d.count) denominations for \(k) asked")
    #expect(d.allSatisfy { standard.contains($0) }, "\(label): non-standard chip in \(d)")
    #expect(zip(d, d.dropFirst()).allSatisfy { $0 < $1 }, "\(label): not ascending \(d)")
    #expect(d.dropFirst().allSatisfy { $0 <= t / 3 }, "\(label): a chip above a third of the stack in \(d)")
    #expect(q.allSatisfy { $0 >= 1 }, "\(label): zero count in \(q)")
    if curve == steep || curve == moderate {
        #expect(zip(q, q.dropFirst()).allSatisfy { $0 >= $1 }, "\(label): counts rise in \(q)")
    }
    #expect((0.0...1.0).contains(r.fitScore), "\(label): fit \(r.fitScore)")
    #expect(abs(ChipDistributionOptimizer.calculateFitScoreForDistribution(denominations: d, quantities: q, curve: curve) - r.fitScore) <= 1e-12, "\(label)")
    #expect(r.curveUsed == curve, "\(label)")
    return r
}

private func success(_ t: Int, _ s: Int, _ k: Int, _ curve: ChipDistributionCurve) -> ChipDistributionResult {
    let outcome = optimize(t, s, k, curve)
    return assertExactBreakdown(outcome, t, s, k, curve) ?? ChipDistributionResult(
        denominations: [], quantities: [], fitScore: 0, totalChips: 0, totalValue: 0, curveUsed: curve
    )
}

// MARK: - Oracle tools

/// The production spec's ideal: curve-proportional counts worth exactly `t`.
private func idealCounts(_ t: Int, _ denoms: [Int], _ curve: ChipDistributionCurve) -> [Double] {
    let low = Double(denoms.first!), high = Double(denoms.last!)
    let y = denoms.map { min(max(curve.value(at: low == high ? 0.5 : (Double($0) - low) / (high - low)), 0), 1) }
    let ySum = y.reduce(0, +)
    let counts = y.map { $0 / ySum * 60.0 }
    let value = denoms.indices.reduce(0.0) { $0 + Double(denoms[$1]) * counts[$1] }
    return counts.map { $0 * Double(t) / value }
}

/// Every count vector with the sum of d·q equal to `t`, every q at least 1, and never rising when `monotone`.
private func enumerate(_ denoms: [Int], _ t: Int, _ monotone: Bool, _ visit: ([Int]) -> Void) {
    let n = denoms.count
    var q = Array(repeating: 0, count: n)
    var minBelow = Array(repeating: 0, count: n)
    for i in stride(from: 1, to: n, by: 1) { minBelow[i] = minBelow[i - 1] + denoms[i - 1] }
    func go(_ i: Int, _ remaining: Int, _ lower: Int) {
        if i == 0 {
            if remaining % denoms[0] == 0 && remaining / denoms[0] >= lower {
                q[0] = remaining / denoms[0]
                visit(q)
            }
            return
        }
        var qi = lower
        while denoms[i] * qi + (monotone ? qi : 1) * minBelow[i] <= remaining {
            q[i] = qi
            go(i - 1, remaining - denoms[i] * qi, monotone ? qi : 1)
            qi += 1
        }
    }
    go(n - 1, t, 1)
}

private func combinations<T>(_ items: [T], _ k: Int) -> [[T]] {
    if k == 0 { return [[]] }
    if k > items.count { return [] }
    return items.indices.flatMap { i in combinations(Array(items[(i + 1)...]), k - 1).map { [items[i]] + $0 } }
}

@Suite struct ChipDistributionOptimizerTests {
    // MARK: The reported crash repros (B3)

    @Test func smallestChip15SnapsTo10AndGivesAnExactBreakdown() {
        let outcome = optimize(5000, 15, 5, steep)
        assertExactBreakdown(outcome, 5000, 15, 5, steep)
        #expect(outcome.usedSmallestChip == 10)
        #expect(outcome.smallestChipAdjusted)
        #expect(outcome.note == "15 isn't a standard chip, so the smallest chip used is 10.")
    }

    @Test func startingChips100WithSmallestChip50IsTwo50Chips() {
        let result = success(100, 50, 5, steep)
        #expect(result.denominations == [50])
        #expect(result.quantities == [2])
        #expect(result.totalChips == 2)
    }

    @Test func stack5010WithSmallestChip25IsATypedNotReachableError() {
        let outcome = optimize(5010, 25, 5, steep)
        #expect(outcome == .stackNotReachable(startingChips: 5010, requestedSmallestChip: 25, usedSmallestChip: 25, unit: 25))
        #expect(outcome.nearestBelow == 5000)
        #expect(outcome.nearestAbove == 5025)
        #expect(outcome.message == "5010 can't be made from chips of 25 and up. Try 5000 or 5025.")
    }

    @Test func nonStandardSmallestChipsFromTheBlindsSnapToTheNearestChip() {
        let expectedSnap = [
            3: 1, 7: 5, 15: 10, 30: 25, 40: 50, 75: 50, 99: 100, 150: 100, 300: 250, 750: 500, 1500: 1000,
            10_000: 5000, 1_000_000: 5000,
        ]
        for (asked, snapped) in expectedSnap.sorted(by: { $0.key < $1.key }) {
            #expect(ChipDistributionOptimizer.snapToStandardDenomination(asked) == snapped, "snap(\(asked))")
            let outcome = optimize(20_000, asked, 5, steep)
            assertExactBreakdown(outcome, 20_000, asked, 5, steep)
            #expect(outcome.usedSmallestChip == snapped, "used smallest chip for \(asked)")
            #expect(outcome.smallestChipAdjusted == (asked != snapped))
        }
    }

    @Test func standardSmallestChipsAreUsedAsIsWithNoNote() {
        for chip in ChipDistributionOptimizer.standardDenominations {
            #expect(ChipDistributionOptimizer.snapToStandardDenomination(chip) == chip)
            let t = max(chip * 3, 15_000)
            let outcome = optimize(t, chip, 5, steep)
            assertExactBreakdown(outcome, t, chip, 5, steep)
            #expect(!outcome.smallestChipAdjusted)
            #expect(outcome.note == nil)
        }
    }

    // MARK: Typed failures

    @Test func stackSmallerThanTheSmallestChip() {
        #expect(optimize(40, 50, 5, steep) == .stackSmallerThanSmallestChip(startingChips: 40, requestedSmallestChip: 50, usedSmallestChip: 50))
        #expect(optimize(40, 50, 5, steep).message == "Starting chips (40) must be at least the smallest chip (50).")
    }

    @Test func nonPositiveInputsAreInvalidNotCrashes() {
        #expect(optimize(0, 25, 5, steep) == .invalidInput(.startingChips, value: 0))
        #expect(optimize(-5000, 25, 5, steep) == .invalidInput(.startingChips, value: -5000))
        #expect(optimize(5000, 0, 5, steep) == .invalidInput(.smallestChip, value: 0))
        #expect(optimize(5000, 25, 0, steep) == .invalidInput(.denominationCount, value: 0))
    }

    @Test func stack95WithSmallestChip20HasNoNonIncreasingBreakdownButHasABellOne() {
        // Chips allowed: 20 and 25 (95 / 3 = 31). 20a + 25b = 95 with a, b >= 1 only as (1, 3).
        #expect(optimize(95, 20, 5, steep) == .noExactBreakdown(startingChips: 95, requestedSmallestChip: 20, usedSmallestChip: 20, curve: steep))
        let result = success(95, 20, 5, bell)
        #expect(result.denominations == [20, 25])
        #expect(result.quantities == [1, 3])
    }

    @Test func smallestChip20CanReachStacksThatAreNotMultiplesOf20() {
        _ = success(5010, 20, 5, steep)
    }

    // MARK: Default config and old tests

    @Test func theDefaultConfigGivesTheBreakdownTheAppShowedBefore() {
        let result = success(5000, 50, 5, steep)
        #expect(result.denominations == [50, 100, 250, 500, 1000])
        #expect(result.quantities == [9, 8, 5, 3, 1])
        #expect(result.totalChips == 26)
        #expect(ChipDistributionOptimizer.calculateFitScoreForDistribution(denominations: result.denominations, quantities: result.quantities, curve: steep) == result.fitScore)
    }

    @Test func stack500LinearSteepUsesFiveExactNonIncreasingDenominations() {
        let result = success(500, 10, 5, steep)
        #expect(result.denominations.count == 5)
        #expect((10...200).contains(result.totalChips), "total chips \(result.totalChips)")
    }

    @Test func stacks5000And50000LinearSteepUseFiveDenominationsIn40To80Chips() {
        for stack in [5000, 50_000] {
            let result = success(stack, 10, 5, steep)
            #expect(result.denominations.count == 5)
            #expect((40...80).contains(result.totalChips), "total chips \(result.totalChips)")
        }
    }

    @Test func bellAndModerateCurvesUseFiveDenominationsForA5000Stack() {
        #expect(success(5000, 25, 5, bell).denominations.count == 5)
        #expect(success(5000, 25, 5, moderate).denominations.count == 5)
    }

    @Test func theDenominationCountIsHonouredUpToTheChipsAvailable() {
        for (count, expected) in [(3, 3), (4, 4), (5, 5), (6, 6), (7, 6), (8, 6)] {
            #expect(success(5000, 25, count, steep).denominations.count == expected, "count \(count)")
        }
    }

    @Test func differentStandardSmallestChipsAreTheFirstDenomination() {
        for smallest in [5, 25, 100, 500] { #expect(success(5000, smallest, 5, steep).denominations.first == smallest) }
    }

    @Test func positiveLinearPutsMoreChipsOnLargerDenominations() {
        let q = success(5000, 25, 5, positive).quantities
        let rising = (0..<(q.count - 1)).filter { q[$0 + 1] >= q[$0] }.count
        #expect(rising >= 3, "quantities should mostly rise: \(q)")
        #expect(q.last! > q.first!, "largest chip count should exceed smallest: \(q)")
    }

    @Test func exponentialDecayPutsTheMostChipsOnTheSmallestDenomination() {
        let q = success(5000, 25, 5, exponential).quantities
        #expect(q.max() == q.first, "smallest chip should have the most: \(q)")
    }

    @Test func theFitScoreIsHighForADistributionThatFollowsTheCurveAndLowAgainstIt() {
        let good = ChipDistributionOptimizer.calculateFitScoreForDistribution(denominations: [25, 50, 100, 250, 500], quantities: [20, 18, 16, 10, 4], curve: steep)
        #expect(good > 0.8, "fit score \(good)")
        let bad = ChipDistributionOptimizer.calculateFitScoreForDistribution(denominations: [25, 50, 100, 250, 500], quantities: [5, 8, 12, 18, 20], curve: steep)
        #expect(bad < 0.6, "fit score \(bad)")
    }

    @Test func curveValueFunctions() {
        #expect(abs(steep.value(at: 0) - 1) < 0.001 && abs(steep.value(at: 0.5) - 0.5) < 0.001 && abs(steep.value(at: 1)) < 0.001)
        #expect(abs(moderate.value(at: 0) - 1) < 0.001 && abs(moderate.value(at: 0.5) - 0.75) < 0.001 && abs(moderate.value(at: 1) - 0.5) < 0.001)
        #expect(abs(bell.value(at: 0.5) - 1) < 0.001)
        #expect(bell.value(at: 0.5) > bell.value(at: 0))
        #expect(abs(bell.value(at: 0.2) - bell.value(at: 0.8)) < 1e-12)
        #expect(abs(positive.value(at: 0)) < 0.001 && abs(positive.value(at: 1) - 1) < 0.001)
        #expect(abs(exponential.value(at: 0) - 1) < 0.001 && abs(exponential.value(at: 1) - exp(-3.0)) < 1e-12)
    }

    // MARK: Worst cases (B6)

    @Test func theOldBillionIterationInputsFinishWithinThePerCallBudget() {
        for (t, s, c) in [(5000, 1, steep), (50_000, 1, moderate), (20_000, 10, bell)] {
            var outcome = ChipDistributionOutcome.noChipsPlaceholder
            let ms = budgetMilliseconds { outcome = optimize(t, s, 8, c) }
            assertExactBreakdown(outcome, t, s, 8, c)
            #expect(ms <= perCallBudgetMs, "\(t)/\(s)/8/\(c.displayName) took \(ms) ms")
        }
    }

    // MARK: Full input-domain sweep

    @Test func everyReachableInputGivesAnExactBreakdownOrAGenuineTypedErrorWithinBudget() {
        let smallestChips = Array(1...100) + [120, 150, 250, 300, 500, 1000, 2500, 5000, 10_000, 1_000_000]
        let stacks = [
            1, 2, 3, 5, 10, 25, 49, 50, 95, 99, 100, 101, 149, 150, 151, 300, 500, 999, 1000, 1500, 2000,
            2500, 3000, 4999, 5000, 5010, 7500, 10_000, 15_000, 20_000, 25_000, 50_000, 100_000, 1_000_000, 999_999_999,
        ]
        var slowest = "", slowestMs = 0.0
        for t in stacks {
            for s in smallestChips {
                for k in 3...8 {
                    for c in ChipDistributionCurve.allCases {
                        var outcome = ChipDistributionOutcome.noChipsPlaceholder
                        let ms = budgetMilliseconds { outcome = optimize(t, s, k, c) }
                        if ms > slowestMs { (slowestMs, slowest) = (ms, "\(t)/\(s)/\(k)/\(c.displayName)") }
                        if outcome.isFailure { checkGenuineFailure(outcome, t, s, k, c) } else { assertExactBreakdown(outcome, t, s, k, c) }
                    }
                }
            }
        }
        #expect(slowestMs <= perCallBudgetMs, "slowest call \(slowest) took \(slowestMs) ms")
    }

    private func checkGenuineFailure(_ failure: ChipDistributionOutcome, _ t: Int, _ s: Int, _ k: Int, _ curve: ChipDistributionCurve) {
        let label = "\(t)/\(s)/\(k)/\(curve.displayName)"
        #expect(!(failure.message ?? "").isEmpty, "\(label)")
        let smallest = ChipDistributionOptimizer.snapToStandardDenomination(s)
        switch failure {
        case .success, .invalidInput:
            Issue.record("\(label): inputs are valid but got \(failure)")
        case let .stackSmallerThanSmallestChip(_, _, used):
            #expect(t < smallest, "\(label): \(failure)")
            #expect(used == smallest, "\(label)")
        case let .stackNotReachable(_, _, _, unit):
            let expected = allowedChips(t, s).reduce(0, gcd)
            #expect(unit == expected, "\(label)")
            #expect(t % unit != 0, "\(label): \(t) is a multiple of \(unit)")
            #expect(failure.nearestBelow! % unit == 0 && failure.nearestBelow! < t, "\(label)")
            #expect(failure.nearestAbove! % unit == 0 && failure.nearestAbove! > t, "\(label)")
        case .noExactBreakdown:
            // Only small stacks can fall in the gaps; prove it by exhaustive search
            #expect(t <= 2000, "\(label): unexpected noExactBreakdown for a large stack")
            let available = allowedChips(t, s)
            let monotone = curve == steep || curve == moderate
            for size in 1...min(k, available.count) {
                for combo in combinations(Array(available.dropFirst()), size - 1) {
                    enumerate([available[0]] + combo, t, monotone) { q in
                        Issue.record("\(label): \([available[0]] + combo) × \(q) exists")
                    }
                }
            }
        }
    }

    // MARK: Brute-force optimality oracle

    @Test func smallStacksMatchABruteForceOracle() {
        var cases: [(Int, Int, Int)] = (1...60).map { ($0, 1, 5) }
        for s in [5, 10, 20, 25, 50] {
            for t in stride(from: s, through: s * 12, by: 5) {
                for k in [3, 5, 8] { cases.append((t, s, k)) }
            }
        }
        for (t, s, k) in cases {
            for c in ChipDistributionCurve.allCases { checkAgainstOracle(t, s, k, c) }
        }
    }

    private func checkAgainstOracle(_ t: Int, _ s: Int, _ k: Int, _ curve: ChipDistributionCurve) {
        let label = "\(t)/\(s)/\(k)/\(curve.displayName)"
        let outcome = optimize(t, s, k, curve)
        let available = allowedChips(t, s)
        let monotone = curve == steep || curve == moderate
        let larger = Array(available.dropFirst())

        var oracleSize = 0
        var oracleByCombo: [[Int]: (cost: Double, argmins: [[Int]])] = [:]
        for size in stride(from: min(k, available.count), through: 1, by: -1) {
            for combo in combinations(larger, size - 1) {
                let denoms = [available[0]] + combo
                let ideal = idealCounts(t, denoms, curve)
                var bestCost = Double.infinity
                var argmins: [[Int]] = []
                enumerate(denoms, t, monotone) { q in
                    let cost = q.indices.reduce(0.0) { $0 + pow(Double(q[$1]) - ideal[$1], 2) }
                    if cost < bestCost - 1e-9 {
                        bestCost = cost
                        argmins = [q]
                    } else if abs(cost - bestCost) <= 1e-9 {
                        argmins.append(q)
                    }
                }
                if !argmins.isEmpty { oracleByCombo[denoms] = (bestCost, argmins) }
            }
            if !oracleByCombo.isEmpty {
                oracleSize = size
                break
            }
        }

        guard oracleSize > 0 else {
            #expect(outcome.isFailure, "\(label): oracle finds no breakdown but got \(outcome)")
            return
        }
        guard let result = outcome.distribution else {
            Issue.record("\(label): oracle finds a breakdown but got \(outcome)")
            return
        }
        #expect(result.denominations.count == oracleSize, "\(label): denomination count")
        guard let entry = oracleByCombo[result.denominations] else {
            Issue.record("\(label): oracle has no answer for \(result.denominations)")
            return
        }
        let ideal = idealCounts(t, result.denominations, curve)
        let cost = result.quantities.indices.reduce(0.0) { $0 + pow(Double(result.quantities[$1]) - ideal[$1], 2) }
        #expect(abs(entry.cost - cost) <= 1e-6, "\(label): counts \(result.quantities) are not the closest to the ideal")

        func boosted(_ denoms: [Int], _ q: [Int]) -> Double {
            let fit = ChipDistributionOptimizer.calculateFitScoreForDistribution(denominations: denoms, quantities: q, curve: curve)
            return (40...80).contains(q.reduce(0, +)) ? fit * 2 : fit
        }
        let chosen = boosted(result.denominations, result.quantities)
        for (denoms, other) in oracleByCombo {
            // Against the oracle's least favourable tie, so equal-cost alternatives can't flip the check
            let worstTie = other.argmins.map { boosted(denoms, $0) }.min()!
            #expect(chosen >= worstTie - 1e-9, "\(label): \(denoms) scores \(worstTie) > chosen \(chosen)")
        }
    }
}

private extension ChipDistributionOutcome {
    /// A placeholder before a timed call fills the outcome in.
    static let noChipsPlaceholder = ChipDistributionOutcome.invalidInput(.startingChips, value: 0)
}

// MARK: - PlanStacks

private func chip(_ colour: ChipColour, _ value: Int, _ count: Int) -> InventoryChip { InventoryChip(colour: colour, value: value, count: count) }
private func set(_ chips: InventoryChip...) -> ChipInventory { ChipInventory.of(chips) }
private func stackPairs(_ stack: PlayerStack) -> [[Int]] { stack.chips.map { [$0.value, $0.count] } }

private func ready(_ request: StackPlanRequest) -> (stack: PlayerStack, reserve: ReserveCheck, colorUp: ColorUpPlan?)? {
    let outcome = PlanStacks.plan(request)
    guard case let .ready(stack, reserve, colorUp) = outcome else {
        Issue.record("expected a plan for \(request), got \(outcome)")
        return nil
    }
    return (stack, reserve, colorUp)
}

/// Brute force, independent of the optimizer's bitsets: a plain bounded-coin pass over every amount (at
/// least one of the first chip, up to its cap of each).
private enum Oracle {
    static func canMake(_ target: Int, _ chips: [Int], _ caps: [Int]) -> Bool {
        if chips.isEmpty || caps[0] < 1 || chips[0] > target { return false }
        var reach = Array(repeating: false, count: target + 1)
        reach[chips[0]] = true
        for (i, value) in chips.enumerated() { reach = addCoins(reach, value, i == 0 ? caps[0] - 1 : caps[i]) }
        return reach[target]
    }

    /// Every amount `reach` makes, plus 0 to `count` coins of `value`.
    private static func addCoins(_ reach: [Bool], _ value: Int, _ count: Int) -> [Bool] {
        var next = Array(repeating: false, count: reach.count)
        var used = Array(repeating: 0, count: reach.count)
        for amount in reach.indices {
            if reach[amount] {
                next[amount] = true
            } else if amount >= value && next[amount - value] && used[amount - value] < count {
                next[amount] = true
                used[amount] = used[amount - value] + 1
            }
        }
        return next
    }
}

@Suite struct PlanStacksExampleTests {
    @Test func theMockups500ChipSetGives9Players5000EachAndCountsWhatIsLeft() throws {
        let home = ChipInventory.homeSet
        let result = try #require(ready(StackPlanRequest(inventory: home, startingStack: 5_000, players: 9, smallBlind: 25)))
        #expect(result.stack.totalValue == 5_000)
        #expect(result.stack.chips.first?.value == 25, "the 25s pay the 25 small blind")
        for c in result.stack.chips { #expect(9 * c.count <= home.chipWorth(c.value)!.count, "\(c) for 9 players") }
        let left = result.stack.chips.map { (home.chipWorth($0.value)!.count - 9 * $0.count) / $0.count }
        #expect(left.min() == result.reserve.extraStacks)
        #expect(result.reserve.requested == 0)
        #expect(result.reserve.enough)
        #expect(result.colorUp == nil, "no schedule, no color-up plan")
    }

    @Test func aSetMadeFromTheOldCalculatorsAnswerGivesTheSameStackItShowed() throws {
        let old = try #require(optimize(5_000, 50, 5, steep).distribution)
        let oldPairs = pairs(old)
        #expect(oldPairs == [[50, 9], [100, 8], [250, 5], [500, 3], [1_000, 1]])
        let inventory = try #require(ChipInventory.fromLastStack(oldPairs.map { (value: $0[0], perStack: $0[1]) }, players: 5))
        let result = try #require(ready(StackPlanRequest(inventory: inventory, startingStack: 5_000, players: 5, smallBlind: 50)))
        #expect(stackPairs(result.stack) == oldPairs)
    }

    @Test func withPlentyOfEveryStandardChipThePlannerGivesTheOldCalculatorsAnswers() {
        let plenty = ChipInventory.of(ChipColour.allCases.map { chip($0, $0.standardValue, ChipInventory.maxCount) })
        var compared = 0
        for stack in [500, 1_000, 1_500, 2_000, 3_000, 5_000, 7_500, 10_000, 20_000, 50_000] {
            for smallest in [5, 10, 25, 50, 100] {
                for k in 3...6 {
                    for curve in ChipDistributionCurve.allCases {
                        let request = StackPlanRequest(inventory: plenty, startingStack: stack, players: 1, smallBlind: smallest, reserveStacks: 0, maxColours: k, curve: curve)
                        guard let expected = optimize(stack, smallest, k, curve).distribution,
                              expected.quantities.allSatisfy({ $0 <= ChipInventory.maxCount }) else { continue }
                        guard let result = ready(request) else { continue }
                        #expect(stackPairs(result.stack) == pairs(expected), "\(stack)/\(smallest)/\(k)/\(curve.displayName)")
                        compared += 1
                    }
                }
            }
        }
        #expect(compared > 900, "compared \(compared) configs")
    }

    @Test func tooFewBlacksFor9StacksOf1000IsShortByExactlyTheBlacksItNeeds() throws {
        // 25s (10 a stack at most) and 100s can't make 1,000 for 9: eight 100s a stack needs 72 blacks, 27 more
        let inventory = set(chip(.green, 25, 90), chip(.black, 100, 45))
        let outcome = PlanStacks.plan(StackPlanRequest(inventory: inventory, startingStack: 1_000, players: 9, smallBlind: 25))
        guard case let .short(shortfall, canMake, stackIfAdded, _) = outcome else {
            Issue.record("\(outcome)")
            return
        }
        #expect(shortfall == ChipShortfall(colour: .black, value: 100, more: 27, stacks: 9))
        // 12 × 25 + 7 × 100 makes 6 stacks (90 / 12 = 7, 45 / 7 = 6); nothing makes 7
        #expect(canMake == 6)
        let fixed = try #require(stackIfAdded)
        #expect(fixed.totalValue == 1_000)
        #expect(fixed.countOf(100) <= 72 / 9 && fixed.countOf(25) <= 10, "\(stackPairs(fixed))")
    }

    @Test func aReserveIsPlannedForWhenTheSetCanHoldIt() throws {
        let inventory = set(chip(.green, 25, 150), chip(.black, 100, 150), chip(.purple, 500, 100))
        let result = try #require(ready(StackPlanRequest(inventory: inventory, startingStack: 2_000, players: 8, smallBlind: 25, reserveStacks: 4)))
        #expect(result.reserve.enough)
        #expect(result.reserve.extraStacks >= 4)
        for c in result.stack.chips { #expect(12 * c.count <= inventory.chipWorth(c.value)!.count, "\(c) for 12 stacks") }
    }

    @Test func aReserveTheSetCantHoldIsReportedWithTheChipsThatWouldMakeIt() throws {
        let inventory = set(chip(.green, 25, 100), chip(.black, 100, 80))
        let result = try #require(ready(StackPlanRequest(inventory: inventory, startingStack: 1_000, players: 9, smallBlind: 25, reserveStacks: 3)))
        #expect(!result.reserve.enough)
        #expect(result.reserve.extraStacks < 3)
        let fix = try #require(result.reserve.shortfall)
        #expect(fix.stacks == 12)
        let fixed = inventory.withCount(fix.colour, inventory[fix.colour]!.count + fix.more)
        #expect(ready(StackPlanRequest(inventory: fixed, startingStack: 1_000, players: 9, smallBlind: 25, reserveStacks: 3))?.reserve.enough == true)
    }

    @Test func chipsSmallerThanTheOneThatPaysTheSmallBlindStayInTheBox() throws {
        let inventory = set(chip(.white, 1, 500), chip(.red, 5, 500), chip(.green, 25, 200), chip(.black, 100, 200))
        let result = try #require(ready(StackPlanRequest(inventory: inventory, startingStack: 3_000, players: 6, smallBlind: 50)))
        #expect(result.stack.chips.first?.value == 25, "25 is the largest chip that pays 50")
        #expect(!result.stack.chips.contains { $0.value < 25 })
    }

    @Test func customColoursAndValuesPlanLikeAnyOther() throws {
        let inventory = set(chip(.white, 25, 200), chip(.red, 100, 200), chip(.blue, 500, 100))
        let result = try #require(ready(StackPlanRequest(inventory: inventory, startingStack: 4_000, players: 8, smallBlind: 25)))
        #expect(result.stack.chips.first?.colour == .white)
        #expect(result.stack.totalValue == 4_000)
    }

    @Test func eachProblemNoNumberOfChipsCanFixIsNamed() {
        let home = ChipInventory.homeSet
        let plan = { (inventory: ChipInventory, stack: Int, players: Int, blind: Int, reserve: Int) in
            PlanStacks.plan(StackPlanRequest(inventory: inventory, startingStack: stack, players: players, smallBlind: blind, reserveStacks: reserve))
        }
        #expect(plan(.empty, 5_000, 9, 25, 0) == .noChips)
        #expect(plan(ChipColour.allCases.reduce(home) { $0.withCount($1, 0) }, 5_000, 9, 25, 0) == .noChips)
        #expect(plan(home.without(.green), 5_000, 9, 25, 0) == .noChipForSmallBlind(smallBlind: 25))
        #expect(plan(home, 5_000, 9, 30, 0) == .noChipForSmallBlind(smallBlind: 30))
        #expect(plan(home, 5_010, 9, 25, 0) == .stackNotReachable(stack: 5_010, unit: 25))
        #expect(plan(home, 20, 9, 25, 0) == .stackSmallerThanSmallestChip(stack: 20, smallestChip: 25))
        #expect(plan(home, 5_000, 0, 25, 0) == .invalidInput(.players, value: 0))
        #expect(plan(home, 0, 9, 25, 0) == .invalidInput(.startingStack, value: 0))
        #expect(plan(home, 5_000, 9, 25, -1) == .invalidInput(.reserve, value: -1))
        #expect(plan(home, 5_000, 9, 0, 0) == .invalidInput(.smallBlind, value: 0))
        #expect(plan(set(chip(.white, 1, 9_999)), 1_000_000, 1, 1, 0) == .stackTooBig(stack: 1_000_000, unit: 1))
    }
}

@Suite struct PlanStacksColorUpTests {
    /// The clock's default ladder (3 h, 20-minute levels, 5,000 from 50s) plus its 3 overtime levels.
    private let levels = [50, 100, 150, 300, 500, 800, 1_500, 3_000, 5_000, 10_000, 20_000, 40_000].enumerated().map { i, sb in
        BlindLevel(level: i + 1, smallBlind: sb, bigBlind: 2 * sb, ante: 0, roundStartMinute: i * 20)
    }

    private func schedule(_ breaksAfter: Int...) -> BlindSchedule {
        BlindSchedule(
            levels: levels, regularLevelCount: 9,
            breaks: breaksAfter.enumerated().map { ScheduledBreak(number: $0 + 1, afterLevel: $1) },
            smallestChip: 50, startingChips: 5_000
        )
    }

    private func request(_ inventory: ChipInventory, players: Int, schedule: BlindSchedule, reserve: Int = 0) -> StackPlanRequest {
        StackPlanRequest(inventory: inventory, startingStack: 5_000, players: players, smallBlind: 50, reserveStacks: reserve, maxColours: 4, schedule: schedule)
    }

    private let inventory = set(chip(.orange, 50, 200), chip(.black, 100, 200), chip(.purple, 500, 100), chip(.yellow, 1_000, 100))

    @Test func breaksEvery4Levels50sAtBreak1Then100sAnd500sAtBreak2() throws {
        let result = try #require(ready(request(inventory, players: 9, schedule: schedule(4, 8))))
        let q = Dictionary(uniqueKeysWithValues: result.stack.chips.map { ($0.value, $0.count) })
        let plan = try #require(result.colorUp)
        #expect(plan.stacksInPlay == 9)

        let fifties = 9 * (q[50] ?? 0) * 50
        let step1 = ColorUpStep(
            chips: [ChipRef(colour: .orange, value: 50)], into: ChipRef(colour: .black, value: 100),
            fromLevel: 4, breakNumber: 1, afterLevel: 4,
            needed: (fifties + 99) / 100, spare: 200 - 9 * (q[100] ?? 0) - (fifties + 99) / 100
        )
        let bigValue = fifties + 9 * (q[100] ?? 0) * 100 + 9 * (q[500] ?? 0) * 500
        let step2 = ColorUpStep(
            // The purples only if the stack has some: a chip nobody holds needs no color-up
            chips: [ChipRef(colour: .black, value: 100), ChipRef(colour: .purple, value: 500)].filter { $0.value == 100 || q[500] != nil },
            into: ChipRef(colour: .yellow, value: 1_000),
            fromLevel: 7, breakNumber: 2, afterLevel: 8,
            needed: (bigValue + 999) / 1_000, spare: 100 - 9 * (q[1_000] ?? 0) - (bigValue + 999) / 1_000
        )
        #expect(plan.steps == [step1, step2])
    }

    @Test func thePlanPlacesColorUpsOnTheSameBreaksAsTheClockWould() {
        let clock = ColorUpPlanner.plan(levels, smallestChip: 50)
        let chipSet = ColorUpPlanner.planFor(levels, chips: [50, 100, 500, 1_000, 5_000])
        #expect(clock == chipSet)
        #expect(chipSet == [3: [50], 6: [100], 7: [500], 8: [1_000]])
    }

    @Test func withNoBreaksChipsColorUpAtTheStartOfTheLevelThatStopsNeedingThem() throws {
        let steps = try #require(ready(request(inventory, players: 9, schedule: schedule()))?.colorUp?.steps)
        #expect(steps.map(\.fromLevel) == [4, 7, 8])
        #expect(steps.allSatisfy { $0.breakNumber == nil && $0.afterLevel == nil })
        #expect(steps.map(\.into.value) == [100, 500, 1_000])
        #expect(steps.map { $0.chips.map(\.value) } == [[50], [100], [500]])
    }

    @Test func aChipOffTheSmallestChipsPathStillColorsUp() throws {
        let withPinks = try #require(inventory.withChip(chip(.pink, 250, 100)))
        #expect(ColorUpPlanner.planFor(levels, chips: withPinks.chips.map(\.value)) == [3: [50], 6: [100, 250], 7: [500]])
    }

    @Test func tooFewBigChipsInTheBoxShowsANegativeSpare() throws {
        let result = try #require(ready(request(inventory.withCount(.black, 120), players: 9, schedule: schedule(4, 8))))
        let first = try #require(result.colorUp?.steps.first)
        #expect(first.into.value == 100)
        #expect(first.spare == 120 - 9 * result.stack.countOf(100) - first.needed)
    }

    @Test func thePlanCountsTheReservesStacksAsInPlay() {
        #expect(ready(request(inventory, players: 8, schedule: schedule(4, 8), reserve: 2))?.colorUp?.stacksInPlay == 10)
    }
}

@Suite struct PlanStacksPropertyTests {
    private let values = [5, 10, 20, 25, 50, 100, 250, 500, 1_000, 2_000, 5_000, 30, 75, 300]
    private let stacks = [500, 1_000, 1_500, 2_000, 2_500, 3_000, 4_000, 5_000, 7_500, 10_000, 15_000, 20_000, 1_234, 5_010]
    private let blinds = [5, 10, 25, 50, 100]

    private func randomRequest(_ rnd: inout SeededRandom) -> StackPlanRequest {
        let n = Int.random(in: 1..<7, using: &rnd)
        let colours = Array(ChipColour.allCases.shuffled(using: &rnd).prefix(n))
        let chosen = Array(values.shuffled(using: &rnd).prefix(n))
        var chips: [InventoryChip] = []
        for (c, v) in zip(colours, chosen) { chips.append(chip(c, v, Int.random(in: 0...400, using: &rnd))) }
        return StackPlanRequest(
            inventory: ChipInventory.of(chips), startingStack: stacks.randomElement(using: &rnd)!,
            players: Int.random(in: 1..<13, using: &rnd), smallBlind: blinds.randomElement(using: &rnd)!,
            reserveStacks: Int.random(in: 0..<6, using: &rnd), maxColours: Int.random(in: 2..<7, using: &rnd),
            curve: ChipDistributionCurve.allCases.randomElement(using: &rnd)!
        )
    }

    private func kind(_ plan: StackPlan) -> String {
        switch plan {
        case .ready: "Ready"
        case .short: "Short"
        case .noChips: "NoChips"
        case .noChipForSmallBlind: "NoChipForSmallBlind"
        case .stackSmallerThanSmallestChip: "StackSmallerThanSmallestChip"
        case .stackNotReachable: "StackNotReachable"
        case .stackTooBig: "StackTooBig"
        case .invalidInput: "InvalidInput"
        }
    }

    @Test func randomSetsGiveExactStacksWithinTheCapsAndRealMinimalCheapestShortfalls() {
        var rnd = SeededRandom(seed: 2026_10_05)
        var seen: [String: Int] = [:]
        for i in 0..<1_500 {
            let request = randomRequest(&rnd)
            let outcome = PlanStacks.plan(request)
            seen[kind(outcome), default: 0] += 1
            let at = "case \(i): \(request)"
            switch outcome {
            case let .ready(stack, reserve, _): checkReady(request, stack, reserve, at)
            case let .short(shortfall, canMake, stackIfAdded, _): checkShort(request, shortfall, canMake, stackIfAdded, at)
            default: checkUnplannable(request, outcome, at)
            }
        }
        // The generator reaches every kind of answer
        for kind in ["Ready", "Short", "NoChipForSmallBlind", "StackNotReachable"] {
            #expect((seen[kind] ?? 0) >= 20, "only \(seen[kind] ?? 0) \(kind) answers: \(seen)")
        }
    }

    @Test func theBitsetFeasibilityAndTheCappedOptimizerAgreeWithBruteForce() {
        var rnd = SeededRandom(seed: 77)
        for i in 0..<3_000 {
            let n = Int.random(in: 1..<6, using: &rnd)
            let chips = Array(values.filter { $0 <= 1_000 }.shuffled(using: &rnd).prefix(n)).sorted()
            let caps = (0..<n).map { _ in Int.random(in: 0..<25, using: &rnd) }
            let target = Int.random(in: 1..<200, using: &rnd) * 25
            let expected = Oracle.canMake(target, chips, caps)
            let at = "case \(i): \(target) from \(chips) capped \(caps)"
            #expect(ChipDistributionOptimizer.canMakeWithinCaps(targetValue: target, chips: chips, caps: caps) == expected, "\(at)")
            let found = ChipDistributionOptimizer.optimizeWithinCaps(
                targetValue: target, chips: chips, caps: caps, denominationCount: Int.random(in: 1..<6, using: &rnd),
                curve: ChipDistributionCurve.allCases.randomElement(using: &rnd)!
            )
            #expect((found != nil) == expected, "\(at)")
            if let d = found?.distribution {
                #expect(zip(d.denominations, d.quantities).reduce(0) { $0 + $1.0 * $1.1 } == target, "\(at)")
                #expect(d.denominations.first == chips[0], "\(at)")
                for (v, q) in zip(d.denominations, d.quantities) {
                    let cap = caps[chips.firstIndex(of: v)!]
                    #expect(q >= 1 && q <= cap, "\(at): \(q) × \(v)")
                }
            }
        }
    }

    private func candidates(_ request: StackPlanRequest) -> (list: [InventoryChip], smallest: Int)? {
        let owned = request.inventory.owned
        guard let smallest = owned.filter({ request.smallBlind % $0.value == 0 }).max(by: { $0.value < $1.value }) else { return nil }
        let list = owned.filter { $0.value == smallest.value || ($0.value > smallest.value && $0.value <= request.startingStack / 3) }
        return (list, smallest.value)
    }

    private func oracle(_ request: StackPlanRequest, _ stacks: Int, extra: (ChipColour, Int)? = nil) -> Bool {
        if stacks <= 0 { return true }
        guard let (list, _) = candidates(request) else { return false }
        let caps = list.map { c -> Int in
            let more = extra?.0 == c.colour ? extra!.1 : 0
            return (c.count + more) / stacks
        }
        return Oracle.canMake(request.startingStack, list.map(\.value), caps)
    }

    private func checkStack(_ request: StackPlanRequest, _ stack: PlayerStack, _ stacks: Int, _ inventory: ChipInventory, _ at: String) {
        guard let (list, smallest) = candidates(request) else {
            Issue.record("\(at): no candidates")
            return
        }
        #expect(stack.totalValue == Int64(request.startingStack), "\(at): adds up")
        #expect(stack.chips.first?.value == smallest, "\(at): smallest chip pays the small blind")
        for c in stack.chips {
            #expect(c.count >= 1, "\(at)")
            #expect(list.contains { $0.value == c.value && $0.colour == c.colour }, "\(at): \(c) is a candidate")
            let owned = inventory.chipWorth(c.value)?.count ?? 0
            #expect(stacks * c.count <= owned, "\(at): \(stacks) × \(c) within \(owned)")
        }
        if !stack.moreColoursThanAsked { #expect(stack.chips.count <= request.maxColours, "\(at): colours") }
    }

    private func checkReady(_ request: StackPlanRequest, _ stack: PlayerStack, _ reserve: ReserveCheck, _ at: String) {
        checkStack(request, stack, request.players, request.inventory, at)
        let left = stack.chips.map { (request.inventory.chipWorth($0.value)!.count - request.players * $0.count) / $0.count }
        #expect(left.min() == reserve.extraStacks, "\(at): extra stacks")
        #expect(reserve.requested == request.reserveStacks, "\(at)")
        if reserve.enough {
            checkStack(request, stack, request.players + request.reserveStacks, request.inventory, at)
        } else {
            // Short of the reserve only when no stack at all leaves it
            #expect(!oracle(request, request.players + request.reserveStacks), "\(at): a stack leaving the reserve exists")
            if let fix = reserve.shortfall {
                #expect(oracle(request, fix.stacks, extra: (fix.colour, fix.more)), "\(at): the reserve fix works")
            }
        }
    }

    private func checkShort(_ request: StackPlanRequest, _ shortfall: ChipShortfall?, _ n: Int, _ stackIfAdded: PlayerStack?, _ at: String) {
        let players = request.players
        #expect(!oracle(request, players), "\(at): short, yet a stack exists")
        #expect((0..<players).contains(n) && oracle(request, n) && !oracle(request, n + 1), "\(at): \(n) stacks")

        guard let (list, _) = candidates(request) else { return }
        // The cheapest single-colour fix, found on its own: fewest chips, then the smaller chip
        let cheapest = list.compactMap { c -> ChipShortfall? in
            let most = request.startingStack / c.value
            let current = c.count / players
            if current >= most || !oracle(request, players, extra: (c.colour, most * players - c.count)) { return nil }
            var low = current + 1, high = most
            while low < high {
                let mid = (low + high) / 2
                if oracle(request, players, extra: (c.colour, mid * players - c.count)) { high = mid } else { low = mid + 1 }
            }
            return ChipShortfall(colour: c.colour, value: c.value, more: low * players - c.count, stacks: players)
        }.min { ($0.more, $0.value) < ($1.more, $1.value) }
        #expect(shortfall == cheapest, "\(at): the cheapest fix")

        guard let fix = shortfall else { return }
        let fixed = request.inventory.withCount(fix.colour, request.inventory[fix.colour]!.count + fix.more)
        if fixed[fix.colour]!.count == request.inventory[fix.colour]!.count + fix.more, let stackIfAdded {
            checkStack(request, stackIfAdded, players, fixed, at)
        }
    }

    private func checkUnplannable(_ request: StackPlanRequest, _ outcome: StackPlan, _ at: String) {
        let owned = request.inventory.owned
        switch outcome {
        case .noChips: #expect(owned.isEmpty, "\(at)")
        case .noChipForSmallBlind: #expect(!owned.contains { request.smallBlind % $0.value == 0 }, "\(at)")
        case let .stackSmallerThanSmallestChip(_, smallest): #expect(request.startingStack < smallest, "\(at)")
        case let .stackNotReachable(_, unit):
            let expected = candidates(request)!.list.reduce(0) { gcd($0, $1.value) }
            #expect(unit == expected, "\(at)")
            #expect(request.startingStack % unit != 0, "\(at)")
            #expect(!oracle(request, 1), "\(at)")
        default: Issue.record("\(at): unexpected \(outcome)")
        }
    }
}
