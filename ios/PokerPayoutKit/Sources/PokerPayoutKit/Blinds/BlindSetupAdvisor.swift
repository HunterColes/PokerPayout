// Ports core/utils/BlindSetupAdvisor.kt.
import Foundation

/// A one-tap change that turns an invalid blind setup into a valid one.
public enum BlindSetupFix: Equatable, Hashable, Sendable {
    case useRoundLength(minutes: Int, levels: Int)
    case useStartingChips(Int)

    public var label: String {
        switch self {
        case let .useRoundLength(minutes, levels): "Use \(minutes)-min rounds (\(levels) levels)"
        case let .useStartingChips(chips): "Use \(grouped(chips)) starting chips"
        }
    }
}

public enum BlindSetupProblemKind: Sendable {
    case tooFewRounds, unevenRounds, stackTooSmall, stackNotMultipleOfChip, tooSteep, tooFlat
}

/// Why a blind setup can't be played, in plain words, and the nearest setups that can.
public struct BlindSetupProblem: Equatable, Sendable {
    public var kind: BlindSetupProblemKind
    public var explanation: String
    public var fixes: [BlindSetupFix]
}

/// "1,500": a count with US grouping, as Kotlin's `"%,d".format` writes it on an English phone.
func grouped(_ value: Int) -> String {
    let digits = String(value.magnitude)
    var groups: [Substring] = []
    var end = digits.endIndex
    while end > digits.startIndex {
        let start = digits.index(end, offsetBy: -3, limitedBy: digits.startIndex) ?? digits.startIndex
        groups.insert(digits[start..<end], at: 0)
        end = start
    }
    return (value < 0 ? "-" : "") + groups.joined(separator: ",")
}

/// Explains invalid blind setups and finds the nearest valid round length or starting stack. A setup is
/// valid when the duration is a whole number of at least two rounds and `BlindFittingAlgorithm` can
/// build an in-band ladder from the smallest chip to the starting stack.
public enum BlindSetupAdvisor {
    /// Round lengths offered as fixes: multiples of this many minutes.
    private static let roundStepMinutes = 5
    /// Mantissas of the stacks offered as fixes: 1,000, 1,200, 1,500, 2,000, 2,500, 3,000 ...
    private static let niceStackMantissas: [Int64] = [10, 12, 15, 20, 25, 30, 40, 50, 60, 75, 80]
    /// "30" for the 1.3x minimum step.
    private static let minGrowthPercent = Int((BlindStructureConstants.minBlindGrowthRate - 1) * 100)

    private enum Direction { case shorter, longer, either }

    /// Nil when the setup is valid.
    public static func check(durationMinutes: Int, roundLengthMinutes: Int, smallestChip: Int, startingChips: Int) -> BlindSetupProblem? {
        if durationMinutes <= 0 || roundLengthMinutes <= 0 || smallestChip <= 0 {
            return BlindSetupProblem(
                kind: .tooFewRounds,
                explanation: "Duration, round length and smallest chip must all be more than zero.",
                fixes: []
            )
        }
        let rounds = durationMinutes / roundLengthMinutes
        let chip = grouped(smallestChip)
        let stack = grouped(startingChips)
        let duration = describeDuration(durationMinutes)
        func roundFixes(_ direction: Direction) -> [BlindSetupFix] {
            roundLengthFixes(durationMinutes, roundLengthMinutes, smallestChip, startingChips, direction)
        }
        if rounds < 2 {
            return BlindSetupProblem(
                kind: .tooFewRounds,
                explanation: "\(roundLengthMinutes)-minute rounds leave fewer than 2 levels in \(duration).",
                fixes: roundFixes(.shorter)
            )
        }
        if durationMinutes % roundLengthMinutes != 0 {
            return BlindSetupProblem(
                kind: .unevenRounds,
                explanation: "\(duration) doesn't divide into \(roundLengthMinutes)-minute rounds: that's \(rounds) rounds " +
                    "with \(durationMinutes % roundLengthMinutes) minutes left over.",
                fixes: roundFixes(.either)
            )
        }
        if startingChips <= smallestChip {
            return BlindSetupProblem(
                kind: .stackTooSmall,
                explanation: "Starting chips (\(stack)) must be more than the smallest chip (\(chip)).",
                fixes: stackFixes(rounds, smallestChip, startingChips)
            )
        }
        if startingChips % smallestChip != 0 {
            return BlindSetupProblem(
                kind: .stackNotMultipleOfChip,
                explanation: "Starting chips (\(stack)) can't be made from \(chip) chips. Use a multiple of \(chip).",
                fixes: stackFixes(rounds, smallestChip, startingChips)
            )
        }
        if BlindFittingAlgorithm.isFeasible(numRounds: rounds, smallestChip: smallestChip, startingChips: startingChips) { return nil }
        if isTooSteep(rounds, smallestChip, startingChips) {
            return BlindSetupProblem(
                kind: .tooSteep,
                explanation: "\(rounds) levels can't climb from \(chip) to \(stack) without the blinds more than " +
                    "doubling at some level. Use more, shorter rounds or a smaller starting stack.",
                fixes: roundFixes(.shorter) + stackFixes(rounds, smallestChip, startingChips)
            )
        }
        return BlindSetupProblem(
            kind: .tooFlat,
            explanation: "\(rounds) levels are too many to climb from \(chip) to \(stack): some level would rise by " +
                "less than \(minGrowthPercent)%. Use fewer, longer rounds or a bigger starting stack.",
            fixes: roundFixes(.longer) + stackFixes(rounds, smallestChip, startingChips)
        )
    }

