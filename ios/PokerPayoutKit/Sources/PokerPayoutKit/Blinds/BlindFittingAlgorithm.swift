// Ports core/utils/BlindFittingAlgorithm.kt.
import Foundation

/// The fitted blinds and how closely they follow the ideal curve.
public struct BlindFittingResult: Equatable, Sendable {
    public var blinds: [Int]
    public var fitScore: Double
    public var calculatedGrowthRate: Double
}

/// Why no in-band ladder exists for a configuration.
public enum LadderProblem: Sendable {
    /// Blinds would have to more than double at some level: too few rounds or too big a stack.
    case tooSteep
    /// Blinds would have to rise by less than 1.3x somewhere: too many rounds or too small a stack.
    case tooFlat
    /// The starting stack isn't a whole number of smallest chips.
    case stackNotMultipleOfChip
}

/// No ladder satisfies the rules. The message says which way to adjust.
public struct BlindLadderError: Error, Equatable, CustomStringConvertible {
    public let problem: LadderProblem
    public let message: String
    public var description: String { message }
}

/// Builds a small-blind ladder from the smallest chip to the starting stack. Every ladder it returns
/// starts at the smallest chip, ends at the starting stack, holds multiples of the smallest chip, and
/// grows by 1.3x to 2.0x at every step. Among the valid ladders it picks the one closest (in log space)
/// to the ideal geometric curve, preferring values players expect (300 and 1,500 over 275 and 1,725).
public enum BlindFittingAlgorithm {
    /// The biggest starting stack a ladder may end on: its big blind, twice the stack, must still fit a
    /// Kotlin `Int`.
    public static let maxStartingChips = Int(Int32.max) / 2

    /// Fits blinds to the band. Throws `BlindLadderError` if no in-band ladder exists, `InvalidBlindInput`
    /// for fewer than 2 rounds, a non-positive chip, or a stack below the smallest chip.
    public static func fitBlinds(numRounds: Int, smallestChip: Int, startingChips: Int) throws -> BlindFittingResult {
        try require(numRounds >= 2, "Must have at least 2 rounds")
        try require(smallestChip > 0, "Smallest chip must be positive")
        try require(startingChips >= smallestChip, "Starting chips must be >= smallest chip")

        let growthRate = calculateGrowthRate(numRounds, smallestChip, startingChips)
        if let problem = problemWith(numRounds, smallestChip, startingChips, growthRate) { throw problem }

        let target = Int64(startingChips / smallestChip)
        let windows = BlindLadderSearch.windows(numRounds, target)
        let ladder = BlindLadderSearch.bestLadder(numRounds, smallestChip, target, windows, growthRate)
            ?? BlindLadderSearch.greedyLadder(numRounds, smallestChip, target, windows, growthRate)
        let blinds = ladder.map { Int($0 * Int64(smallestChip)) }
        return BlindFittingResult(blinds: blinds, fitScore: fitScore(blinds, growthRate), calculatedGrowthRate: growthRate)
    }

    /// True when `fitBlinds` would return a ladder for this configuration.
    public static func isFeasible(numRounds: Int, smallestChip: Int, startingChips: Int) -> Bool {
        numRounds >= 2 && smallestChip > 0 && startingChips >= smallestChip &&
            startingChips <= maxStartingChips && startingChips % smallestChip == 0 &&
            BlindLadderSearch.feasibleTargets(numRounds).contains(Int64(startingChips / smallestChip))
    }

    /// Starting stacks that give an in-band ladder of `numRounds` levels from `smallestChip`, or nil if
    /// none are `maxStartingChips` or less. Every multiple of `smallestChip` in the range is feasible.
    public static func feasibleStackRange(numRounds: Int, smallestChip: Int) -> ClosedRange<Int64>? {
        guard numRounds >= 2, smallestChip > 0 else { return nil }
        let targets = BlindLadderSearch.feasibleTargets(numRounds)
        let chip = Int64(smallestChip)
        let low = targets.lowerBound * chip
        guard low <= Int64(maxStartingChips) else { return nil }
        return low...(min(targets.upperBound, Int64(maxStartingChips) / chip) * chip)
    }

    private static func problemWith(_ numRounds: Int, _ smallestChip: Int, _ startingChips: Int, _ growthRate: Double) -> BlindLadderError? {
        let targets = BlindLadderSearch.feasibleTargets(numRounds)
        let target = Int64(startingChips / smallestChip)
        let minRate = BlindStructureConstants.minBlindGrowthRate
        let maxRate = BlindStructureConstants.maxBlindGrowthRate
        if startingChips % smallestChip != 0 {
            let below = startingChips / smallestChip * smallestChip
            return BlindLadderError(
                problem: .stackNotMultipleOfChip,
                message: "Starting chips \(startingChips) aren't a multiple of the smallest chip \(smallestChip). Try \(below) or \(below + smallestChip)."
            )
        }
        if target > targets.upperBound {
            return BlindLadderError(
                problem: .tooSteep,
                message: "Calculated growth rate \(fixed(growthRate, 3)) is too high (max: \(fixed(maxRate, 2))). Try more rounds or smaller starting chips."
            )
        }
        if startingChips > maxStartingChips {
            return BlindLadderError(
                problem: .tooSteep,
                message: "Starting chips \(startingChips) make a big blind too big to count (at most \(maxStartingChips)). Try smaller starting chips."
            )
        }
        if growthRate < minRate {
            return BlindLadderError(
                problem: .tooFlat,
                message: "Calculated growth rate \(fixed(growthRate, 3)) is too low (min: \(fixed(minRate, 2))). Try fewer rounds or larger starting chips."
            )
        }
        if target < targets.lowerBound {
            return BlindLadderError(
                problem: .tooFlat,
                message: "Calculated growth rate \(fixed(growthRate, 3)) is too low (min: \(fixed(minRate, 2))) to climb in whole \(smallestChip)-chip steps without a level rising by less than \(fixed(minRate, 1))x. Try fewer rounds or larger starting chips."
            )
        }
        return nil
    }

    /// r = (startingChips / smallestChip)^(1 / (numRounds - 1))
    private static func calculateGrowthRate(_ numRounds: Int, _ smallestChip: Int, _ startingChips: Int) -> Double {
        pow(Double(startingChips) / Double(smallestChip), 1.0 / Double(numRounds - 1))
    }

    /// 1 - RMSE in log space against the ideal curve; closer to 1 is a better fit.
    private static func fitScore(_ blinds: [Int], _ growthRate: Double) -> Double {
        if blinds.count < 2 { return 1.0 }
        let first = Double(blinds[0])
        var sumSquaredError = 0.0
        for (i, blind) in blinds.enumerated() {
            let error = log(Double(blind)) - log(first * pow(growthRate, Double(i)))
            sumSquaredError += error * error
        }
        return (1.0 - (sumSquaredError / Double(blinds.count)).squareRoot()).clamped(0.0, 1.0)
    }

    /// `%.{digits}f` with a '.' whatever the locale (Kotlin's `Locale.ROOT`).
    static func fixed(_ value: Double, _ digits: Int) -> String {
        String(format: "%.\(digits)f", locale: Locale(identifier: "en_US_POSIX"), value)
    }
}
