// Ports tournament-feature's domain/presets/PresetCodecTest.kt and StarterTest.kt.
import Foundation
import Testing
@testable import PokerPayoutKit

/// A preset as saved text: every field comes back exactly, and anything that isn't a readable format-1
/// preset is skipped, never thrown.
@Suite struct PresetCodecTests {
    /// Every field off its default, with text that needs escaping.
    static let everyField = TournamentPreset(
        id: 7,
        name: "Friday \"deep\" stack",
        lastUsedMillis: 1_791_236_820_000,
        setup: PresetSetup(
            money: MoneySettings(buyInCents: 4_050, foodCents: 550, bountyCents: 500, rebuyCents: 3_500, addOnCents: 1_000, rake: .of(250)),
            rebuyUntilLevel: 4,
            blinds: PresetBlinds(
                durationMinutes: 240, roundLengthMinutes: 15, smallestChip: 25, startingChips: 10_000,
                breakEveryLevels: 3, breakLengthMinutes: 12, breakNote: "Last rebuy,\nthen add-ons", anteFromLevel: 6
            ),
            payouts: PresetPayouts(weights: [55, 25, 13, 7], preset: .topHeavy, rounding: .fiveDollars, followsPlayers: false),
            chipSet: ChipSetSettings(
                inventory: .of([
                    InventoryChip(colour: .white, value: 25, count: 200),
                    InventoryChip(colour: .red, value: 100, count: 175),
                    InventoryChip(colour: .green, value: 500, count: 100),
                ]),
                inventoryReviewed: true, stackOverride: 8_000, shape: .bellCurve, maxColours: 4, reserveOverride: 3
            ),
            lateEntryUntilLevel: 5
        )
    )

    private func roundTrip(_ preset: TournamentPreset) -> TournamentPreset? { PresetCodec.decode(PresetCodec.encode(preset)) }

    /// `everyField` as saved, changed by `change`.
    private func mutated(_ change: (inout [String: Any]) -> Void) -> String {
        var json = try! JSONSerialization.jsonObject(with: Data(PresetCodec.encode(Self.everyField).utf8)) as! [String: Any]
        change(&json)
        return String(decoding: try! JSONSerialization.data(withJSONObject: json), as: UTF8.self)
    }

    private func inObject(_ key: String, _ change: @escaping (inout [String: Any]) -> Void) -> (inout [String: Any]) -> Void {
        { json in
            var inner = json[key] as! [String: Any]
            change(&inner)
            json[key] = inner
        }
    }

    private func saved() -> [String: Any] {
        try! JSONSerialization.jsonObject(with: Data(PresetCodec.encode(Self.everyField).utf8)) as! [String: Any]
    }

    @Test func aPresetWithEveryFieldSetComesBackExactly() {
        #expect(roundTrip(Self.everyField) == Self.everyField)
    }

    @Test func handEditedWeightsNoChipSetAndNoChipSetOverridesComeBackExactly() {
        var custom = Self.everyField
        custom.setup.payouts = PresetPayouts(weights: [60, 25, 15], preset: nil, rounding: .oneDollar, followsPlayers: false)
        custom.setup.chipSet = nil
        #expect(roundTrip(custom) == custom)
        var plainChips = Self.everyField
        plainChips.setup.chipSet = ChipSetSettings()
        #expect(roundTrip(plainChips) == plainChips)
    }

    @Test func everyPayoutPresetAndRoundingComesBackAsItself() {
        for preset in PayoutPreset.allCases.map(Optional.some) + [nil] {
            for rounding in PayoutRounding.allCases {
                var saved = Self.everyField
                saved.setup.payouts = PresetPayouts(weights: preset?.weightsFor(3) ?? [5, 3, 2], preset: preset, rounding: rounding, followsPlayers: preset != nil)
                #expect(roundTrip(saved) == saved, "\(String(describing: preset)) at \(rounding)")
            }
        }
    }

    @Test func aPresetFromBeforeTheLateEntryCutoffLoadsWithNoCutoff() throws {
        let loaded = try #require(PresetCodec.decode(mutated(inObject("money") { $0["lateEntryUntil"] = nil })))
        var expected = Self.everyField.setup
        expected.lateEntryUntilLevel = 0
        #expect(loaded.setup == expected)
        #expect(PresetCodec.decode(mutated(inObject("money") { $0["lateEntryUntil"] = -1 })) == nil)
    }

