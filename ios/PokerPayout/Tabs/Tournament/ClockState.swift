import Foundation
import PokerPayoutKit

/// What the clock shows at one moment of play (Android's TimerUiState, its clock half), worked out from
/// the timeline and the play time.
struct ClockState {
    enum Tone { case normal, low, critical }

    let setup: TournamentSetup
    let timeline: ClockTimeline
    let elapsedSeconds: Int
    let settlement: Settlement
    let playersLeft: Int

    init(setup: TournamentSetup, timeline: ClockTimeline, elapsedSeconds: Int, settlement: Settlement) {
        self.setup = setup
        self.timeline = timeline
        self.elapsedSeconds = elapsedSeconds
        self.settlement = settlement
        playersLeft = settlement.players.count - settlement.standings.eliminated.count
    }

    var started: Bool { setup.clockStarted }
    var running: Bool { setup.clockRunning }
    var finished: Bool { setup.clockFinished }
    var paused: Bool { started && !running && !finished }

    var segmentIndex: Int { timeline.segmentIndexAt(elapsedSeconds) }
    var segment: ClockSegment? { timeline.segmentAt(elapsedSeconds) }
    var onBreak: Bool { segment?.isBreak == true }
    /// The level being played; on a break, the one just played.
    var level: LevelSegment? {
        guard segmentIndex >= 0 else { return nil }
        return timeline.segments[...segmentIndex].reversed().lazy.compactMap(\.asLevel).first
    }
    var nextLevel: LevelSegment? { timeline.nextLevelAfter(segmentIndex) }
    /// The break coming straight after this level, if one does.
    var upcomingBreak: BreakSegment? {
        timeline.segments.indices.contains(segmentIndex + 1) && !onBreak ? timeline.segments[segmentIndex + 1].asBreak : nil
    }
    /// The next break after the current segment, or nil when none is left.
    var nextBreak: BreakSegment? {
        timeline.segments.dropFirst(max(segmentIndex + 1, 0)).lazy.compactMap(\.asBreak).first
    }
    var overtime: Bool { !timeline.isEmpty && elapsedSeconds >= timeline.regularEndSeconds }
    var regularLevelCount: Int { timeline.levels.filter { !$0.isOvertime }.count }

    var segmentPlayed: Int { max(elapsedSeconds - (segment?.startSeconds ?? 0), 0) }
    var segmentRemaining: Int { max((segment?.endSeconds ?? 0) - elapsedSeconds, 0) }
    var segmentProgress: Double {
        guard let segment, segment.durationSeconds > 0 else { return 0 }
        return min(Double(segmentPlayed) / Double(segment.durationSeconds), 1)
    }

    /// Gold in the last quarter, red in the last tenth.
    var tone: Tone {
        guard let segment, started, !finished, segment.durationSeconds > 0 else { return .normal }
        let left = Double(segmentRemaining) / Double(segment.durationSeconds)
        return left <= 0.10 ? .critical : left <= 0.25 ? .low : .normal
    }

    var canGoBack: Bool { segmentIndex > 0 }
    var canGoForward: Bool { segmentIndex + 1 < timeline.segments.count }

    /// The top bar's subtitle: "Level 6 of 9 · running", "Break 2 · 7 of 9 left", "Finished".
    var subtitle: String {
        if finished { return "Finished" }
        let number = level?.level.level ?? 1
        if let item = segment?.asBreak { return "Break \(item.number) · \(playersLeft) of \(settlement.players.count) left" }
        if overtime { return "Level \(number) · overtime" }
        if !started { return "Starting · Level \(number)" }
        return "Level \(number) of \(regularLevelCount) · \(running ? "running" : "paused")"
    }

    /// The eyebrow over the hero: "LEVEL 6 · TIME LEFT", "BREAK · BACK AT LEVEL 9", "FINISHED".
    var eyebrow: String {
        let number = level?.level.level ?? 1
        if finished { return "Finished" }
        if onBreak { return "Break · back at Level \(nextLevel?.level.level ?? number)" }
        if !started { return "Level \(number) · ready" }
        if level?.isOvertime == true { return "Level \(number) · overtime" }
        return "Level \(number) · time left"
    }

