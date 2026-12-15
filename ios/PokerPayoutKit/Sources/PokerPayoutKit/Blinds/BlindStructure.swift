// Ports core/constants/BlindStructureConstants.kt, core/utils/BlindStructureCalculator.kt and the
// schedule types of core/utils/BlindScheduleProvider.kt.
//
// Chip counts are Swift `Int` (64-bit), but every limit is Kotlin's 32-bit `Int` (`Int32.max`), so
// a setup Android rejects for size is rejected here too.

/// The limits every blind ladder keeps.
public enum BlindStructureConstants {
    /// Blinds grow by at least 30% (1.3x) from one level to the next.
    public static let minBlindGrowthRate = 1.3
    /// Blinds grow by at most 100% (2.0x) from one level to the next.
    public static let maxBlindGrowthRate = 2.0
    /// Above this, blind values must be "smooth" (end in 0); at or below it any ending is fine (15, 25).
    public static let smoothNumberThreshold = 25
}

/// What a blind schedule is built from. `bigBlindAnteFromLevel` is 0 for no ante; otherwise the 1-based
/// level from which every level has a big-blind ante.
public struct BlindStructureInput: Equatable, Sendable {
    public var players: Int
    public var targetDurationMinutes: Int
    public var smallestChip: Int
    public var startingStack: Int
    public var roundLengthMinutes: Int
    public var bigBlindAnteFromLevel: Int

    public init(
        players: Int, targetDurationMinutes: Int, smallestChip: Int, startingStack: Int,
        roundLengthMinutes: Int, bigBlindAnteFromLevel: Int = 0
    ) {
        self.players = players
        self.targetDurationMinutes = targetDurationMinutes
        self.smallestChip = smallestChip
        self.startingStack = startingStack
        self.roundLengthMinutes = roundLengthMinutes
        self.bigBlindAnteFromLevel = bigBlindAnteFromLevel
    }
}

public struct BlindLevel: Equatable, Hashable, Sendable, Codable {
    public var level: Int
    public var smallBlind: Int
    public var bigBlind: Int
    public var ante: Int
    public var roundStartMinute: Int

    public init(level: Int, smallBlind: Int, bigBlind: Int, ante: Int, roundStartMinute: Int) {
        self.level = level
        self.smallBlind = smallBlind
        self.bigBlind = bigBlind
        self.ante = ante
        self.roundStartMinute = roundStartMinute
    }
}

/// Every level the clock can reach, in order: the regular levels, then the overtime levels it adds
/// after them. `breaks` are the breaks between levels.
public struct BlindSchedule: Equatable, Sendable {
    public var levels: [BlindLevel]
    public var regularLevelCount: Int
    public var breaks: [ScheduledBreak]
    /// The first small blind: the smallest chip the game needs.
    public var smallestChip: Int
    public var startingChips: Int

    public init(levels: [BlindLevel], regularLevelCount: Int, breaks: [ScheduledBreak], smallestChip: Int, startingChips: Int) {
        self.levels = levels
        self.regularLevelCount = regularLevelCount
        self.breaks = breaks
        self.smallestChip = smallestChip
        self.startingChips = startingChips
    }
}

/// Break `number` (1-based) comes after level `afterLevel` (1-based).
public struct ScheduledBreak: Equatable, Hashable, Sendable {
    public var number: Int
    public var afterLevel: Int

    public init(number: Int, afterLevel: Int) {
        self.number = number
        self.afterLevel = afterLevel
    }
}

/// A precondition Kotlin checks with `require` (an `IllegalArgumentException`).
public struct InvalidBlindInput: Error, Equatable, CustomStringConvertible {
    public let description: String
}

public enum BlindStructureCalculator {
    public static let maxOvertimeLevels = 3

    /// A blind schedule: duration / round length levels (at least 2), from the smallest chip to the
    /// starting stack, every step within 1.3x-2.0x. `roundStartMinute` counts playing time only.
    /// Throws `BlindLadderError` when no in-band ladder exists, `InvalidBlindInput` for impossible input.
    public static func generateSchedule(_ input: BlindStructureInput) throws -> [BlindLevel] {
        try require(input.players > 0, "Player count must be greater than zero")
        try require(input.targetDurationMinutes > 0, "Target duration must be positive")
        try require(input.smallestChip > 0, "Smallest chip must be positive")
        try require(input.startingStack > 0, "Starting stack must be positive")
        try require(input.roundLengthMinutes > 0, "Round length must be positive")
        try require(input.bigBlindAnteFromLevel >= 0, "Ante level can't be negative")

        let numRounds = max(input.targetDurationMinutes / input.roundLengthMinutes, 2)
        let result = try BlindFittingAlgorithm.fitBlinds(
            numRounds: numRounds, smallestChip: input.smallestChip, startingChips: input.startingStack
        )
        return result.blinds.enumerated().map { index, smallBlind in
            let levelNumber = index + 1
            let bigBlind = smallBlind * 2
            return BlindLevel(
                level: levelNumber,
                smallBlind: smallBlind,
                bigBlind: bigBlind,
                ante: bigBlindAnte(levelNumber, bigBlind, input.bigBlindAnteFromLevel),
                roundStartMinute: index * input.roundLengthMinutes
            )
        }
    }

    /// The next overtime level, doubling the previous one, or nil for an empty schedule or when its big
    /// blind would be too big to count (over Kotlin's `Int.MAX_VALUE`), so overtime stops there.
    public static func generateNextOvertimeLevel(
        _ currentSchedule: [BlindLevel], roundLengthMinutes: Int, bigBlindAnteFromLevel: Int = 0
    ) -> BlindLevel? {
        guard let lastLevel = currentSchedule.last, lastLevel.smallBlind * 4 <= Int(Int32.max) else { return nil }
        let levelNumber = currentSchedule.count + 1
        let smallBlind = lastLevel.smallBlind * 2
        let bigBlind = smallBlind * 2
        return BlindLevel(
            level: levelNumber,
            smallBlind: smallBlind,
            bigBlind: bigBlind,
            ante: bigBlindAnte(levelNumber, bigBlind, bigBlindAnteFromLevel),
            roundStartMinute: lastLevel.roundStartMinute + roundLengthMinutes
        )
    }

    private static func bigBlindAnte(_ levelNumber: Int, _ bigBlind: Int, _ fromLevel: Int) -> Int {
        fromLevel >= 1 && fromLevel <= levelNumber ? bigBlind : 0
    }
}

func require(_ condition: Bool, _ message: @autoclosure () -> String) throws {
    if !condition { throw InvalidBlindInput(description: message()) }
}
