// Ports tournament-feature's domain/presets/CurrentSetupTest.kt. Android runs it against the real
// preferences; here `MemorySetupStore` stands in for the app's saved state, with a reset that puts back a
// new tournament's settings. The Bank's records (names, buy-ins, knockouts) aren't in the Kit yet, so
// "loading leaves the Bank alone" checks the counts `CurrentSetup` reads.
import Testing
@testable import PokerPayoutKit

/// The app's saved setup, in memory: a new tournament's settings until changed.
final class MemorySetupStore: SetupStore {
    var clockStarted = false
    var playerCount = 9
    var money = MoneySettings.default
    var rebuyUntilLevel = 0
    var lateEntryUntilLevel = 0
    var payoutSettings = MemorySetupStore.defaultPayouts(9)
    var gameDurationHours = TournamentDefaults.gameDurationHours
    var gameDurationMinutes = TournamentDefaults.durationMinutes
    var roundLengthMinutes = TournamentDefaults.roundLengthMinutes
    var smallestChip = TournamentDefaults.smallestChip
    var startingChips = TournamentDefaults.startingChips
    var breakEveryLevels = TournamentDefaults.breakEveryLevels
    var breakLengthMinutes = TournamentDefaults.breakLengthMinutes
    var breakMessage = ""
    var bigBlindAnteFromLevel = 0
    var roundLengthAtStart = TournamentDefaults.roundLengthMinutes
    var smallestChipAtStart = TournamentDefaults.smallestChip
    var startingChipsAtStart = TournamentDefaults.startingChips
    var chipSet = ChipSetSettings()
    var totalRebuyCount = 0
    var totalAddOnCount = 0
    var bountyDraws = false
    var setupRevision = 0

    func hasBountyDraws(players: Int) -> Bool { bountyDraws }
    func setupReplaced() { setupRevision += 1 }

    static func defaultPayouts(_ players: Int) -> PayoutSettings {
        PayoutSettings(weights: PayoutPreset.default.weightsFor(PayoutPlaces.recommended(players)), preset: .default, rounding: .default)
    }

    /// Back to a new tournament (a reset), keeping the players and the Bank's counts.
    func reset() {
        clockStarted = false
        money = .default
        rebuyUntilLevel = 0
        lateEntryUntilLevel = 0
        payoutSettings = Self.defaultPayouts(playerCount)
        gameDurationHours = TournamentDefaults.gameDurationHours
        gameDurationMinutes = TournamentDefaults.durationMinutes
        roundLengthMinutes = TournamentDefaults.roundLengthMinutes
        smallestChip = TournamentDefaults.smallestChip
        startingChips = TournamentDefaults.startingChips
        breakEveryLevels = TournamentDefaults.breakEveryLevels
        breakLengthMinutes = TournamentDefaults.breakLengthMinutes
        breakMessage = ""
        bigBlindAnteFromLevel = 0
        chipSet = ChipSetSettings()
    }
}

@Suite struct CurrentSetupTests {
    let store = MemorySetupStore()
    var current: CurrentSetup { CurrentSetup(store: store) }

    let ownSet = ChipSetSettings(
        inventory: .of([
            InventoryChip(colour: .white, value: 25, count: 200),
            InventoryChip(colour: .red, value: 100, count: 200),
            InventoryChip(colour: .green, value: 500, count: 100),
        ]),
        inventoryReviewed: true, stackOverride: 8_000, shape: .bellCurve, maxColours: 4, reserveOverride: 3
    )

    /// A night with every field a preset holds off its default.
    func setUpFridayNight() {
        store.money = MoneySettings(buyInCents: 4_050, foodCents: 550, bountyCents: 500, rebuyCents: 3_500, addOnCents: 1_000, rake: .of(500))
        store.rebuyUntilLevel = 4
        store.lateEntryUntilLevel = 3
        store.payoutSettings = topHeavyFour(.fiveDollars)
        store.gameDurationHours = 4
        store.gameDurationMinutes = 240
        store.roundLengthMinutes = 15
        store.smallestChip = 25
        store.startingChips = 10_000
        store.breakEveryLevels = 3
        store.breakLengthMinutes = 12
        store.breakMessage = "Last rebuy"
        store.bigBlindAnteFromLevel = 6
        store.chipSet = ownSet
    }

