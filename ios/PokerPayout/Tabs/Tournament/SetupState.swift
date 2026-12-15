import Foundation
import PokerPayoutKit

/// What the setup page shows, worked out from the saved setup (Android's TournamentConfigUiState and
/// the setup half of TimerUiState): the regular levels the blinds make, or why they can't be built, and
/// the clock's timeline with its breaks and colour-ups.
struct SetupState {
    let setup: TournamentSetup
    /// Why no ladder fits; nil when the blinds can be built.
    let problem: BlindSetupProblem?
    /// The regular levels, before overtime.
    let levels: [BlindLevel]
    let timeline: ClockTimeline
    /// Mystery bounties: the envelopes dealt before the start, biggest first.
    let envelopes: [Int64]
    let paidPlaces: Int

    /// `chipSet`: your chip set, which color-ups follow once it's set up (PP-091 #9).
    init(setup: TournamentSetup, paidPlaces: Int, chipSet: ChipSetChips?) {
        self.setup = setup
        self.paidPlaces = paidPlaces
        let input = setup.clockInput
        let clock = ClockLevels.of(input)
        problem = clock.problem
        levels = clock.levels
        timeline = ClockTimeline.build(
            regularLevels: clock.levels, roundLengthMinutes: input.roundLengthMinutes,
            breaks: setup.breaks, smallestChip: input.smallestChip, bigBlindAnteFromLevel: input.bigBlindAnteFromLevel,
            chipSet: chipSet
        )
        envelopes = MysteryBounty.envelopes(players: setup.playerCount, bountyCents: setup.bountyCents)
    }

    var playable: Bool { problem == nil && !levels.isEmpty }
    var breakCount: Int { timeline.segments.filter(\.isBreak).count }
    var money: MoneySettings { setup.money }

    /// The levels after which a chip colours up: at a break, after the level it follows; else before
    /// the level.
    var colorUpPoints: [Int] {
        var points: [Int] = []
        for segment in timeline.segments where !segment.colorUp.isEmpty {
            let point: Int? = switch segment {
            case let .breakTime(item): item.afterLevel
            case let .level(item): !item.isOvertime && item.level.level > 1 ? item.level.level - 1 : nil
            }
            if let point, !points.contains(point) { points.append(point) }
        }
        return points
    }

    /// The buy-ins less the house rake: where the prize pool starts.
    var startingPool: PoolBreakdown {
        PoolBreakdown.withRecordedPurchases(money: money, playerCount: setup.playerCount, rebuyCents: 0, addOnCents: 0)
    }
}

/// The setup page's words, from Android's setup and strip strings.
enum SetupText {
    static let separator = " · "

    static func money(_ cents: Int64) -> String { FormatUtils.formatMoney(cents) }
    static func chips(_ value: Int) -> String { value.formatted(.number.grouping(.automatic)) }
    static func plural(_ count: Int, _ one: String, _ many: String) -> String { "\(count) \(count == 1 ? one : many)" }

    /// "25 / 50".
    static func blinds(_ level: BlindLevel) -> String { "\(chips(level.smallBlind)) / \(chips(level.bigBlind))" }

    /// "3:20" for 3 hours 20 minutes.
    static func hoursMinutes(_ seconds: Int) -> String {
        let minutes = seconds / 60
        return String(format: "%d:%02d", minutes / 60, minutes % 60)
    }

    /// "20:00" for a 20-minute level.
    static func clock(minutes: Int) -> String { String(format: "%02d:00", minutes) }

    /// "9 levels · 2 breaks".
    static func levelsAndBreaks(_ state: SetupState) -> String {
        let breaks = state.breakCount > 0 ? plural(state.breakCount, "break", "breaks") : "no breaks"
        return plural(state.levels.count, "level", "levels") + separator + breaks
    }

