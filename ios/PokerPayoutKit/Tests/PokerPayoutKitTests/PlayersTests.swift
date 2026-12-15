// Ports core/src/test/.../domain/players/RosterTest.kt and PlayerMergesTest.kt, and history/SeasonTest.kt,
// NightResultsTest.kt and the Nights.kt helpers. Android's assertSame (the very same object back) becomes
// == here, since PlayerMerges is a value.
import Foundation
import Testing
@testable import PokerPayoutKit

private func day(_ text: String) -> CalendarDay { CalendarDay(text)! }

/// A player who paid a $50 entry, bought nothing more, and won `prize` and `bounties`.
private func nightPlayer(_ name: String, _ place: Int, prize: Int64 = 0) -> NightPlayer {
    NightPlayer(name: name, place: place, entryCents: 5_000, rebuys: 0, rebuyCents: 0, addOns: 0, addOnCents: 0, prizeCents: prize, knockouts: 0, bountyCents: 0)
}

/// A night on `date` ("2026-10-05") where `names` finish in that order, 1st first.
private func savedNight(_ date: String, _ names: [String], id: Int64 = 0, prizes: [Int64] = []) -> SavedNight {
    SavedNight(
        id: id, date: day(date), structureName: nil, prizePoolCents: prizes.reduce(0, +),
        players: names.enumerated().map { nightPlayer($0.element, $0.offset + 1, prize: $0.offset < prizes.count ? prizes[$0.offset] : 0) }
    )
}

private extension Array where Element == Regular {
    var names: [String] { map(\.name) }
}

@Suite struct RosterTests {
    @Test func whoCameToMostOfTheLatestNightsLeadsThenWhoCameLastThenWhoPlayedMostThenTheName() {
        let nights = [
            savedNight("2026-01-10", ["Old Al", "Dana", "Priya"], id: 1),
            savedNight("2026-01-17", ["Old Al", "Dana"], id: 2),
            savedNight("2026-09-05", ["Dana", "Marcus", "Priya"], id: 3),
            savedNight("2026-09-12", ["Marcus", "Dana", "Theo"], id: 4),
            savedNight("2026-09-19", ["Priya", "Dana", "Theo"], id: 5),
            savedNight("2026-10-03", ["Zoe", "Dana", "Marcus"], id: 6),
        ]
        #expect(Roster.of(nights, known: []).names == ["Dana", "Marcus", "Priya", "Theo", "Old Al", "Zoe"])
        #expect(Roster.of(nights, known: []).first == Regular(name: "Dana", key: "dana", nights: 6, recentNights: 6, lastPlayed: day("2026-10-03"), lastSeen: day("2026-10-03")))
    }

    @Test func onlyTheLatestTenNightsCountAsRecent() {
        // Ann played the first two of twelve nights, Ben only the latest
        let nights = (1...12).map { n in
            let players: [String] = switch n {
            case 1, 2: ["Ann", "Cy"]
            case 12: ["Ben", "Cy"]
            default: ["Cy", "Di"]
            }
            return savedNight(String(format: "2026-01-%02d", n), players, id: Int64(n))
        }
        let roster = Roster.of(nights, known: [])
        #expect(roster.names == ["Cy", "Di", "Ben", "Ann"])
        #expect(roster.first { $0.name == "Ann" }?.recentNights == 0)
        #expect(roster.first { $0.name == "Ann" }?.nights == 2)
        #expect(roster.first { $0.name == "Cy" }?.recentNights == 10)
        #expect(roster.first { $0.name == "Cy" }?.nights == 12)
    }

    @Test func namesUsedInTheBankJoinTheRosterAfterEveryoneWhoPlayedLatelyTheLatestSeenFirst() {
        let nights = [savedNight("2026-10-03", ["Dana", "Marcus"], id: 1)]
        let known = [
            KnownPlayer(name: "Bea", lastSeen: day("2026-10-01")),
            KnownPlayer(name: "Cal", lastSeen: day("2026-10-08")),
            KnownPlayer(name: "dana", lastSeen: day("2026-10-09")),
        ]
        let roster = Roster.of(nights, known: known)
        #expect(roster.names == ["Dana", "Marcus", "Cal", "Bea"])
        // Dana keeps the saved night's spelling, seen in the Bank since
        #expect(roster[0].lastSeen == day("2026-10-09"))
        #expect(roster[0].lastPlayed == day("2026-10-03"))
        #expect(roster[2] == Regular(name: "Cal", key: "cal", nights: 0, recentNights: 0, lastPlayed: nil, lastSeen: day("2026-10-08")))
    }