    @Test func aPresetKeepsItsHouseRakeAndOneFromBeforeTheRakeLoadsAt0Percent() throws {
        #expect(roundTrip(Self.everyField)?.setup.money.rake == .of(250))
        let loaded = try #require(PresetCodec.decode(mutated(inObject("money") { $0["rakeBasisPoints"] = nil })))
        var money = Self.everyField.setup.money
        money.rake = .none
        #expect(loaded.setup.money == money)
        var none = Self.everyField
        none.setup.money.rake = .none
        let written = (try JSONSerialization.jsonObject(with: Data(PresetCodec.encode(none).utf8)) as! [String: Any])["money"] as! [String: Any]
        #expect(written["rakeBasisPoints"] == nil)
        #expect(roundTrip(none) == none)
        func savedAs(_ basisPoints: Int) -> TournamentPreset? { PresetCodec.decode(mutated(inObject("money") { $0["rakeBasisPoints"] = basisPoints })) }
        #expect(savedAs(333)?.setup.money.rake == .of(350))
        #expect(savedAs(9_000)?.setup.money.rake == .of(2_500))
        #expect(savedAs(-50) == nil)
    }

    @Test func textThatIsntAPresetIsSkippedNotThrown() {
        for text in [nil, "", "   ", "not json", "[]", "42", "{}", "{\"format\":1}", "{\"format\":1,\"name\":\"x\"}"] {
            #expect(PresetCodec.decode(text) == nil, "\(String(describing: text))")
        }
    }

    @Test func aPresetInAnotherFormatIsSkipped() {
        #expect(PresetCodec.decode(mutated { $0["format"] = 2 }) == nil)
        #expect(PresetCodec.decode(mutated { $0["format"] = nil }) == nil)
        #expect(PresetCodec.decode(mutated { $0["format"] = 0 }) == nil)
    }