    func topHeavyFour(_ rounding: PayoutRounding) -> PayoutSettings {
        PayoutSettings(weights: PayoutPreset.topHeavy.weightsFor(4), preset: .topHeavy, rounding: rounding)
    }

    func savedAndRead(_ setup: PresetSetup) -> PresetSetup {
        PresetCodec.decode(PresetCodec.encode(TournamentPreset(id: 1, name: "Friday", lastUsedMillis: 0, setup: setup)))!.setup
    }

    @Test func aSetupSavedAndLoadedBackRestoresEveryFieldExactly() {
        setUpFridayNight()
        let saved = current.capture(includeChipSet: true)
        let stored = savedAndRead(saved)
        store.reset()
        #expect(current.capture(includeChipSet: true) != saved)

        #expect(current.apply(stored))

        #expect(current.capture(includeChipSet: true) == saved)
        #expect(store.money == MoneySettings(buyInCents: 4_050, foodCents: 550, bountyCents: 500, rebuyCents: 3_500, addOnCents: 1_000, rake: .of(500)))
        #expect(store.rebuyUntilLevel == 4)
        #expect(store.lateEntryUntilLevel == 3, "the late entry cutoff (PP-116)")
        #expect(store.payoutSettings == topHeavyFour(.fiveDollars))
        #expect([store.gameDurationHours, store.roundLengthMinutes, store.smallestChip, store.startingChips] == [4, 15, 25, 10_000])
        #expect([store.gameDurationMinutes, store.breakEveryLevels, store.breakLengthMinutes, store.bigBlindAnteFromLevel] == [240, 3, 12, 6])
        #expect(store.breakMessage == "Last rebuy")
        #expect(store.chipSet == ownSet)
    }

    @Test func loadingLeavesThePlayersTheBankAndTheClockAsTheyAre() {
        store.totalRebuyCount = 2
        setUpFridayNight()
        let saved = savedAndRead(current.capture(includeChipSet: false))
        store.reset()

        #expect(current.apply(saved))

        #expect(store.playerCount == 9)
        #expect(store.totalRebuyCount == 2)
        #expect(!store.clockStarted)
    }

    @Test func onceTheClockHasStartedAPresetIsntLoadedAndNothingChanges() {
        setUpFridayNight()
        let friday = savedAndRead(current.capture(includeChipSet: true))
        store.reset()
        store.clockStarted = true
        let before = current.capture(includeChipSet: true)
        let revision = store.setupRevision

        #expect(!current.canLoad)
        #expect(!current.apply(friday))

        #expect(current.capture(includeChipSet: true) == before)
        #expect(store.setupRevision == revision)
    }

    @Test func loadingTellsTheScreensWithTheirOwnCopyToReadTheSetupAgain() {
        let revision = store.setupRevision
        #expect(current.apply(current.capture(includeChipSet: false)))
        #expect(store.setupRevision == revision + 1)
    }

    @Test func payoutsAtTheRecommendedPlacesFollowTonightsPlayerCountOthersKeepTheirs() {
        // 9 players: Standard at the recommended 3 places follows the count
        let standard = savedAndRead(current.capture(includeChipSet: false))
        #expect(standard.payouts.followsPlayers)
        store.payoutSettings = topHeavyFour(.default)
        let topHeavy = savedAndRead(current.capture(includeChipSet: false))
        #expect(!topHeavy.payouts.followsPlayers)

        store.playerCount = 13
        current.apply(standard)
        #expect(store.payoutSettings.weights == PayoutPreset.standard.weightsFor(4)) // a third of 13
        current.apply(topHeavy)
        #expect(store.payoutSettings.weights == PayoutPreset.topHeavy.weightsFor(4))

        // Never more places than players
        store.playerCount = 3
        current.apply(topHeavy)
        #expect(store.payoutSettings.weights == PayoutPreset.topHeavy.weightsFor(3))
    }

