// Ports tools-feature's seats/SeatDrawerTest.kt and SeatDrawCodecTest.kt. Kotlin's Random(seed) becomes a
// seeded SplitMix, so the seeds differ but each test's claim is the same.
import Testing
@testable import PokerPayoutKit

@Suite struct SeatDrawerTests {
    private func names(_ count: Int) -> [String] { (0..<count).map { "P\($0)" } }

    private func draw(_ players: [String], _ seats: Int, seed: UInt64) -> SeatDraw {
        var random = SplitMix(seed: seed)
        return SeatDrawer.drawSeats(players, seatsPerTable: seats, using: &random)
    }

    private func chiSquare(_ counts: [Int]) -> Double {
        let expected = Double(counts.reduce(0, +)) / Double(counts.count)
        return counts.reduce(0) { $0 + (Double($1) - expected) * (Double($1) - expected) / expected }
    }

    @Test func tableSizesForTheUsualNights() {
        #expect(SeatDrawer.tableSizes(9, 9) == [9])
        #expect(SeatDrawer.tableSizes(10, 9) == [5, 5])
        #expect(SeatDrawer.tableSizes(10, 10) == [10])
        #expect(SeatDrawer.tableSizes(14, 9) == [7, 7])
        #expect(SeatDrawer.tableSizes(19, 9) == [7, 6, 6])
        #expect(SeatDrawer.tableSizes(11, 10) == [6, 5])
        #expect(SeatDrawer.tableSizes(2, 9) == [2])
        #expect(SeatDrawer.tableSizes(60, 10) == Array(repeating: 10, count: 6))
        #expect(SeatDrawer.tableSizes(0, 9).isEmpty)
    }

    @Test func everyPlayerCountAndTableSizeGivesAsFewTablesAsFitBalancedToWithinOne() {
        for players in SeatDrawer.minPlayers...SeatDrawer.maxPlayers {
            for seats in SeatDrawer.minSeatsPerTable...SeatDrawer.maxSeatsPerTable {
                let sizes = SeatDrawer.tableSizes(players, seats)
                #expect(sizes.reduce(0, +) == players)
                #expect(sizes.count == (players + seats - 1) / seats)
                #expect(sizes.max()! <= seats)
                #expect(sizes.max()! - sizes.min()! <= 1)
                #expect(sizes.min()! >= SeatDrawer.minPlayers)
                #expect(sizes == sizes.sorted(by: >))
            }
        }
    }

    @Test func aDrawSeatsEveryPlayerExactlyOnceAtBalancedTablesNumberedFrom1() {
        for seed in UInt64(0)..<300 {
            var pick = SplitMix(seed: seed &+ 1_000)
            let players = names(Int(pick.next() % UInt64(SeatDrawer.maxPlayers - 1)) + SeatDrawer.minPlayers)
            let seats = Int(pick.next() % 8) + SeatDrawer.minSeatsPerTable
            let drawn = draw(players, seats, seed: seed)
            #expect(drawn.players.sorted() == players.sorted())
            #expect(drawn.tables.map(\.seats.count) == SeatDrawer.tableSizes(players.count, seats))
            #expect(drawn.tables.map(\.number) == Array(1...drawn.tables.count))
            #expect(drawn.tables.allSatisfy { $0.buttonCards == nil })
        }
    }

    @Test func theSameSeedAlwaysGivesTheSameDrawAndDifferentSeedsDifferentOnes() {
        let players = names(14)
        #expect(draw(players, 9, seed: 42) == draw(players, 9, seed: 42))
        let draws = Set((UInt64(0)..<200).map { draw(players, 9, seed: $0).players })
        #expect(draws.count >= 199)
        #expect(draw(players, 9, seed: 7).players != players)
    }

    @Test func everySeatingOfFourPlayersAtOneTableComesUp() {
        let seen = Set((UInt64(0)..<2_000).map { draw(names(4), 4, seed: $0).players })
        #expect(seen.count == 24)
    }

    @Test func eachPlayerIsAboutAsLikelyToGetAnySeat() {
        var counts = Array(repeating: 0, count: 10)
        for seed in UInt64(0)..<10_000 { counts[draw(names(10), 10, seed: seed).tables[0].seats.firstIndex(of: "P0")!] += 1 }
        #expect(chiSquare(counts) < 40)
    }