    @Test func aPresetMissingAFieldOrWithOneOutOfRangeIsSkipped() {
        let broken: [(String, (inout [String: Any]) -> Void)] = [
            ("no money", { $0["money"] = nil }),
            ("no buy-in", inObject("money") { $0["buyIn"] = nil }),
            ("a negative buy-in", inObject("money") { $0["buyIn"] = -100 }),
            ("a buy-in in words", inObject("money") { $0["buyIn"] = "forty" }),
            ("zero-minute levels", inObject("blinds") { $0["levelMinutes"] = 0 }),
            ("a 25-hour game", inObject("blinds") { $0["minutes"] = 25 * 60 }),
            ("no smallest chip", inObject("blinds") { $0["smallestChip"] = nil }),
            ("no weights", inObject("payouts") { $0["weights"] = [Int]() }),
            ("a zero weight", inObject("payouts") { $0["weights"] = [50, 0, 50] }),
            ("ten places", inObject("payouts") { $0["weights"] = Array((1...10).reversed()) }),
            ("a rounding the app doesn't offer", inObject("payouts") { $0["roundingCents"] = 300 }),
            ("a payout preset the app doesn't have", inObject("payouts") { $0["preset"] = "winner_takes_all" }),
            ("a chip shape the app doesn't have", inObject("chipSet") { $0["shape"] = "zigzag" }),
            ("nine colours a stack", inObject("chipSet") { $0["maxColours"] = 9 }),
            ("a blank name", { $0["name"] = "   " }),
            ("id 0", { $0["id"] = 0 }),
        ]
        for (what, change) in broken { #expect(PresetCodec.decode(mutated(change)) == nil, "\(what): skipped") }
    }

    @Test func fieldsThisVersionDoesntKnowAreIgnored() {
        let later = mutated { json in
            json["seats"] = 9
            var blinds = json["blinds"] as! [String: Any]
            blinds["colour"] = "red"
            json["blinds"] = blinds
        }
        #expect(PresetCodec.decode(later) == Self.everyField)
    }

    /// The key names are the saved format: renaming one would lose every saved preset on update.
    @Test func theSavedFormatsKeys() {
        let json = saved()
        func number(_ object: [String: Any], _ key: String) -> Int64? { (object[key] as? NSNumber)?.int64Value }
        #expect(number(json, "format") == 1)
        #expect(number(json, "id") == 7)
        #expect(json["name"] as? String == "Friday \"deep\" stack")
        #expect(number(json, "lastUsed") == 1_791_236_820_000)
        let money = json["money"] as! [String: Any]
        #expect(["buyIn", "food", "bounty", "rebuy", "addOn", "rebuyUntil"].map { number(money, $0) } == [4_050, 550, 500, 3_500, 1_000, 4])
        #expect(number(money, "rakeBasisPoints") == 250)
        let blinds = json["blinds"] as! [String: Any]
        #expect(["minutes", "levelMinutes", "smallestChip", "stack", "breakEvery", "breakMinutes", "anteFrom"].map { number(blinds, $0) } == [240, 15, 25, 10_000, 3, 12, 6])
        #expect(blinds["breakNote"] as? String == "Last rebuy,\nthen add-ons")
        let payouts = json["payouts"] as! [String: Any]
        #expect(payouts["preset"] as? String == "top_heavy")
        #expect(number(payouts, "roundingCents") == 500)
        #expect((payouts["weights"] as? [NSNumber])?.map(\.intValue) == [55, 25, 13, 7])
        #expect((payouts["followsPlayers"] as? NSNumber)?.isBool == true && (payouts["followsPlayers"] as? Bool) == false)
        let chips = json["chipSet"] as! [String: Any]
        #expect(chips["inventory"] as? String == "white:25:200;red:100:175;green:500:100")
        #expect(chips["shape"] as? String == "bell")
        #expect(["stackOverride", "maxColours", "reserve"].map { number(chips, $0) } == [8_000, 4, 3])
        #expect(chips["reviewed"] as? Bool == true)
    }

    /// A preset as the Android app writes it (org.json, keys in its own order) reads here.
    @Test func aPresetWrittenByTheAndroidAppReads() throws {
        let android = """
        {"format":1,"id":3,"name":"Thursday","lastUsed":1790000000000,\
        "money":{"buyIn":2000,"food":500,"bounty":0,"rebuy":0,"addOn":0,"rebuyUntil":0,"lateEntryUntil":0},\
        "blinds":{"minutes":180,"levelMinutes":20,"smallestChip":50,"stack":5000,"breakEvery":0,"breakMinutes":10,"breakNote":"","anteFrom":0},\
        "payouts":{"weights":[35,20],"roundingCents":100,"followsPlayers":true,"preset":"standard"}}
        """
        let preset = try #require(PresetCodec.decode(android))
        #expect(preset.name == "Thursday")
        #expect(preset.setup == PresetSetup.defaults(players: 6, chipSet: nil))
    }
}

/// The starter nights keep the ladder rules for every smallest chip the setup offers, and each copy
/// saves and reads back exactly.
@Suite struct StarterTests {
    static let food: Int64 = 500
    static let players = 9

    static let everyNight: [(Starter, PresetSetup)] = Starter.allCases.flatMap { starter in
        SmallestChipChoices.values.map { chip in (starter, starter.setupFor(smallestChip: chip, foodCents: food, players: players)) }
    }

    private func schedule(_ setup: PresetSetup) throws -> [BlindLevel] {
        try BlindStructureCalculator.generateSchedule(BlindStructureInput(
            players: Self.players, targetDurationMinutes: setup.blinds.durationMinutes, smallestChip: setup.blinds.smallestChip,
            startingStack: setup.blinds.startingChips, roundLengthMinutes: setup.blinds.roundLengthMinutes, bigBlindAnteFromLevel: setup.blinds.anteFromLevel
        ))
    }

    @Test func everyStarterIsAValidBlindSetupWithEverySmallestChip() {
        for (starter, setup) in Self.everyNight {
            let blinds = setup.blinds
            let problem = BlindSetupAdvisor.check(durationMinutes: blinds.durationMinutes, roundLengthMinutes: blinds.roundLengthMinutes, smallestChip: blinds.smallestChip, startingChips: blinds.startingChips)
            #expect(problem == nil, "\(starter) at \(blinds.smallestChip): \(problem?.explanation ?? "")")
            #expect(BlindFittingAlgorithm.isFeasible(numRounds: starter.levels, smallestChip: blinds.smallestChip, startingChips: blinds.startingChips))
        }
    }

