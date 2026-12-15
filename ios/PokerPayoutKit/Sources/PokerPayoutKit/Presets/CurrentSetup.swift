// Ports tournament-feature's domain/presets/CurrentSetup.kt. Android reads TournamentPreferences,
// TimerPreferences, ChipCalculatorPreferences and BankPreferences; here those are one `SetupStore`, which
// the app backs with its saved state in phase 4 (the Bank's counts arrive with phase 3).

/// The saved settings a preset reads and writes, plus what it must know about the clock and the Bank.
public protocol SetupStore: AnyObject {
    /// The clock has started at least once since the last reset.
    var clockStarted: Bool { get }
    var playerCount: Int { get }
    /// Every money field, the bounty type included. `CurrentSetup` writes back the bounty type it read.
    var money: MoneySettings { get set }
    var rebuyUntilLevel: Int { get set }
    var lateEntryUntilLevel: Int { get set }
    var payoutSettings: PayoutSettings { get set }
    var gameDurationHours: Int { get set }
    var gameDurationMinutes: Int { get set }
    var roundLengthMinutes: Int { get set }
    var smallestChip: Int { get set }
    var startingChips: Int { get set }
    var breakEveryLevels: Int { get set }
    var breakLengthMinutes: Int { get set }
    var breakMessage: String { get set }
    var bigBlindAnteFromLevel: Int { get set }
    /// The blinds frozen when the clock first started.
    var roundLengthAtStart: Int { get }
    var smallestChipAtStart: Int { get }
    var startingChipsAtStart: Int { get }
    /// The chip set from Tools.
    var chipSet: ChipSetSettings { get set }
    var totalRebuyCount: Int { get }
    var totalAddOnCount: Int { get }
    /// A mystery envelope has been drawn among `players`.
    func hasBountyDraws(players: Int) -> Bool
    /// Tells the screens that keep their own copy of the setup to read it again.
    func setupReplaced()
}

/// The Tournament setup as a preset sees it (PP-032): `capture` reads what a preset holds from the
/// saved settings, `apply` writes a preset back over them. Nothing else is touched: not the player
/// count, the Bank (names, buy-ins, purchases, knockouts) or the clock.
///
/// Loading is allowed only before the clock first starts (`canLoad`): a preset would replace the blinds
/// of a game under way. A reset (New tournament…) makes it possible again.
public final class CurrentSetup {
    private let store: SetupStore

    public init(store: SetupStore) { self.store = store }

    public var canLoad: Bool { !store.clockStarted }

    /// Every `Starter`, fitted to tonight, in the order the presets sheet lists them.
    public func starters() -> [StarterSetup] { Starter.allCases.map { StarterSetup(starter: $0, setup: starter($0)) } }

    /// What a preset saved now would hold, with the chip set if `includeChipSet`. Once the clock has
    /// started, the blinds are the ones it runs (frozen at the start, or changed through "Unlock to edit").
    public func capture(includeChipSet: Bool) -> PresetSetup {
        let started = store.clockStarted
        return PresetSetup(
            money: store.money,
            rebuyUntilLevel: store.rebuyUntilLevel,
            blinds: PresetBlinds(
                durationMinutes: store.gameDurationMinutes,
                roundLengthMinutes: started ? store.roundLengthAtStart : store.roundLengthMinutes,
                smallestChip: SmallestChipChoices.normalize(started ? store.smallestChipAtStart : store.smallestChip),
                startingChips: started ? store.startingChipsAtStart : store.startingChips,
                breakEveryLevels: store.breakEveryLevels,
                breakLengthMinutes: store.breakLengthMinutes,
                breakNote: store.breakMessage,
                anteFromLevel: store.bigBlindAnteFromLevel
            ),
            payouts: .of(store.payoutSettings, players: store.playerCount),
            chipSet: includeChipSet ? store.chipSet : nil,
            lateEntryUntilLevel: store.lateEntryUntilLevel
        )
    }

    /// `starter` fitted to tonight (PP-113): the smallest chip in setup now (the one the clock plays, once
    /// it has started), the food the host charges, and tonight's players.
    public func starter(_ starter: Starter) -> PresetSetup {
        let now = capture(includeChipSet: false)
        return starter.setupFor(smallestChip: now.blinds.smallestChip, foodCents: now.money.foodCents, players: store.playerCount)
    }

    /// True when loading `setup` would replace something the host chose: the setup now is neither a new
    /// tournament's nor already what `setup` would make it. Loading then asks first.
    public func wouldOverwrite(_ setup: PresetSetup) -> Bool {
        let withChips = setup.chipSet != nil
        let now = capture(includeChipSet: withChips)
        let fresh = PresetSetup.defaults(players: store.playerCount, chipSet: withChips ? ChipSetSettings() : nil)
        return now != resolve(setup) && now != fresh
    }

    /// True when the setup now is what loading `setup` would make it, its chip set aside: tonight was
    /// played with that preset (History names a saved night after it, PP-037).
    public func matches(_ setup: PresetSetup) -> Bool {
        var withoutChips = setup
        withoutChips.chipSet = nil
        return capture(includeChipSet: false) == resolve(withoutChips)
    }

    /// Writes `setup` over the Tournament setup (and the chip set, if it holds one), resolved for tonight,
    /// then tells the screens that keep their own copy to read it again. Refused, with nothing written,
    /// once the clock has started; returns whether it was written.
    @discardableResult
    public func apply(_ setup: PresetSetup) -> Bool {
        guard canLoad else { return false }
        let target = resolve(setup)
        let blinds = target.blinds
        var money = target.money
        money.bountyMode = store.money.bountyMode // a preset never changes the bounty type
        store.money = money
        store.rebuyUntilLevel = target.rebuyUntilLevel
        store.lateEntryUntilLevel = target.lateEntryUntilLevel
        store.payoutSettings = target.payouts.settingsFor(store.playerCount)
        store.gameDurationHours = blinds.durationMinutes / 60
        store.roundLengthMinutes = blinds.roundLengthMinutes
        store.smallestChip = blinds.smallestChip
        store.startingChips = blinds.startingChips
        store.gameDurationMinutes = blinds.durationMinutes
        store.breakEveryLevels = blinds.breakEveryLevels
        store.breakLengthMinutes = blinds.breakLengthMinutes
        store.breakMessage = blinds.breakNote
        store.bigBlindAnteFromLevel = blinds.anteFromLevel
        if let chipSet = target.chipSet { store.chipSet = chipSet }
        store.setupReplaced()
        return true
    }

    /// `setup` for tonight's players, keeping a rebuy or add-on amount the Bank has purchases at, and a
    /// mystery bounty whose envelopes have started to be drawn (PP-035).
    private func resolve(_ setup: PresetSetup) -> PresetSetup {
        let now = store.money
        let players = store.playerCount
        let envelopesDrawn = now.bountyMode == .mystery && store.hasBountyDraws(players: players)
        return setup.resolved(
            players: players,
            keepRebuyCents: store.totalRebuyCount > 0 ? now.rebuyCents : nil,
            keepAddOnCents: store.totalAddOnCount > 0 ? now.addOnCents : nil,
            keepBountyCents: envelopesDrawn ? now.bountyCents : nil
        )
    }
}