    @Test func mergedNamesAreOneRegularUnderTheLatestSpellingOfTheNameKept() {
        let nights = [
            savedNight("2026-09-05", ["Mike R.", "Dana"], id: 1),
            savedNight("2026-09-12", ["Dana", "mike"], id: 2),
            savedNight("2026-09-19", ["Mike", "Dana"], id: 3),
        ]
        let merges = PlayerMerges.none.merge("Mike R.", into: "Mike")
        let roster = Roster.of(nights, known: [KnownPlayer(name: "Mike R.", lastSeen: day("2026-10-01"))], merges: merges)
        // Three nights each; Mike was seen last, as Mike R. in the Bank
        #expect(roster.names == ["Mike", "Dana"])
        #expect(roster[0].nights == 3)
        #expect(roster[0].lastSeen == day("2026-10-01"))
        #expect(roster[0].key == "mike")
        // Without the merge they are two
        #expect(Roster.of(nights, known: []).names == ["Dana", "Mike", "Mike R."])
    }

    @Test func aNameKeptThatOnlyTheBankKnowsIsShownAsKept() {
        let nights = [savedNight("2026-09-05", ["Mikey", "Dana"], id: 1)]
        let merges = PlayerMerges.none.merge("Mikey", into: "Michael")
        #expect(Roster.of(nights, known: [], merges: merges).names.sorted() == ["Dana", "Michael"])
    }

    @Test func seatsNobodyNamedAreNobody() {
        let nights = [savedNight("2026-09-05", ["Dana", "Player 2", "Player 3"], id: 1)]
        let known = [KnownPlayer(name: "Player 4", lastSeen: day("2026-10-01")), KnownPlayer(name: " ", lastSeen: day("2026-10-01"))]
        #expect(Roster.of(nights, known: known).names == ["Dana"])
        #expect(PlayerNames.isPlaceholder("Player 12"))
        #expect(PlayerNames.isPlaceholder(" "))
        #expect(!PlayerNames.isPlaceholder("Player One"))
        #expect(PlayerNames.clean("  Mike   R. ") == "Mike R.")
        #expect(PlayerNames.clean(String(repeating: "x", count: 60)).count == PlayerNames.maxLength)
    }

    @Test func twoNamesThatPlayedOneNightCantBeOnePerson() {
        let nights = [
            savedNight("2026-09-05", ["Mike", "Dana"], id: 1),
            savedNight("2026-09-12", ["Mike R.", "Mike", "Dana"], id: 2),
            savedNight("2026-09-19", ["Mike R.", "Jo"], id: 3),
        ]
        #expect(Roster.sharedNight(nights, "Mike", "mike r.")?.date == day("2026-09-12"))
        #expect(Roster.sharedNight(nights, "Jo", "Mike") == nil)
        #expect(Roster.sharedNight(nights, "Mike", "Mike") == nil)
        // Jo merged into Joanne: Joanne played with Mike R. (as Jo), never with Mike
        let merges = PlayerMerges.none.merge("Jo", into: "Joanne")
        #expect(Roster.sharedNight(nights, "Joanne", "Mike", merges: merges) == nil)
        #expect(Roster.sharedNight(nights, "Joanne", "Mike R.", merges: merges)?.date == day("2026-09-19"))
    }

    @Test func namesThatLookAlikeAreToldApartFromNamesThatDont() {
        #expect(Roster.looksAlike("Mike", "Mike R."))
        #expect(Roster.looksAlike("Dan", "Danny"))
        #expect(Roster.looksAlike("Danny", "Dany"))
        #expect(Roster.looksAlike("Priya S", "priya k"))
        #expect(!Roster.looksAlike("Dana", "Marcus"))
        #expect(!Roster.looksAlike("Jo", "Al"))
        #expect(!Roster.looksAlike("Dana", "dana"))
        #expect(Roster.distance("kitten", "sitting") == 3)
    }