    /// The hero: the time left in the level or break, "12:41".
    var heroTime: String { ClockText.clock(finished ? 0 : segmentRemaining) }

    /// Every stack in play (each player's, each rebuy's and add-on's), over the players left.
    func averageStack(rebuys: Int, addOns: Int) -> Int {
        let stacks = Int64(settlement.players.count + rebuys + addOns)
        let chips = stacks * Int64(setup.clockInput.startingStack)
        return playersLeft > 0 ? Int(chips / Int64(playersLeft)) : 0
    }

    /// "Break after Level 4 · in 32:41", "Tournament ends about 11:10 · 1:52:19", or overtime.
    func infoLines(now: Date) -> [(icon: String, label: String, value: String, danger: Bool)] {
        var lines: [(String, String, String, Bool)] = []
        if let item = nextBreak {
            lines.append(("cup.and.saucer", "Break after Level \(item.afterLevel)", "in \(ClockText.clock(item.startSeconds - elapsedSeconds))", false))
        }
        let remaining = timeline.regularEndSeconds - elapsedSeconds
        if finished {
            lines.append(("timer", "Tournament finished", "", false))
        } else if remaining < 0 {
            lines.append(("timer", "Overtime", "+\(ClockText.clock(-remaining))", true))
        } else {
            let ends = now.addingTimeInterval(TimeInterval(remaining))
            lines.append(("timer", "Tournament ends about \(ends.formatted(date: .omitted, time: .shortened))", ClockText.clock(remaining), false))
        }
        if setup.rebuyCents > 0 {
            let window = PurchaseWindow.rebuys(cutoffLevel: setup.rebuyUntilLevel, clock: status)
            switch window {
            case let .closedAfterLevel(level): lines.append(("lock", "Rebuys closed after Level \(level)", "", false))
            case let .openUntilLevel(level): lines.append(("arrow.triangle.2.circlepath", "Rebuys open until Level \(level)", "", false))
            default: lines.append(("arrow.triangle.2.circlepath", "Rebuys open all game", "", false))
            }
        }
        return lines.map { (icon: $0.0, label: $0.1, value: $0.2, danger: $0.3) }
    }

    /// The clock as the Bank's purchase windows see it.
    var status: ClockStatus {
        ClockStatus(
            started: started, level: level?.level.level ?? 1, onBreak: onBreak,
            breakAfterLevels: timeline.segments.compactMap(\.asBreak).map(\.afterLevel), finished: finished
        )
    }
}

/// The clock's words for times and chips.
enum ClockText {
    /// "12:41", "1:05:09".
    static func clock(_ seconds: Int) -> String {
        let seconds = max(seconds, 0)
        let hours = seconds / 3_600
        let minutes = seconds % 3_600 / 60
        return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, seconds % 60) : String(format: "%d:%02d", minutes, seconds % 60)
    }

    /// "the 25s, 100s and 500s".
    static func chipList(_ chips: [Int]) -> String {
        let names = chips.map { "\(SetupText.chips($0))s" }
        return names.count <= 1 ? (names.first ?? "") : names.dropLast().joined(separator: ", ") + " and \(names.last!)"
    }

    /// "light blue", "green".
    static func colourWord(_ colour: ChipColour) -> String { colour == .lightBlue ? "light blue" : colour.rawValue }

    /// "green 25s", "black 100": by the colour players know the chip by, in your set when you have one
    /// ("white 25s" where your 25s are white), else the standard chip's.
    static func chipPhrase(_ value: Int, plural: Bool, chipSet: ChipSetChips? = nil) -> String {
        let colour = (chipSet?.colourOf(value) ?? ChipColour.forStandardValue(value)).map(colourWord)
        let amount = SetupText.chips(value)
        switch (colour, plural) {
        case let (colour?, true): return "\(colour) \(amount)s"
        case let (colour?, false): return "\(colour) \(amount)"
        case (nil, true): return "\(amount)s"
        case (nil, false): return amount
        }
    }
}