    @Test func eachPlayerIsAboutAsLikelyToLandAtEitherTable() {
        var counts = [0, 0]
        for seed in UInt64(0)..<10_000 { counts[draw(names(10), 9, seed: seed).tables.firstIndex { $0.seats.contains("P3") }!] += 1 }
        #expect(chiSquare(counts) < 15)
    }

    @Test func playersWhoShareANameAreEachSeated() {
        #expect(draw(["Sam", "Sam", "Jo"], 9, seed: 1).players.sorted() == ["Jo", "Sam", "Sam"])
    }

    @Test func dealingForTheButtonGivesEverySeatOfEveryTableACardFromItsTablesOwnDeck() {
        let seated = draw(names(19), 9, seed: 3)
        var sharedACard = false
        for seed in UInt64(0)..<200 {
            var random = SplitMix(seed: seed)
            let dealt = SeatDrawer.dealButtons(seated, using: &random)
            #expect(dealt.players == seated.players)
            #expect(dealt.buttonDealt)
            for table in dealt.tables {
                #expect(table.buttonCards!.count == table.seats.count)
                #expect(Set(table.buttonCards!).count == table.seats.count)
            }
            let all = dealt.tables.flatMap { $0.buttonCards! }
            if Set(all).count < all.count { sharedACard = true }
        }
        #expect(sharedACard)
    }

    @Test func theHighCardTakesTheButtonSuitsBreakTiesAndTheBlindsFollowIt() {
        let cards = ["5d", "Qs", "6s", "2s", "4s", "2c", "Qh"].map { Cards.parse($0)! }
        let result = ButtonDraw.result(cards)
        #expect(result.buttonSeat == 2)
        #expect(result.smallBlindSeat == 3)
        #expect(result.bigBlindSeat == 4)
        #expect(Cards.format(result.winningCard) == "Qs")
        #expect(result.tiedOnRank)
        // Heads-up: the button posts the small blind
        let headsUp = ButtonDraw.result([Cards.parse("Kd")!, Cards.parse("As")!])
        #expect([headsUp.buttonSeat, headsUp.smallBlindSeat, headsUp.bigBlindSeat] == [2, 2, 1])
        #expect(!headsUp.tiedOnRank)
    }
}

@Suite struct SeatDrawCodecTests {
    private let awkward = ["Ann, Jr.", "Bo|b", "C+D 100%", "Zoë 🂡", "  spaced  ", "new\nline", "", "seats:1"]

    @Test func awkwardNamesSurvive() {
        #expect(SeatDrawCodec.decodeNames(SeatDrawCodec.encodeNames(awkward)) == awkward)
    }

    @Test func aDrawReadsBackAsItWasBeforeAndAfterTheButtonDeal() {
        var random = SplitMix(seed: 11)
        let seated = SeatDrawer.drawSeats(awkward + ["Eve", "Fay", "Gus", "Hal", "Ivy", "Jo", "Kai"], seatsPerTable: 7, using: &random)
        #expect(SeatDrawCodec.decode(SeatDrawCodec.encode(seated)) == seated)
        let dealt = SeatDrawer.dealButtons(seated, using: &random)
        #expect(SeatDrawCodec.decode(SeatDrawCodec.encode(dealt)) == dealt)
    }

    @Test func theSavedFormIsAVersionLineThenOneLinePerTable() {
        let draw = SeatDraw(tables: [
            DrawnTable(number: 1, seats: ["Dana", "Marcus"], buttonCards: [Cards.parse("Ks")!, Cards.parse("Kh")!]),
            DrawnTable(number: 2, seats: ["Priya", "Theo, Jr."]),
        ])
        #expect(SeatDrawCodec.encode(draw) == "seats:1\nDana,Marcus|Ks,Kh\nPriya,Theo%2C+Jr.|")
    }

    @Test func anythingDamagedOrFromAnotherVersionReadsAsNoDraw() {
        for text in ["", "seats:1", "seats:2\nA,B|", "seats:1\nA|", "seats:1\nA,B|As", "seats:1\nA,B|As,As", "seats:1\nA,B|As,Zz", "seats:1\nA,B|As,Kd,Qc"] {
            #expect(SeatDrawCodec.decode(text) == nil, "\(text)")
        }
    }
}