    /// The money folded to a line: "$40 buy-in · $5 bounty · rebuy to L4 · $10 add-on · 5% house rake".
    static func moneyLine(_ setup: TournamentSetup) -> String {
        var parts = ["\(money(setup.buyInCents)) buy-in"]
        if setup.bountyCents > 0 {
            let kind = switch setup.money.bountyMode {
            case .standard: "bounty"
            case .progressive: "progressive bounty"
            case .mystery: "mystery bounty"
            }
            parts.append("\(money(setup.bountyCents)) \(kind)")
        }
        if setup.rebuyCents > 0 {
            parts.append(setup.rebuyUntilLevel > 0 ? "rebuy to L\(setup.rebuyUntilLevel)" : "\(money(setup.rebuyCents)) rebuy")
        }
        if setup.addOnCents > 0 { parts.append("\(money(setup.addOnCents)) add-on") }
        if setup.rakeBasisPoints > 0 { parts.append("\(setup.money.rake.label) house rake") }
        return parts.joined(separator: separator)
    }

    /// The blinds folded to a line: "3 h · 20-min levels · 5,000 · 25 chip · breaks every 4".
    static func blindsLine(_ setup: TournamentSetup) -> String {
        var parts = [
            "\(setup.gameDurationMinutes / 60) h", "\(setup.roundLengthMinutes)-min levels",
            chips(setup.startingChips), "\(chips(setup.smallestChip)) chip",
        ]
        if setup.breakEveryLevels > 0 && setup.breakLengthMinutes > 0 { parts.append("breaks every \(setup.breakEveryLevels)") }
        if setup.anteFromLevel > 0 { parts.append("ante from L\(setup.anteFromLevel)") }
        return parts.joined(separator: separator)
    }

    /// "Works: 9 levels, 25 / 50 to 1,000 / 2,000, 2 breaks, ends at 3:20. Color-ups after Levels 4 and 8."
    static func works(_ state: SetupState) -> String {
        guard let first = state.levels.first, let last = state.levels.last else { return "" }
        let breaks = state.breakCount > 0 ? plural(state.breakCount, "break", "breaks") : "no breaks"
        var text = "\(plural(state.levels.count, "level", "levels")), \(blinds(first)) to \(blinds(last)), \(breaks), ends at \(hoursMinutes(state.timeline.regularEndSeconds))."
        let points = state.colorUpPoints
        if !points.isEmpty {
            let list = points.count == 1 ? "\(points[0])"
                : points.dropLast().map(String.init).joined(separator: ", ") + " and \(points.last!)"
            text += points.count == 1 ? " Color-up after Level \(list)." : " Color-ups after Levels \(list)."
        }
        return text
    }

    /// What the bounty type means, in a sentence.
    static func bountyNote(_ state: SetupState) -> String {
        switch state.money.bountyMode {
        case .standard:
            "A knockout wins the whole \(money(state.setup.bountyCents)) bounty. The champion keeps their own."
        case .progressive:
            "A knockout pays half the bounty at once and adds the other half to the winner's own bounty. The champion keeps theirs."
        case .mystery:
            "Each knockout draws an envelope: \(MysteryBounty.groups(state.envelopes).map { "\($0.count) × \(money($0.cents))" }.joined(separator: separator)). The champion gets the envelopes left."
        }
    }

    /// "Standard · 3 places · rounded to $5".
    static func payouts(_ setup: TournamentSetup, places: Int) -> String {
        [setup.payoutSettings.preset?.label ?? "Custom", plural(places, "place", "places"),
         "rounded to \(setup.payoutSettings.rounding.label)"].joined(separator: separator)
    }
}

extension TournamentSetup {
    /// A new player count. A preset at the recommended number of places follows it, until the host picks
    /// another number of places or edits the weights (Android's TournamentPreferences.setPlayerCount).
    mutating func setPlayerCount(_ count: Int) {
        let old = playerCount
        playerCount = count
        let settings = payoutSettings
        if let preset = settings.preset, settings.weights == preset.weightsFor(PayoutPlaces.recommended(old)) {
            payoutSettings = settings.withPlaces(PayoutPlaces.recommended(count))
        }
    }

    /// The players stepper's range.
    static let playerRange = 3...30
}