    @Test func todayIsTheDayOnThePhonesClockInItsTimeZone() {
        let time = StepTime()
        time.wallOffset = 1_791_236_820_000 - time.now // 2026-10-05 21:47 UTC
        #expect(Regulars.today(time, timeZone: TimeZone(identifier: "UTC")!) == day("2026-10-05"))
        #expect(Regulars.today(time, timeZone: TimeZone(identifier: "Asia/Tokyo")!) == day("2026-10-06"))
        #expect(CalendarDay("2026-02-30") == nil)
        #expect(day("2026-10-05").description == "2026-10-05")
    }
}

@Suite struct PlayerMergesTests {
    let mike = PlayerMerges.none.merge("Mike R.", into: "Mike")

    @Test func aMergedSpellingCountsAsTheNameKeptInAnyCaseAndSpacing() {
        #expect(mike.resolve("Mike R.") == "Mike")
        #expect(mike.resolve("  mike r. ") == "Mike")
        #expect(mike.resolve(" Dana ") == "Dana")
        #expect(mike.same("MIKE R.", "mike"))
        #expect(!mike.same("Mike", "Dana"))
        #expect(mike.key("Mike R.") == "mike")
        #expect(mike.aliasesOf("Mike") == ["Mike R."])
        #expect(mike.aliasesOf("mike r.") == ["Mike R."])
        #expect(mike.aliasesOf("Dana").isEmpty)
    }

    @Test func aMergeMadeTwiceOrBetweenOnePersonsNamesChangesNothing() {
        #expect(mike.merge("Mike R.", into: "Mike") == mike)
        #expect(mike.merge("mike r.", into: "MIKE") == mike)
        #expect(mike.merge("Mike", into: "Mike R.") == mike)
        #expect(PlayerMerges.none.merge("Dana", into: " dana") == .none)
        #expect(PlayerMerges.none.merge("", into: "Dana") == .none)
    }

    @Test func mergingTheKeptNameOnTakesItsSpellingsAlongAndNothingPointsAtASpelling() {
        let merges = mike.merge("Mikey", into: "Mike").merge("Mike", into: "Michael")
        #expect(merges.resolve("Mike R.") == "Michael")
        #expect(merges.resolve("Mikey") == "Michael")
        #expect(merges.resolve("Mike") == "Michael")
        #expect(Set(merges.aliasesOf("Michael")) == ["Mike R.", "Mikey", "Mike"])
        #expect(merges.all.allSatisfy { merge in !merges.all.contains { $0.from.lowercased() == merge.into.lowercased() } })
    }

    @Test func mergingASpellingMergesThePersonItCountsAs() {
        // "Mike R." is Mike already: merging it into Michael moves Mike, and Mike R. with him
        let merges = mike.merge("Mike R.", into: "Michael")
        #expect(merges.resolve("Mike") == "Michael")
        #expect(merges.resolve("Mike R.") == "Michael")
    }

    @Test func separateGivesASpellingItsOwnNameBackAndOnlyThatOne() {
        let separated = mike.merge("Mikey", into: "Mike").separate("mike r.")
        #expect(separated.resolve("Mike R.") == "Mike R.")
        #expect(separated.resolve("Mikey") == "Mike")
        #expect(separated.separate("Dana") == separated)
        #expect(separated.separate("Mikey") == .none)
    }

    @Test func mergesFromAnotherPhoneAddButNeverUndoOrLoopOneMadeHere() {
        let here = PlayerMerges.none.merge("Danny", into: "Dan")
        let there = PlayerMerges.of([Merge(from: "Dan", into: "Danny"), Merge(from: "Jo", into: "Joanne"), Merge(from: "Danny", into: "Daniel")])
        let both = here + there
        #expect(both.resolve("Danny") == "Dan")
        #expect(both.resolve("Jo") == "Joanne")
        #expect(both + there == both)
        #expect(here + .none == here)
    }

