// Ports tournament-feature's domain/presets/TournamentPreset.kt and Starter.kt.
import Foundation

/// A saved setup with its name, so last month's game is one tap away. `id` is stable while the preset
/// exists; `lastUsedMillis` is when it was last saved or loaded (wall clock).
public struct TournamentPreset: Equatable, Sendable {
    public var id: Int64
    public var name: String
    public var lastUsedMillis: Int64
    public var setup: PresetSetup

    public init(id: Int64, name: String, lastUsedMillis: Int64, setup: PresetSetup) {
        self.id = id
        self.name = name
        self.lastUsedMillis = lastUsedMillis
        self.setup = setup
    }

    public static let maxNameLength = 40

    /// A name as it is saved: trimmed, runs of spaces made one, at most `maxNameLength` letters.
    public static func cleanName(_ name: String) -> String {
        let collapsed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        return String(collapsed.prefix(maxNameLength)).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// What a preset holds: the money, the blinds, the payout structure and, when chosen, the chip set.
/// Never the players, the Bank's purchases or the clock's progress. `rebuyUntilLevel` and
/// `lateEntryUntilLevel` are the last levels for rebuys and late entries; 0 = no cutoff.
public struct PresetSetup: Equatable, Sendable {
    public var money: MoneySettings
    public var rebuyUntilLevel: Int
    public var blinds: PresetBlinds
    public var payouts: PresetPayouts
    public var chipSet: ChipSetSettings?
    public var lateEntryUntilLevel: Int

    public init(
        money: MoneySettings, rebuyUntilLevel: Int, blinds: PresetBlinds, payouts: PresetPayouts,
        chipSet: ChipSetSettings? = nil, lateEntryUntilLevel: Int = 0
    ) {
        self.money = money
        self.rebuyUntilLevel = rebuyUntilLevel
        self.blinds = blinds
        self.payouts = payouts
        self.chipSet = chipSet
        self.lateEntryUntilLevel = lateEntryUntilLevel
    }

    /// This setup as loading it leaves it tonight: the payouts for `players`, the smallest chip on a real
    /// chip, and a rebuy or add-on the preset turns off kept at its current amount while the Bank holds
    /// purchases of it (`keepRebuyCents`, `keepAddOnCents`). With mystery envelopes already drawn, the
    /// bounty that dealt them stays as it is (`keepBountyCents`).
    public func resolved(players: Int, keepRebuyCents: Int64?, keepAddOnCents: Int64?, keepBountyCents: Int64? = nil) -> PresetSetup {
        var copy = self
        copy.money.bountyCents = keepBountyCents ?? money.bountyCents
        copy.money.rebuyCents = money.rebuyCents > 0 ? money.rebuyCents : (keepRebuyCents ?? 0)
        copy.money.addOnCents = money.addOnCents > 0 ? money.addOnCents : (keepAddOnCents ?? 0)
        copy.blinds.smallestChip = SmallestChipChoices.normalize(blinds.smallestChip)
        copy.payouts = PresetPayouts.of(payouts.settingsFor(players), players: players)
        return copy
    }

    /// A new or reset tournament's setup for `players`, with `chipSet` (or none).
    public static func defaults(players: Int, chipSet: ChipSetSettings?) -> PresetSetup {
        PresetSetup(
            money: .default,
            rebuyUntilLevel: 0,
            blinds: .default,
            payouts: .of(
                PayoutSettings(weights: PayoutPreset.default.weightsFor(PayoutPlaces.recommended(players)), preset: .default, rounding: .default),
                players: players
            ),
            chipSet: chipSet
        )
    }
}

/// The blind setup. `breakEveryLevels` 0 = no breaks; `anteFromLevel` 0 = no ante.
public struct PresetBlinds: Equatable, Sendable {
    public var durationMinutes: Int
    public var roundLengthMinutes: Int
    public var smallestChip: Int
    public var startingChips: Int
    public var breakEveryLevels: Int
    public var breakLengthMinutes: Int
    public var breakNote: String
    public var anteFromLevel: Int

    public init(
        durationMinutes: Int, roundLengthMinutes: Int, smallestChip: Int, startingChips: Int,
        breakEveryLevels: Int, breakLengthMinutes: Int, breakNote: String, anteFromLevel: Int
    ) {
        self.durationMinutes = durationMinutes
        self.roundLengthMinutes = roundLengthMinutes
        self.smallestChip = smallestChip
        self.startingChips = startingChips
        self.breakEveryLevels = breakEveryLevels
        self.breakLengthMinutes = breakLengthMinutes
        self.breakNote = breakNote
        self.anteFromLevel = anteFromLevel
    }

    public static let `default` = PresetBlinds(
        durationMinutes: TournamentDefaults.durationMinutes,
        roundLengthMinutes: TournamentDefaults.roundLengthMinutes,
        smallestChip: TournamentDefaults.smallestChip,
        startingChips: TournamentDefaults.startingChips,
        breakEveryLevels: TournamentDefaults.breakEveryLevels,
        breakLengthMinutes: TournamentDefaults.breakLengthMinutes,
        breakNote: "",
        anteFromLevel: 0
    )
}

/// The payout structure. `followsPlayers`: the preset at the places recommended for the players it was
/// saved with, so loaded for 12 players it pays the places recommended for 12.
public struct PresetPayouts: Equatable, Sendable {
    public var weights: [Int]
    public var preset: PayoutPreset?
    public var rounding: PayoutRounding
    public var followsPlayers: Bool

    public init(weights: [Int], preset: PayoutPreset?, rounding: PayoutRounding, followsPlayers: Bool) {
        self.weights = weights
        self.preset = preset
        self.rounding = rounding
        self.followsPlayers = followsPlayers
    }

    /// The structure for `players`: following the count, or as saved, never more places than players.
    public func settingsFor(_ players: Int) -> PayoutSettings {
        let saved = PayoutSettings(weights: weights, preset: preset, rounding: rounding)
        let places = followsPlayers && preset != nil
            ? PayoutPlaces.recommended(players)
            : min(weights.count, PayoutPlaces.maxFor(players))
        return places == weights.count ? saved : saved.withPlaces(places)
    }

    /// `settings` as a preset saves them, for `players`.
    public static func of(_ settings: PayoutSettings, players: Int) -> PresetPayouts {
        PresetPayouts(
            weights: settings.weights,
            preset: settings.preset,
            rounding: settings.rounding,
            followsPlayers: settings.preset?.weightsFor(PayoutPlaces.recommended(players)) == settings.weights
        )
    }
}

/// What a `Starter` is made of, whatever the chips. `stackInChips` is the starting stack in smallest
/// chips; `breakEveryLevels` 0 = no breaks; `anteFromLevel` 0 = no ante.
public struct StarterNight: Equatable, Sendable {
    public var hours: Int
    public var levelMinutes: Int
    public var stackInChips: Int
    public var buyInCents: Int64
    public var bountyCents: Int64 = 0
    public var breakEveryLevels: Int = 0
    public var anteFromLevel: Int = 0
}

/// The starter nights that come with the app, so a first-time host has a sensible night in one tap.
/// Read-only: a copy saved among the host's own presets is what gets changed. A starter holds its stack
/// as a number of smallest chips, so it fits the chips the host plays with.
public enum Starter: String, CaseIterable, Sendable {
    /// Two hours of 10-minute levels: 12 levels, the blinds about 1.5x a level.
    case turbo = "TURBO"
    /// Three hours of 20-minute levels with two breaks: the app's own default night, named.
    case classic = "CLASSIC"
    /// Four hours, twice the stack over 12 slower levels, and a big-blind ante from level 7.
    case deepStack = "DEEP_STACK"
    /// The classic night with a bounty on every player.
    case bountyNight = "BOUNTY_NIGHT"

    /// The name the presets sheet shows, and a copy is saved under.
    public var title: String {
        switch self {
        case .turbo: "Turbo"
        case .classic: "Classic"
        case .deepStack: "Deep stack"
        case .bountyNight: "Bounty night"
        }
    }

    public var night: StarterNight {
        switch self {
        case .turbo: StarterNight(hours: 2, levelMinutes: 10, stackInChips: 100, buyInCents: 1_000)
        case .classic: StarterNight(hours: 3, levelMinutes: 20, stackInChips: 100, buyInCents: 2_000, breakEveryLevels: 4)
        case .deepStack: StarterNight(hours: 4, levelMinutes: 20, stackInChips: 200, buyInCents: 3_000, breakEveryLevels: 4, anteFromLevel: 7)
        case .bountyNight: StarterNight(hours: 3, levelMinutes: 20, stackInChips: 100, buyInCents: 2_000, bountyCents: 500, breakEveryLevels: 4)
        }
    }

    /// The blind levels this night plays before overtime.
    public var levels: Int { night.hours * 60 / night.levelMinutes }

    /// This night for a table that plays `smallestChip`, charges `foodCents` for food (the house's call)
    /// and seats `players`. No starter takes a house rake.
    public func setupFor(smallestChip: Int, foodCents: Int64, players: Int) -> PresetSetup {
        PresetSetup(
            money: MoneySettings(
                buyInCents: night.buyInCents, foodCents: foodCents, bountyCents: night.bountyCents,
                rebuyCents: 0, addOnCents: 0, rake: .none
            ),
            rebuyUntilLevel: 0,
            blinds: PresetBlinds(
                durationMinutes: night.hours * 60,
                roundLengthMinutes: night.levelMinutes,
                smallestChip: smallestChip,
                startingChips: night.stackInChips * smallestChip,
                breakEveryLevels: night.breakEveryLevels,
                breakLengthMinutes: TournamentDefaults.breakLengthMinutes,
                breakNote: "",
                anteFromLevel: night.anteFromLevel
            ),
            payouts: .of(
                PayoutSettings(weights: PayoutPreset.standard.weightsFor(PayoutPlaces.recommended(players)), preset: .standard, rounding: .default),
                players: players
            )
        )
    }
}

/// A `starter` as it would load tonight: what the presets sheet lists.
public struct StarterSetup: Equatable, Sendable {
    public var starter: Starter
    public var setup: PresetSetup
}
