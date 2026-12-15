// Ports core/domain/model/PurchaseWindow.kt and ClockStatus from core/domain/model/ClockStatus.kt.

/// The clock as the Bank sees it.
public struct ClockStatus: Equatable, Sendable {
    /// False until the clock is first started (and again after a reset).
    public var started: Bool
    /// The level being played, 1-based; during a break, the level just played.
    public var level: Int
    public var onBreak: Bool
    /// The level each break follows, in order: break 1 comes after `breakAfterLevels[0]`.
    public var breakAfterLevels: [Int]
    /// The clock ran past its last level.
    public var finished: Bool

    public init(started: Bool = false, level: Int = 1, onBreak: Bool = false, breakAfterLevels: [Int] = [], finished: Bool = false) {
        self.started = started
        self.level = level
        self.onBreak = onBreak
        self.breakAfterLevels = breakAfterLevels
        self.finished = finished
    }

    public static let notStarted = ClockStatus()
}

/// Whether rebuys (or add-ons) can still be bought, and until when (PP-030).
///
/// The cutoff is "rebuys until level N" (0 for none):
/// - **Rebuys** are open through the end of level N and close when it ends, which is when the break
///   after it starts, if there is one.
/// - **Add-ons** stay open until the end of the first break after the cutoff: the break that follows
///   level N or a later level, where hosts sell them. With no such break they close with the rebuys.
///
/// Before the clock starts everything is open; a finished clock closes both.
public enum PurchaseWindow: Equatable, Sendable {
    /// No cutoff is set: open all night.
    case noCutoff
    /// Open through the end of `level`.
    case openUntilLevel(Int)
    /// Open until break `number` ends; it follows level `afterLevel`.
    case openUntilBreak(number: Int, afterLevel: Int)
    /// Closed when `level` ended.
    case closedAfterLevel(Int)
    /// Closed when break `number` ended.
    case closedAfterBreak(number: Int)

    public var isOpen: Bool {
        switch self {
        case .noCutoff, .openUntilLevel, .openUntilBreak: true
        case .closedAfterLevel, .closedAfterBreak: false
        }
    }

    /// The rebuy window for a cutoff of `cutoffLevel` (0 = none) with the clock at `clock`.
    public static func rebuys(cutoffLevel: Int, clock: ClockStatus) -> PurchaseWindow {
        if cutoffLevel <= 0 { return .noCutoff }
        let ended = clock.started
            && (clock.finished || clock.level > cutoffLevel || (clock.level == cutoffLevel && clock.onBreak))
        return ended ? .closedAfterLevel(cutoffLevel) : .openUntilLevel(cutoffLevel)
    }

    /// Late entries and re-entries (PP-116), for "late entry until level `cutoffLevel`" (0 for none): open
    /// through the end of that level, as rebuys are, and closed when it ends.
    public static func lateEntries(cutoffLevel: Int, clock: ClockStatus) -> PurchaseWindow {
        rebuys(cutoffLevel: cutoffLevel, clock: clock)
    }

    /// The add-on window: rebuys' cutoff, stretched to the end of the first break after it.
    public static func addOns(cutoffLevel: Int, clock: ClockStatus) -> PurchaseWindow {
        guard cutoffLevel > 0, let breakIndex = clock.breakAfterLevels.firstIndex(where: { $0 >= cutoffLevel }) else {
            return rebuys(cutoffLevel: cutoffLevel, clock: clock)
        }
        let afterLevel = clock.breakAfterLevels[breakIndex]
        let number = breakIndex + 1
        // The break after level B is played while the clock still shows level B.
        let ended = clock.started && (clock.finished || clock.level > afterLevel)
        return ended ? .closedAfterBreak(number: number) : .openUntilBreak(number: number, afterLevel: afterLevel)
    }
}
