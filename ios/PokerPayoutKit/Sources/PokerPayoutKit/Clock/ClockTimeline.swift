// Ports tournament-feature's domain/clock/ClockTimeline.kt and ClockLevels.kt.
import Foundation

/// Breaks every `everyLevels` levels (0 = none), each `lengthMinutes` long, showing `message`.
public struct BreakSettings: Equatable, Sendable {
    public var everyLevels: Int
    public var lengthMinutes: Int
    public var message: String

    public init(everyLevels: Int = 0, lengthMinutes: Int = defaultLengthMinutes, message: String = "") {
        self.everyLevels = everyLevels
        self.lengthMinutes = lengthMinutes
        self.message = message
    }

    public var enabled: Bool { everyLevels > 0 && lengthMinutes > 0 }

    public static let defaultLengthMinutes = 10
    public static let maxMessageLength = 60
}

/// At a color-up, `chip`s are exchanged for `into`s (25s for 100s: four for one).
public struct ColorUpSwap: Equatable, Hashable, Sendable {
    public var chip: Int
    public var into: Int

    public init(chip: Int, into: Int) {
        self.chip = chip
        self.into = into
    }
}

public struct LevelSegment: Equatable, Sendable {
    /// Index into `ClockTimeline.levels`.
    public var index: Int
    public var level: BlindLevel
    public var isOvertime: Bool
    public var startSeconds: Int
    public var durationSeconds: Int
    public var colorUp: [Int] = []
    public var colorUpSwaps: [ColorUpSwap] = []
}

public struct BreakSegment: Equatable, Sendable {
    /// 1-based.
    public var number: Int
    /// 1-based number of the level the break follows.
    public var afterLevel: Int
    public var message: String
    public var startSeconds: Int
    public var durationSeconds: Int
    public var colorUp: [Int] = []
    public var colorUpSwaps: [ColorUpSwap] = []
}

/// One stretch of the clock: a blind level or a break. Times are seconds of play from the start.
public enum ClockSegment: Equatable, Sendable {
    case level(LevelSegment)
    case breakTime(BreakSegment)

    public var startSeconds: Int {
        switch self {
        case let .level(segment): segment.startSeconds
        case let .breakTime(segment): segment.startSeconds
        }
    }

    public var durationSeconds: Int {
        switch self {
        case let .level(segment): segment.durationSeconds
        case let .breakTime(segment): segment.durationSeconds
        }
    }

    public var endSeconds: Int { startSeconds + durationSeconds }

    /// Chip values no longer needed from here on, to color up during this segment.
    public var colorUp: [Int] {
        switch self {
        case let .level(segment): segment.colorUp
        case let .breakTime(segment): segment.colorUp
        }
    }

    /// What each chip of `colorUp` is exchanged for, in the same order.
    public var colorUpSwaps: [ColorUpSwap] {
        switch self {
        case let .level(segment): segment.colorUpSwaps
        case let .breakTime(segment): segment.colorUpSwaps
        }
    }

    public var asLevel: LevelSegment? { if case let .level(segment) = self { segment } else { nil } }
    public var asBreak: BreakSegment? { if case let .breakTime(segment) = self { segment } else { nil } }
    public var isBreak: Bool { asBreak != nil }
}

/// The whole tournament laid out in time: the regular levels with breaks between them, then up to
/// `BlindStructureCalculator.maxOvertimeLevels` doubling overtime levels. The clock is a single number,
/// seconds of play, and everything on screen is looked up from it here.
public struct ClockTimeline: Equatable, Sendable {
    public let segments: [ClockSegment]
    /// When the last regular level ends and overtime begins.
    public let regularEndSeconds: Int
    public let levels: [LevelSegment]
    /// When the last overtime level ends: the clock finishes here.
    public let endSeconds: Int

    private init(segments: [ClockSegment], regularEndSeconds: Int) {
        self.segments = segments
        self.regularEndSeconds = regularEndSeconds
        self.levels = segments.compactMap(\.asLevel)
        self.endSeconds = segments.last?.endSeconds ?? 0
    }

    public var isEmpty: Bool { segments.isEmpty }

    /// Index of the segment running at `elapsedSeconds`; the last one once the clock has finished.
    public func segmentIndexAt(_ elapsedSeconds: Int) -> Int {
        if segments.isEmpty { return -1 }
        let index = segments.lastIndex { $0.startSeconds <= elapsedSeconds } ?? -1
        return index.clamped(0, segments.count - 1)
    }

    public func segmentAt(_ elapsedSeconds: Int) -> ClockSegment? {
        let index = segmentIndexAt(elapsedSeconds)
        return segments.indices.contains(index) ? segments[index] : nil
    }

    /// The first level after segment `segmentIndex`, or nil at the end.
    public func nextLevelAfter(_ segmentIndex: Int) -> LevelSegment? {
        let start = max(segmentIndex + 1, 0)
        guard start < segments.count else { return nil }
        return segments[start...].lazy.compactMap(\.asLevel).first
    }

    /// Overtime levels that have started by `elapsedSeconds`; later ones stay hidden.
    public func overtimeLevelsRevealedAt(_ elapsedSeconds: Int) -> Int {
        levels.filter { $0.isOvertime && $0.startSeconds <= elapsedSeconds }.count
    }

    /// Segments to show at `elapsedSeconds`: everything except overtime levels that haven't started.
    public func visibleSegmentsAt(_ elapsedSeconds: Int) -> [ClockSegment] {
        segments.filter { segment in
            guard let level = segment.asLevel else { return true }
            return !level.isOvertime || level.startSeconds <= elapsedSeconds
        }
    }