    @Test func everyStartersLadderKeepsTheRulesLevelByLevel() throws {
        for (starter, setup) in Self.everyNight {
            let blinds = setup.blinds
            let where_ = "\(starter) at \(blinds.smallestChip)"
            let levels = try schedule(setup)
            #expect(levels.count == starter.levels, "\(where_)")
            #expect(levels.first?.smallBlind == blinds.smallestChip, "\(where_)")
            #expect(levels.last?.smallBlind == blinds.startingChips, "\(where_)")
            #expect(levels.allSatisfy { $0.smallBlind % blinds.smallestChip == 0 }, "\(where_)")
            for (a, b) in zip(levels, levels.dropFirst()) {
                let growth = Double(b.smallBlind) / Double(a.smallBlind)
                #expect((BlindStructureConstants.minBlindGrowthRate...BlindStructureConstants.maxBlindGrowthRate).contains(growth), "\(where_): \(growth)")
            }
            let ante = starter.night.anteFromLevel
            #expect(levels.filter { $0.ante > 0 }.map(\.level) == (ante > 0 ? Array(ante...starter.levels) : []), "\(where_): antes")
        }
    }

    @Test func eachStarterIsTheNightItsNameSays() throws {
        let at50 = Dictionary(uniqueKeysWithValues: Starter.allCases.map { ($0, $0.setupFor(smallestChip: TournamentDefaults.smallestChip, foodCents: Self.food, players: Self.players)) })
        func shape(_ starter: Starter) -> [Int] {
            let blinds = at50[starter]!.blinds
            return [blinds.durationMinutes, blinds.roundLengthMinutes, blinds.durationMinutes / blinds.roundLengthMinutes]
        }
        #expect(shape(.turbo) == [120, 10, 12])
        #expect(shape(.classic) == [180, 20, 9])
        #expect(shape(.deepStack) == [240, 20, 12])
        #expect(shape(.bountyNight) == [180, 20, 9])
        let classic = at50[.classic]!
        #expect(classic.blinds.startingChips == TournamentDefaults.startingChips)
        #expect(at50[.deepStack]!.blinds.startingChips == 2 * classic.blinds.startingChips)
        #expect(at50.filter { $0.value.money.bountyCents > 0 }.map(\.key) == [.bountyNight])
        let timeline = ClockTimeline.build(
            regularLevels: try schedule(classic), roundLengthMinutes: classic.blinds.roundLengthMinutes,
            breaks: BreakSettings(everyLevels: classic.blinds.breakEveryLevels, lengthMinutes: classic.blinds.breakLengthMinutes)
        )
        #expect(timeline.segments.filter(\.isBreak).count == 2)
        for setup in at50.values {
            #expect(setup.money.foodCents == Self.food)
            #expect(setup.money.rebuyCents == 0)
            #expect(setup.money.addOnCents == 0)
        }
        for (starter, setup) in Self.everyNight { #expect(setup.money.rake.isNone, "\(starter)") }
    }

    @Test func payoutsAreTheStandardOnesForTonightsPlayersFollowingTheCount() {
        for players in [3, Self.players, 30] {
            let payouts = Starter.classic.setupFor(smallestChip: TournamentDefaults.smallestChip, foodCents: Self.food, players: players).payouts
            #expect(payouts.preset == .standard)
            #expect(payouts.weights == PayoutPreset.standard.weightsFor(PayoutPlaces.recommended(players)))
            #expect(payouts.followsPlayers)
        }
    }

    @Test func aCopySavesAndReadsBackExactly() {
        for (starter, setup) in Self.everyNight {
            let copy = TournamentPreset(id: 1, name: starter.title, lastUsedMillis: 0, setup: setup)
            #expect(PresetCodec.decode(PresetCodec.encode(copy)) == copy, "\(starter) at \(setup.blinds.smallestChip)")
        }
    }

    @Test func eachStarterHasANameOfItsOwn() {
        #expect(Starter.allCases.map(\.title) == ["Turbo", "Classic", "Deep stack", "Bounty night"])
    }
}
