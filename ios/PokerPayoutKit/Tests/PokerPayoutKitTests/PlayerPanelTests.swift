// Ports the player sheet's cases of tools-feature's HistoryViewModelTest.kt (S26b, PP-110), over its
// HistoryFixtures nights and the night Dana R. won.
import Foundation
import Testing
@testable import PokerPayoutKit

@Suite struct PlayerPanelTests {
    private static func player(_ name: String, _ place: Int, prize: Int64 = 0) -> NightPlayer {
        NightPlayer(name: name, place: place, entryCents: 5_000, rebuys: 0, rebuyCents: 0, addOns: 0, addOnCents: 0, prizeCents: prize, knockouts: 0, bountyCents: 0)
    }

    private static func night(_ id: Int64, _ date: String, _ players: [NightPlayer]) -> SavedNight {
        SavedNight(id: id, date: CalendarDay(date)!, structureName: nil, prizePoolCents: players.reduce(0) { $0 + $1.prizeCents }, players: players)
    }

    /// HistoryFixtures' nights, then the night Dana R. won against Marcus: the latest first.
    static let nights: [SavedNight] = [
        night(4, "2026-10-09", [
            NightPlayer(name: "Dana R.", place: 1, entryCents: 5_000, rebuys: 0, rebuyCents: 0, addOns: 0, addOnCents: 0, prizeCents: 10_000, knockouts: 1, bountyCents: 0),
            player("Marcus", 2),
        ]),
        night(3, "2026-10-02", [
            NightPlayer(name: "Dana", place: 1, entryCents: 5_000, rebuys: 1, rebuyCents: 4_000, addOns: 1, addOnCents: 1_000, prizeCents: 18_000, knockouts: 4, bountyCents: 2_500),
            NightPlayer(name: "Marcus", place: 2, entryCents: 5_000, rebuys: 0, rebuyCents: 0, addOns: 1, addOnCents: 1_000, prizeCents: 12_000, knockouts: 1, bountyCents: 500),
            player("Priya", 3), player("Theo", 4), player("Jo", 5), player("Sam", 6),
        ]),
        night(2, "2026-09-12", [player("Marcus", 1, prize: 14_000), player("Priya", 2, prize: 6_000), player("Dana", 3), player("Theo", 4), player("Alex", 5)]),
        night(1, "2025-12-19", [player("Priya", 1, prize: 14_000), player("Dana", 2, prize: 6_000), player("Sam", 3), player("Jo", 4), player("Marcus", 5)]),
    ]

    private func table(_ merges: PlayerMerges = .none, year: Int? = nil) -> [String] {
        Season.standings(Self.nights, year: year, merges: merges).map { "\($0.rank) \($0.name) \($0.points)" }
    }

    private let apart = ["1 Dana 13", "1 Priya 13", "3 Marcus 12", "4 Theo 5", "5 Jo 4", "5 Sam 4", "7 Dana R. 2", "8 Alex 1"]

    @Test func aPlayerOpensWithTheirSeasonAndWhoCouldBeThemLikelyNamesFirstNeverSomeoneTheyPlayedWith() throws {
        #expect(table() == apart)
        let known = [KnownPlayer(name: "Zed", lastSeen: CalendarDay("2026-10-01")!)]
        let panel = try #require(PlayerPanel.of("dana r.", nights: Self.nights, known: known, merges: .none))
        #expect(panel.name == "Dana R.")
        #expect(panel.standing?.points == 2)
        #expect(panel.aliases.isEmpty)
        // Dana looks alike; Marcus played that night with Dana R.; Zed only the Bank has used
        #expect(panel.candidates.map(\.name) == ["Dana", "Alex", "Jo", "Priya", "Sam", "Theo", "Zed"])
        #expect(panel.candidates.last?.nights == 0)
        #expect(panel.leftOut == 1)
        #expect(PlayerPanel.of("dana r.", nights: Self.nights, known: known, merges: .none, picked: "DANA")?.picked?.name == "Dana")
        #expect(PlayerPanel.of("Nobody", nights: Self.nights, known: known, merges: .none) == nil)
    }

    @Test func aMergeAddsUpTheSeasonUnderTheNameKept() {
        let merged = PlayerMerges.none.merge("Dana R.", into: "Dana")
        // Dana 13 + 2, four nights and two wins; the nights themselves keep the name they were saved with
        #expect(table(merged) == ["1 Dana 15", "2 Priya 13", "3 Marcus 12", "4 Theo 5", "5 Jo 4", "5 Sam 4", "7 Alex 1"])
        let dana = Season.standings(Self.nights, merges: merged)[0]
        #expect((dana.nights, dana.wins) == (4, 2))
        #expect(Self.nights[0].winner.name == "Dana R.")
        // The same merge again, or the other way round: nothing changes
        #expect(merged.merge("dana r.", into: "DANA") == merged)
    }

    @Test func twoWhoPlayedTheSameNightCantBeMerged() {
        #expect(Roster.sharedNight(Self.nights, "Dana R.", "Marcus") != nil)
        #expect(Roster.sharedNight(Self.nights, "Dana R.", "Dana") == nil)
    }

    @Test func keptTheOtherWayRoundTheSeasonShowsTheOtherNameAndAYearAddsUpTheSame() {
        let merged = PlayerMerges.none.merge("Dana", into: "Dana R.")
        #expect(table(merged).first == "1 Dana R. 15")
        // 2026: Dana 6 + 3 and Dana R. 2, level with Marcus (5 + 5 + 1) but with more wins
        #expect(table(merged, year: 2026).first == "1 Dana R. 11")
        #expect(Season.leaders(Season.standings(Self.nights, year: 2026, merges: merged)).map(\.name) == ["Dana R.", "Marcus"])
    }

    @Test func aNameSeparatedCountsOnItsOwnAgain() throws {
        let merged = PlayerMerges.none.merge("Dana R.", into: "Dana")
        let panel = try #require(PlayerPanel.of("Dana", nights: Self.nights, known: [], merges: merged))
        #expect(panel.aliases == ["Dana R."])
        #expect(panel.standing?.nights == 4)
        #expect(table(merged.separate("Dana R.")) == apart)
    }
}