    @Test func aDamagedFilesLoopIsReadWithoutHanging() {
        let loop = PlayerMerges.of([Merge(from: "A", into: "B"), Merge(from: "B", into: "C"), Merge(from: "C", into: "A")])
        #expect(["A", "B", "C"].contains(loop.resolve("A")))
        #expect(loop.same("B", "B"))
        #expect(loop.aliasesOf("C").count <= 3)
        // Merging on from it never adds to the loop
        #expect(loop.merge("A", into: "Ann").resolve("A") == "Ann")
    }

    @Test func readingDropsMergesOfANameIntoItselfOrOfABlankNameAndTheLaterOfTwoForOneSpellingWins() {
        let merges = PlayerMerges.of([
            Merge(from: "Dana", into: " dana "), Merge(from: " ", into: "Sam"), Merge(from: "Jo", into: ""),
            Merge(from: "Jo", into: "Joe"), Merge(from: "jo", into: "Joanne"),
        ])
        #expect(merges.all == [Merge(from: "jo", into: "Joanne")])
        #expect(PlayerMerges.of([]).isEmpty)
    }
}

private extension Array where Element == Standing {
    var lines: [String] { map { "\($0.rank) \($0.name) \($0.points)p \($0.nights)n \($0.wins)w" } }
}

@Suite struct SeasonTests {
    @Test func pointsAreThePlayersInTheNightMinusThePlacePlus1() {
        #expect(Season.points(place: 1, players: 9) == 9)
        #expect(Season.points(place: 2, players: 9) == 8)
        #expect(Season.points(place: 9, players: 9) == 1)
        #expect(Season.points(place: 1, players: 2) == 2)
        #expect(Season.points(place: 2, players: 2) == 1)
    }

    @Test func aPlayersPointsAddUpOverEveryNightTheyPlayed() {
        let nights = [
            savedNight("2026-03-01", ["Dana", "Marcus", "Priya", "Theo"], id: 1),
            savedNight("2026-04-01", ["Priya", "Dana", "Marcus"], id: 2),
            savedNight("2026-05-01", ["Dana", "Theo"], id: 3),
        ]
        #expect(Season.standings(nights).lines == ["1 Dana 8p 3n 2w", "2 Priya 5p 2n 1w", "3 Marcus 4p 2n 0w", "4 Theo 2p 2n 0w"])
    }

    @Test func playersLevelOnPointsShareARankAndTheNextRankCountsThemBoth() {
        let nights = [
            savedNight("2026-03-01", ["Dana", "Marcus", "Priya"], id: 1),
            savedNight("2026-04-01", ["Marcus", "Dana", "Priya"], id: 2),
            savedNight("2026-05-01", ["Theo", "Priya", "Jo"], id: 3),
        ]
        #expect(Season.standings(nights).lines == ["1 Dana 5p 2n 1w", "1 Marcus 5p 2n 1w", "3 Priya 4p 3n 0w", "4 Theo 3p 1n 1w", "5 Jo 1p 1n 0w"])
    }

    @Test func levelOnPointsMoreWinsAreListedFirstThenTheNameAllAtTheSameRank() {
        let nights = [savedNight("2026-03-01", ["Ann", "Ben", "Cy"], id: 1), savedNight("2026-04-01", ["Cy", "Ben", "Ann"], id: 2)]
        #expect(Season.standings(nights).lines == ["1 Ann 4p 2n 1w", "1 Cy 4p 2n 1w", "1 Ben 4p 2n 0w"])
    }

    @Test func namesMatchAfterTrimmingAndIgnoringCaseShownAsTheLatestNightSpellsThem() {
        let nights = [
            savedNight("2026-05-01", ["DANA", "marcus "], id: 3),
            savedNight("2026-03-01", [" dana", "Marcus"], id: 1),
            savedNight("2026-04-01", ["Marcus", "Dana"], id: 2),
        ]
        #expect(Season.standings(nights).lines == ["1 DANA 5p 3n 2w", "2 marcus 4p 3n 1w"])
        // Exactly, though: a different spelling is a different player
        #expect(Season.standings([savedNight("2026-03-01", ["Dana", "Dana B."], id: 1)]).map(\.name) == ["Dana", "Dana B."])
    }