    /// PP-035: mystery envelopes are dealt from the bounty, so once one is drawn a preset leaves the
    /// bounty alone and loads the rest. With none drawn, or another bounty type, it loads as usual.
    @Test func aMysteryBountyWithEnvelopesDrawnKeepsItsAmountWhenAPresetLoads() {
        store.money.buyInCents = 4_000
        store.money.bountyCents = 1_000
        let tenDollarBounty = savedAndRead(current.capture(includeChipSet: false))
        store.money.buyInCents = 2_000
        store.money.bountyCents = 500
        store.money.bountyMode = .mystery
        store.bountyDraws = true

        #expect(current.apply(tenDollarBounty))
        #expect(store.money.bountyCents == 500, "kept: envelopes are drawn")
        #expect(store.money.buyInCents == 4_000, "the rest loads")
        #expect(store.money.bountyMode == .mystery)

        // The draw undone: the preset's bounty loads
        store.bountyDraws = false
        current.apply(tenDollarBounty)
        #expect(store.money.bountyCents == 1_000)

        // A standard bounty has no envelopes to keep
        store.money.bountyCents = 500
        store.money.bountyMode = .standard
        store.bountyDraws = true
        current.apply(tenDollarBounty)
        #expect(store.money.bountyCents == 1_000)
    }

    @Test func aRebuyThePresetTurnsOffKeepsItsAmountWhileTheBankHasRebuysAtIt() {
        let noRebuys = savedAndRead(current.capture(includeChipSet: false))
        store.money.rebuyCents = 4_000
        store.totalRebuyCount = 1

        current.apply(noRebuys)
        #expect(store.money.rebuyCents == 4_000, "kept: a rebuy is recorded")

        store.totalRebuyCount = 0
        current.apply(noRebuys)
        #expect(store.money.rebuyCents == 0, "off: none recorded")
    }

    @Test func aPresetWithoutTheChipSetLeavesTheChipSetAlone() {
        let withoutChips = savedAndRead(current.capture(includeChipSet: false))
        store.chipSet = ownSet
        current.apply(withoutChips)
        #expect(store.chipSet == ownSet)
    }

    @Test func loadingAsksFirstOnlyWhenItWouldReplaceWhatTheHostChose() {
        setUpFridayNight()
        let friday = savedAndRead(current.capture(includeChipSet: true))
        store.reset()
        #expect(!current.wouldOverwrite(friday), "a new tournament's setup has nothing to lose")

        store.money.buyInCents = 3_000
        #expect(current.wouldOverwrite(friday), "a buy-in the host typed")

        current.apply(friday)
        #expect(!current.wouldOverwrite(friday), "already what the preset makes it")
    }

    /// PP-145: a preset brings its house rake back; a starter takes none, so loading one over a raked
    /// setup asks first (the rake is something the host chose) and leaves 0%.
    @Test func aPresetBringsItsRakeBackAndAStarterLoadsAt0Percent() {
        store.money.rake = .of(750)
        let raked = savedAndRead(current.capture(includeChipSet: false))
        #expect(raked.money.rake == .of(750))

        let classic = current.starter(.classic)
        #expect(classic.money.rake == .none)
        #expect(current.wouldOverwrite(classic), "a rake is the host's choice")
        #expect(current.apply(classic))
        #expect(store.money.rake == .none)

        #expect(current.apply(raked))
        #expect(store.money.rake == .of(750))
        #expect(current.matches(raked))
    }

    @Test func midGameAPresetSavesTheBlindsTheClockIsRunning() {
        store.roundLengthMinutes = 20
        store.startingChips = 5_000
        store.clockStarted = true
        store.roundLengthAtStart = 15
        store.startingChipsAtStart = 10_000
        store.smallestChipAtStart = 25

        let blinds = current.capture(includeChipSet: false).blinds
        #expect([blinds.roundLengthMinutes, blinds.startingChips, blinds.smallestChip] == [15, 10_000, 25])
    }

    @Test func everyStarterIsListedFittedToTonight() {
        store.smallestChip = 25
        store.money.foodCents = 300
        let starters = current.starters()
        #expect(starters.map(\.starter) == Starter.allCases)
        #expect(starters.allSatisfy { $0.setup.blinds.smallestChip == 25 && $0.setup.money.foodCents == 300 })
    }
}