    /// Above the fastest (doubling) climb; otherwise it's below the slowest, or too many levels for any.
    private static func isTooSteep(_ rounds: Int, _ smallestChip: Int, _ startingChips: Int) -> Bool {
        guard let range = BlindFittingAlgorithm.feasibleStackRange(numRounds: rounds, smallestChip: smallestChip) else { return false }
        return Int64(startingChips) > range.upperBound
    }

    /// The valid round lengths nearest the current one (at most one on each side).
    private static func roundLengthFixes(_ durationMinutes: Int, _ roundLengthMinutes: Int, _ smallestChip: Int, _ startingChips: Int, _ direction: Direction) -> [BlindSetupFix] {
        let valid = stride(from: roundStepMinutes, through: durationMinutes / 2, by: roundStepMinutes).filter { minutes in
            durationMinutes % minutes == 0 &&
                BlindFittingAlgorithm.isFeasible(numRounds: durationMinutes / minutes, smallestChip: smallestChip, startingChips: startingChips)
        }
        let shorter = valid.last { $0 < roundLengthMinutes }
        let longer = valid.first { $0 > roundLengthMinutes }
        let picked: [Int] = switch direction {
        case .shorter: [shorter ?? longer].compactMap { $0 }
        case .longer: [longer ?? shorter].compactMap { $0 }
        case .either: [shorter, longer].compactMap { $0 }
        }
        return picked.map { .useRoundLength(minutes: $0, levels: durationMinutes / $0) }
    }

    /// The valid starting stack nearest the current one, preferring round numbers.
    private static func stackFixes(_ rounds: Int, _ smallestChip: Int, _ startingChips: Int) -> [BlindSetupFix] {
        guard let range = BlindFittingAlgorithm.feasibleStackRange(numRounds: rounds, smallestChip: smallestChip) else { return [] }
        let nice = niceStacks(range.upperBound).filter { range.contains($0) && $0 % Int64(smallestChip) == 0 }
        let wanted = Double(max(startingChips, 1))
        let distance = { (stack: Int64) in abs(log(Double(stack) / wanted)) }
        let best = nice.min { distance($0) < distance($1) } ?? [range.lowerBound, range.upperBound].min { distance($0) < distance($1) }!
        return [.useStartingChips(Int(best))]
    }

    private static func niceStacks(_ upTo: Int64) -> [Int64] {
        var result: [Int64] = []
        var scale: Int64 = 1
        while scale <= upTo {
            result += niceStackMantissas.map { $0 * scale }
            scale *= 10
        }
        return result
    }

    private static func describeDuration(_ minutes: Int) -> String {
        if minutes % 60 != 0 { return "\(minutes) minutes" }
        return minutes == 60 ? "1 hour" : "\(minutes / 60) hours"
    }
}