    @Test func aNameTwiceInOneNightCountsBothPlacesButOneNight() {
        #expect(Season.standings([savedNight("2026-03-01", ["Sam", "Jo", "sam"], id: 1)]).lines == ["1 Sam 4p 1n 1w", "2 Jo 2p 1n 0w"])
    }

    @Test func aYearCountsItsOwnNightsOnlyAndAllTimeCountsEveryNight() {
        let nights = [
            savedNight("2025-11-20", ["Priya", "Dana", "Theo"], id: 1),
            savedNight("2025-12-31", ["Priya", "Theo"], id: 2),
            savedNight("2026-01-01", ["Dana", "Priya"], id: 3),
        ]
        #expect(Season.years(nights) == [2026, 2025])
        #expect(Season.standings(nights, year: 2026).lines == ["1 Dana 2p 1n 1w", "2 Priya 1p 1n 0w"])
        #expect(Season.standings(nights, year: 2025).lines == ["1 Priya 5p 2n 2w", "2 Dana 2p 1n 0w", "2 Theo 2p 2n 0w"])
        #expect(Season.standings(nights).lines == ["1 Priya 6p 3n 2w", "2 Dana 4p 2n 1w", "3 Theo 2p 2n 0w"])
        #expect(Season.standings(nights, year: 2024).isEmpty)
    }

    @Test func thePlayerOfTheYearIsTheTopOfTheYearOrEveryoneLevelThere() {
        let nights = [
            savedNight("2026-03-01", ["Dana", "Marcus", "Priya"], id: 1),
            savedNight("2026-04-01", ["Marcus", "Dana", "Priya"], id: 2),
            savedNight("2025-04-01", ["Priya", "Dana"], id: 3),
        ]
        #expect(Season.leaders(Season.standings(nights, year: 2026)).map(\.name) == ["Dana", "Marcus"])
        #expect(Season.leaders(Season.standings(nights, year: 2025)).map(\.name) == ["Priya"])
        #expect(Season.leaders(Season.standings(nights)).map(\.name) == ["Dana"])
        #expect(Season.leaders([]).isEmpty)
    }

    let mikes = [
        savedNight("2026-03-01", ["Mike R.", "Dana", "Priya"], id: 1),
        savedNight("2026-04-01", ["Dana", "Mike", "Priya"], id: 2),
        savedNight("2026-05-01", ["Priya", "Dana", "Mike"], id: 3),
    ]
    let apart = ["1 Dana 7p 3n 1w", "2 Priya 5p 3n 1w", "3 Mike R. 3p 1n 1w", "3 Mike 3p 2n 0w"]

    @Test func mergedSpellingsAddUpCountingForTheNameKept() {
        #expect(Season.standings(mikes).lines == apart)
        let merged = PlayerMerges.none.merge("Mike R.", into: "Mike")
        #expect(Season.standings(mikes, merges: merged).lines == ["1 Dana 7p 3n 1w", "2 Mike 6p 3n 1w", "3 Priya 5p 3n 1w"])
        // Kept the other way round, the name shown is Mike R.
        let other = PlayerMerges.none.merge("Mike", into: "Mike R.")
        #expect(Season.standings(mikes, merges: other).lines[1] == "2 Mike R. 6p 3n 1w")
        #expect(Season.standings(mikes, year: 2026, merges: other) == Season.standings(mikes, merges: other))
        #expect(Season.standings(mikes, year: 2025, merges: other).isEmpty)
    }

    @Test func aMergeMadeTwiceCountsOnceAndTakenBackTheStandingsAreAsTheyWere() {
        let merged = PlayerMerges.none.merge("Mike R.", into: "Mike")
        let twice = merged.merge("Mike R.", into: "Mike").merge("mike r.", into: "MIKE")
        #expect(Season.standings(mikes, merges: twice) == Season.standings(mikes, merges: merged))
        #expect(Season.standings(mikes, merges: merged.separate("Mike R.")).lines == apart)
        #expect(Season.standings(mikes, merges: .none).lines == apart)
    }