    public static let empty = ClockTimeline(segments: [], regularEndSeconds: 0)

    /// The timeline for `regularLevels`. Color-ups follow `chipSet`, your chip set, when it has a chip
    /// that pays `smallestChip`; otherwise they follow a common home set's chips.
    public static func build(
        regularLevels: [BlindLevel],
        roundLengthMinutes: Int,
        breaks: BreakSettings = BreakSettings(),
        smallestChip: Int? = nil,
        bigBlindAnteFromLevel: Int = 0,
        chipSet: ChipSetChips? = nil
    ) -> ClockTimeline {
        if regularLevels.isEmpty || roundLengthMinutes <= 0 { return empty }
        let smallestChip = smallestChip ?? regularLevels.first?.smallBlind ?? 1

        var allLevels = regularLevels
        for _ in 0..<BlindStructureCalculator.maxOvertimeLevels {
            if let next = BlindStructureCalculator.generateNextOvertimeLevel(
                allLevels, roundLengthMinutes: roundLengthMinutes, bigBlindAnteFromLevel: bigBlindAnteFromLevel
            ) { allLevels.append(next) }
        }
        let breakAfter = breaks.enabled
            ? (0..<(regularLevels.count - 1)).filter { ($0 + 1) % breaks.everyLevels == 0 }
            : []
        let chain = chipSet.map { $0.chainFor(smallestChip) }.flatMap { $0.isEmpty ? nil : $0 }
        let plan = chain.map { ColorUpPlanner.planFor(allLevels, chips: $0) } ?? ColorUpPlanner.plan(allLevels, smallestChip: smallestChip)
        let colorUps = placeColorUps(plan, breakAfter)
        var swaps = SwapTracker(chain: chain)

        let roundSeconds = roundLengthMinutes * 60
        let breakSeconds = breaks.lengthMinutes * 60
        var segments: [ClockSegment] = []
        var clock = 0
        var regularEnd = 0
        for (index, level) in allLevels.enumerated() {
            let chips = colorUps.levels[index] ?? []
            segments.append(.level(LevelSegment(
                index: index, level: level, isOvertime: index >= regularLevels.count,
                startSeconds: clock, durationSeconds: roundSeconds, colorUp: chips, colorUpSwaps: swaps.after(chips)
            )))
            clock += roundSeconds
            if index == regularLevels.count - 1 { regularEnd = clock }
            if let position = breakAfter.firstIndex(of: index) {
                let number = position + 1
                let onBreak = colorUps.breaks[number] ?? []
                segments.append(.breakTime(BreakSegment(
                    number: number, afterLevel: level.level,
                    message: breaks.message.trimmingCharacters(in: .whitespacesAndNewlines),
                    startSeconds: clock, durationSeconds: breakSeconds,
                    colorUp: onBreak, colorUpSwaps: swaps.after(onBreak)
                )))
                clock += breakSeconds
            }
        }
        return ClockTimeline(segments: segments, regularEndSeconds: regularEnd)
    }

    /// What colored-up chips are exchanged for, color-up by color-up in the clock's order: with your chip
    /// set, the next chip of it that stays in play and is a multiple; otherwise a home set's next chip up.
    private struct SwapTracker {
        let chain: [Int]?
        var dropped = Set<Int>()

        mutating func after(_ chips: [Int]) -> [ColorUpSwap] {
            dropped.formUnion(chips)
            return chips.compactMap { chip in into(chip).map { ColorUpSwap(chip: chip, into: $0) } }
        }

        private func into(_ chip: Int) -> Int? {
            guard let chain else { return ColorUpPlanner.nextChipUp(chip) }
            return chain.first { $0 > chip && $0 % chip == 0 && !dropped.contains($0) }
        }
    }

    /// A chip that drops out from level i is colored up at the first break whose next level is i or
    /// later; with no such break, it's flagged on level i itself.
    private static func placeColorUps(_ plan: [Int: [Int]], _ breakAfter: [Int]) -> (levels: [Int: [Int]], breaks: [Int: [Int]]) {
        var onLevels: [Int: [Int]] = [:]
        var onBreaks: [Int: [Int]] = [:]
        for levelIndex in plan.keys.sorted() {
            let chips = plan[levelIndex]!
            let breakIndex = ColorUpPlanner.breakFor(levelIndex, breakAfter)
            if breakIndex >= 0 {
                onBreaks[breakIndex + 1, default: []] += chips
            } else {
                onLevels[levelIndex, default: []] += chips
            }
        }
        return (onLevels, onBreaks)
    }
}

/// A blind setup's regular levels, or why it has none (`problem`): then `levels` is empty.
public struct ClockLevels: Equatable, Sendable {
    public var problem: BlindSetupProblem?
    public var levels: [BlindLevel]

    /// The regular levels `setup` plays before overtime. A setup `BlindSetupAdvisor` rejects says why and
    /// has none; an unexpected failure to build one leaves none rather than a crash.
    public static func of(_ setup: BlindStructureInput) -> ClockLevels {
        let problem = BlindSetupAdvisor.check(
            durationMinutes: setup.targetDurationMinutes, roundLengthMinutes: setup.roundLengthMinutes,
            smallestChip: setup.smallestChip, startingChips: setup.startingStack
        )
        let levels = problem == nil ? ((try? BlindStructureCalculator.generateSchedule(setup)) ?? []) : []
        return ClockLevels(problem: problem, levels: levels)
    }
}
