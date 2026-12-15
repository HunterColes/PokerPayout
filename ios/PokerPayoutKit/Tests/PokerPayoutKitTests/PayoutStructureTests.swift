// Ports core/src/test/.../domain/PayoutStructureTest.kt.
import Testing
@testable import PokerPayoutKit

/// Presets, rounding units, the places guideline and finishing places.
@Suite struct PayoutStructureTests {
    @Test func everyPresetTableIsStrictlyDecreasingWithOneWeightPerPlace() {
        for preset in PayoutPreset.allCases {
            for places in 1...PayoutPlaces.max {
                let weights = preset.weightsFor(places)
                #expect(weights.count == places, "\(preset) \(places)")
                #expect(zip(weights, weights.dropFirst()).allSatisfy { $0 > $1 }, "\(preset) \(places): \(weights)")
                #expect(weights.allSatisfy { $0 > 0 }, "\(preset) \(places): \(weights)")
            }
        }
    }

    @Test func topHeavyAndFlatArePercentagesStandardIsTheDefault() {
        for places in 1...PayoutPlaces.max {
            #expect(PayoutPreset.topHeavy.weightsFor(places).reduce(0, +) == 100, "top-heavy \(places)")
            #expect(PayoutPreset.flat.weightsFor(places).reduce(0, +) == 100, "flat \(places)")
            #expect(PayoutPreset.standard.weightsFor(places) == Array(TournamentConstants.defaultPayoutWeights.prefix(places)))
        }
        #expect(PayoutPreset.topHeavy.weightsFor(3) == [60, 30, 10])
        #expect(PayoutPreset.flat.weightsFor(3) == [45, 32, 23])
    }

    @Test func presetsOrder1stPlacesShareFromTopHeavyToFlat() {
        for places in 2...PayoutPlaces.max {
            func firstShare(_ preset: PayoutPreset) -> Double {
                let weights = preset.weightsFor(places)
                return Double(weights[0]) / Double(weights.reduce(0, +))
            }
            #expect(firstShare(.topHeavy) > firstShare(.standard), "\(places) places")
            #expect(firstShare(.standard) > firstShare(.flat), "\(places) places")
        }
    }

    @Test func weightsAreRecognisedAsThePresetTheyCameFrom() {
        #expect(PayoutPreset.matching([35, 20, 15]) == .standard)
        #expect(PayoutPreset.matching([60, 30, 10]) == .topHeavy)
        #expect(PayoutPreset.matching([45, 32, 23]) == .flat)
        #expect(PayoutPreset.matching([50, 30, 20]) == nil)
        #expect(PayoutPreset.matching([]) == nil)
        #expect(PayoutPreset.flat.weightsFor(40) == PayoutPreset.flat.weightsFor(PayoutPlaces.max))
        #expect(PayoutPreset.standard.weightsFor(0) == [35])
    }

    @Test func payAboutAThirdOfTheFieldNeverMorePlacesThanPlayers() {
        #expect(PayoutPlaces.recommended(3) == 1)
        #expect(PayoutPlaces.recommended(4) == 1)
        #expect(PayoutPlaces.recommended(5) == 2)
        #expect(PayoutPlaces.recommended(6) == 2)
        #expect(PayoutPlaces.recommended(10) == 3)
        #expect(PayoutPlaces.recommended(30) == 9)
        #expect(PayoutPlaces.maxFor(3) == 3)
        #expect(PayoutPlaces.maxFor(30) == 9)
        #expect(PayoutPlaces.maxFor(0) == 1)
    }

    @Test func fivePlayersIsTheOnlyChangeFromAPlainThird() {
        func before(_ players: Int) -> Int { min(max(players / 3, 1), PayoutPlaces.max) }
        #expect((2...30).filter { PayoutPlaces.recommended($0) != before($0) } == [5])
        #expect((2...30).map(PayoutPlaces.recommended) ==
            [1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 4, 4, 4, 5, 5, 5, 6, 6, 6, 7, 7, 7, 8, 8, 8, 9, 9, 9, 9])
        for players in 1...30 { #expect(PayoutPlaces.recommended(players) <= PayoutPlaces.maxFor(players)) }
    }

    @Test func roundingUnitsAndTheirStoredForm() {
        #expect(PayoutRounding.allCases.map(\.unitCents) == [100, 500, 1_000])
        #expect(PayoutRounding.allCases.map(\.label) == ["$1", "$5", "$10"])
        #expect(PayoutRounding.fromUnitCents(500) == .fiveDollars)
        #expect(PayoutRounding.fromUnitCents(123) == .oneDollar)
    }

    @Test func inYenTheRoundingStepsAre100500And1000Yen() {
        #expect(PayoutRounding.allCases.map { $0.unitCentsIn(.yen) } == [10_000, 50_000, 100_000])
        for currency in AppCurrency.allCases where currency != .yen {
            #expect(PayoutRounding.allCases.map { $0.unitCentsIn(currency) } == [100, 500, 1_000], "\(currency)")
        }
        MoneyFormat.withCurrency(.yen) {
            #expect(PayoutRounding.allCases.map(\.label) == ["¥100", "¥500", "¥1,000"])
            #expect(PayoutRounding.allCases.map(\.unitCents) == [100, 500, 1_000])
        }
        MoneyFormat.withCurrency(.euro) {
            #expect(PayoutRounding.allCases.map(\.label) == ["1\u{00A0}€", "5\u{00A0}€", "10\u{00A0}€"])
        }
    }

    @Test func ordinals() {
        #expect([1, 2, 3, 4, 10, 11, 12, 13, 21, 22, 23, 111].map(ordinalOf) ==
            ["1st", "2nd", "3rd", "4th", "10th", "11th", "12th", "13th", "21st", "22nd", "23rd", "111th"])
    }

    // ---- Standings: finishing places from the elimination order

    @Test func theFirstPlayerOutFinishesLastAndPlacesFillInFromTheBottom() {
        let standings = Standings(playerIds: Array(1...5), eliminationOrder: [4, 2])
        #expect(standings.placeByPlayer == [4: 5, 2: 4])
        #expect(standings.championId == nil)
        #expect(standings.playerAt(1) == nil)
        #expect(standings.playerAt(2) == nil)
        #expect(standings.playerAt(4) == 2)
    }

    @Test func theLastPlayerStandingIsTheChampion() {
        let standings = Standings(playerIds: Array(1...4), eliminationOrder: [4, 1, 3])
        #expect(standings.championId == 2)
        #expect(standings.placeByPlayer == [4: 4, 1: 3, 3: 2, 2: 1])
    }

    @Test func unknownIdsAndRepeatsInTheEliminationOrderAreIgnored() {
        let standings = Standings(playerIds: [1, 2, 3], eliminationOrder: [9, 3, 3, 0, 1])
        #expect(standings.eliminated == [3, 1])
        #expect(standings.championId == 2)
        #expect(standings.placeByPlayer == [3: 3, 1: 2, 2: 1])
    }

    @Test func aSinglePlayerIsTheChampionFromTheStart() {
        #expect(Standings(playerIds: [7], eliminationOrder: []).championId == 7)
    }
}