    @Test func twoNamesMergedThatPlayedOneNightStillCountOnceEachThatNight() {
        let nights = [savedNight("2026-03-01", ["Mike", "Mike R.", "Dana"], id: 1), savedNight("2026-04-01", ["Mike R.", "Dana"], id: 2)]
        let merged = PlayerMerges.none.merge("Mike R.", into: "Mike")
        #expect(Season.standings(nights, merges: merged).lines == ["1 Mike 5p 2n 2w", "2 Dana 2p 2n 0w", "2 Mike R. 2p 1n 0w"])
        #expect(Season.people(nights[0], merges: merged) == ["mike", "mike r.", "dana"])
        #expect(Season.people(nights[1], merges: merged) == ["mike", "dana"])
    }
}

@Suite struct NightResultsTests {
    /// $40 buy-in, $5 food, $5 bounty; rebuys $40 and add-ons $10 (recorded at their own prices below).
    let money = MoneySettings(buyInCents: 4_000, foodCents: 500, bountyCents: 500, rebuyCents: 4_000, addOnCents: 1_000)
    let names = [1: " Dana ", 2: "Marcus", 3: "", 4: "Theo"]

    /// Four players, two places paid (70/30). Dana rebought twice ($40, then $35), Marcus took an add-on.
    /// `out`: Theo (by Dana), player 3 (nobody credited), Marcus (by Dana), so Dana wins.
    func results(paid: Set<Int>, out: [Int] = [4, 3, 2]) -> [NightPlayer]? {
        let players = [
            BankPlayer(id: 1, boughtIn: true, paidOut: paid.contains(1), rebuyPricesCents: [4_000, 3_500]),
            BankPlayer(id: 2, boughtIn: true, paidOut: paid.contains(2), eliminatedBy: 1, addOnPricesCents: [1_000]),
            BankPlayer(id: 3, boughtIn: true, paidOut: paid.contains(3)),
            BankPlayer(id: 4, boughtIn: true, paidOut: paid.contains(4), eliminatedBy: 1),
        ]
        let settlement = settle(players: players, eliminationOrder: out, money: money, weights: [70, 30], rounding: .oneDollar)
        return NightResults.of(settlement, bank: players, names: names)
    }

    @Test func nothingToSaveBeforeThereIsAChampion() {
        #expect(results(paid: [1, 2, 3, 4], out: [4, 3]) == nil)
    }

    @Test func nothingToSaveWhileAnyoneOwedMoneyIsUnpaid() {
        #expect(results(paid: []) == nil)
        #expect(results(paid: [1]) == nil)
        #expect(results(paid: [2]) == nil)
        // Players owed nothing (player 3 and Theo) needn't be marked
        #expect(results(paid: [1, 2])?.count == 4)
    }

    @Test func everyPlayerInFinishingOrderWithWhatTheyPaidInAndTookHome() throws {
        let night = try #require(results(paid: [1, 2]))
        #expect(night.map(\.name) == ["Dana", "Marcus", "Player 3", "Theo"])
        #expect(night.map(\.place) == [1, 2, 3, 4])
        #expect(night.map(\.entryCents) == [5_000, 5_000, 5_000, 5_000])
        #expect(night.map(\.rebuys) == [2, 0, 0, 0])
        #expect(night.map(\.rebuyCents) == [7_500, 0, 0, 0])
        #expect(night.map(\.addOns) == [0, 1, 0, 0])
        #expect(night.map(\.addOnCents) == [0, 1_000, 0, 0])
        // The $245 prize pool (4 x $40, $75 of rebuys, $10 of add-ons) goes to the two places paid
        #expect(night.reduce(0) { $0 + $1.prizeCents } == 24_500)
        #expect(night[0].prizeCents > night[1].prizeCents && night[1].prizeCents > 0)
        #expect(night.dropFirst(2).map(\.prizeCents) == [0, 0])
        // Dana knocked out Theo and Marcus, keeps her own bounty, and takes player 3's, which nobody claimed
        #expect(night.map(\.knockouts) == [2, 0, 0, 0])
        #expect(night.map(\.bountyCents) == [2_000, 0, 0, 0])
        // Everything paid out is accounted for: the prize pool and the four bounties
        #expect(night.reduce(0) { $0 + $1.wonCents } == 24_500 + 2_000)
    }
}
