// Ports tools-feature's table/SidePotsTest.kt and poker/HandFrequenciesTest.kt.
import Testing
@testable import PokerPayoutKit

@Suite struct SidePotsTests {
    private func split(_ chips: [Int64], folded: Set<Int> = []) -> PotSplit {
        SidePots.split(chips.enumerated().map { Contribution($0.element, folded: folded.contains($0.offset)) })
    }

    private func pots(_ chips: [Int64], folded: Set<Int> = []) -> (pots: [Pot], uncalled: Uncalled?, total: Int64) {
        guard case let .pots(pots, uncalled, total) = split(chips, folded: folded) else { Issue.record("not pots"); return ([], nil, 0) }
        return (pots, uncalled, total)
    }

    @Test func nothingInYetIsNoPot() {
        #expect(split([]) == .empty)
        #expect(split([0, 0, 0]) == .empty)
    }

    @Test func everyoneWithChipsInFoldedIsNoWinner() {
        #expect(split([100, 100, 0], folded: [0, 1]) == .allFolded)
    }

    @Test func oneAllInAndTwoCallersMakeAMainPotForThreeAndASidePotForTwo() {
        let split = pots([100, 300, 300])
        #expect(split.pots == [Pot(chips: 300, from: 0, upTo: 100, players: [0, 1, 2], eligible: [0, 1, 2]),
                               Pot(chips: 400, from: 100, upTo: 300, players: [1, 2], eligible: [1, 2])])
        #expect(split.uncalled == nil)
        #expect(split.total == 700)
    }

    @Test func eachAllInCapsItsOwnPot() {
        let split = pots([50, 120, 300, 300])
        #expect(split.pots.map(\.chips) == [200, 210, 360])
        #expect(split.pots.map(\.eligible) == [[0, 1, 2, 3], [1, 2, 3], [2, 3]])
        #expect(split.pots.map { [$0.from, $0.upTo] } == [[0, 50], [50, 120], [120, 300]])
    }

    @Test func foldedChipsStayInThePotButFoldedPlayersCantWinIt() {
        #expect(pots([50, 200, 200], folded: [0]).pots == [Pot(chips: 450, from: 0, upTo: 200, players: [0, 1, 2], eligible: [1, 2])])
    }

    @Test func aBetNobodyMatchedGoesBackAndAFoldedCallersChipsGoToWhoeverIsLeft() {
        let split = pots([1_500, 300, 500], folded: [2])
        #expect(split.pots == [Pot(chips: 900, from: 0, upTo: 300, players: [0, 1, 2], eligible: [0, 1]),
                               Pot(chips: 400, from: 300, upTo: 500, players: [0, 2], eligible: [0])])
        #expect(split.uncalled == Uncalled(player: 0, chips: 1_000))
        #expect(split.total == 2_300)
    }

    @Test func aBetWithNobodyElseInComesStraightBack() {
        let split = pots([400, 0, 0])
        #expect(split.pots.isEmpty)
        #expect(split.uncalled == Uncalled(player: 0, chips: 400))
    }

    @Test func chipsOnlyFoldedPlayersReachedJoinThePotBelow() {
        let split = pots([500, 300, 300, 500], folded: [0, 3])
        #expect(split.pots == [Pot(chips: 1_600, from: 0, upTo: 500, players: [0, 1, 2, 3], eligible: [1, 2])])
        #expect(split.uncalled == nil)
    }

    @Test func everyoneInForTheSameIsOnePot() {
        #expect(pots([250, 250, 250, 250]).pots == [Pot(chips: 1_000, from: 0, upTo: 250, players: [0, 1, 2, 3], eligible: [0, 1, 2, 3])])
    }

    @Test func playersWithNothingInArentInTheHand() {
        #expect(pots([0, 100, 0, 100]).pots == [Pot(chips: 200, from: 0, upTo: 100, players: [1, 3], eligible: [1, 3])])
    }

    @Test func everyChipIsInAPotOrGoesBackAndOnlyPlayersStillInWhoReachedAPotCanWinIt() {
        var random = SplitMix(seed: 20_261_008)
        for _ in 0..<2_000 {
            let count = Int(random.next() % UInt64(SidePots.maxPlayers - SidePots.minPlayers + 1)) + SidePots.minPlayers
            let hand = (0..<count).map { _ in Contribution(Int64(random.next() % 5_000) / 25 * 25, folded: random.next() % 4 == 0) }
            guard case let .pots(pots, uncalled, _) = SidePots.split(hand) else { continue }
            #expect(hand.reduce(0) { $0 + $1.chips } == pots.reduce(0) { $0 + $1.chips } + (uncalled?.chips ?? 0))
            for pot in pots {
                #expect(pot.chips > 0 && !pot.eligible.isEmpty)
                for index in pot.eligible { #expect(!hand[index].folded && hand[index].chips > pot.from) }
                #expect(hand.reduce(0) { $0 + min($1.chips, pot.upTo) - min($1.chips, pot.from) } == pot.chips)
            }
            for (lower, upper) in zip(pots, pots.dropFirst()) {
                #expect(lower.upTo == upper.from)
                #expect(Set(lower.eligible).isSuperset(of: upper.eligible))
                #expect(lower.eligible != upper.eligible)
            }
        }
    }
}

/// A seeded random generator, so the random hands are the same every run.
struct SplitMix: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

@Suite struct HandFrequenciesTests {
    @Test func theCountsCoverEverySevenCardHandOnceBestFirst() {
        // 52 choose 7
        #expect(SevenCardFrequencies.total == 52 * 51 * 50 * 49 * 48 * 47 * 46 / 5_040)
        #expect(SevenCardFrequencies.counts.reduce(0) { $0 + $1.1 } == SevenCardFrequencies.total)
        #expect(SevenCardFrequencies.counts.map(\.0) == HandRank.allCases)
        #expect(Int(SevenCardFrequencies.oneIn(.royalFlush).rounded()) == 30_940)
    }
}
