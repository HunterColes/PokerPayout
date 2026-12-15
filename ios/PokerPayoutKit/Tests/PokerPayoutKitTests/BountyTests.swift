// Ports core/src/test/.../domain/MysteryBountyTest.kt and the ProgressiveBounty part of BountyModesTest.kt.
// The rest of BountyModesTest needs the settlement and is in BankTests.
import Testing
@testable import PokerPayoutKit

@Suite struct ProgressiveBountyTests {
    @Test func theCashHalfIsRoundedDownAndTheOddCentGoesOnTheHead() {
        #expect(ProgressiveBounty.split(500) == .init(cashCents: 250, headCents: 250))
        #expect(ProgressiveBounty.split(775) == .init(cashCents: 387, headCents: 388))
        #expect(ProgressiveBounty.split(1) == .init(cashCents: 0, headCents: 1))
        #expect(ProgressiveBounty.split(0) == .init(cashCents: 0, headCents: 0))
        for cents in Int64(0)...2_000 {
            let split = ProgressiveBounty.split(cents)
            #expect(split.cashCents + split.headCents == cents)
            #expect(split.cashCents <= split.headCents)
        }
    }

    @Test func modesReadBackFromTheirKeysAndAnythingElseIsStandard() {
        for mode in BountyMode.allCases { #expect(BountyMode.fromKey(mode.key) == mode) }
        #expect(BountyMode.fromKey(nil) == .standard)
        #expect(BountyMode.fromKey("bogus") == .standard)
        #expect(BountyMode.allCases.map(\.key) == ["standard", "progressive", "mystery"])
    }
}

/// The mystery-bounty envelopes: what is dealt, what is left, and the draw.
@Suite struct MysteryBountyTests {
    typealias Group = MysteryBounty.EnvelopeGroup

    @Test func ninePlayersAtFiveDollarsGetOneBigTwoMiddlingAndSixSmall() {
        #expect(MysteryBounty.envelopes(players: 9, bountyCents: 500) == [1_500, 600, 600, 300, 300, 300, 300, 300, 300])
        #expect(MysteryBounty.groups(MysteryBounty.envelopes(players: 9, bountyCents: 500)) ==
            [Group(cents: 1_500, count: 1), Group(cents: 600, count: 2), Group(cents: 300, count: 6)])
    }

    @Test func aTenDollarBountyDealsInTwoFiftyUnits() {
        #expect(MysteryBounty.envelopes(players: 9, bountyCents: 1_000) == [4_000, 1_000, 1_000, 500, 500, 500, 500, 500, 500])
    }

    @Test func thirtyPlayersGetThreeBigEnvelopes() {
        #expect(MysteryBounty.groups(MysteryBounty.envelopes(players: 30, bountyCents: 500)) ==
            [Group(cents: 1_700, count: 3), Group(cents: 600, count: 6), Group(cents: 300, count: 21)])
    }

    @Test func noBountyOrNoPlayersMeansNoEnvelopes() {
        #expect(MysteryBounty.envelopes(players: 9, bountyCents: 0) == [])
        #expect(MysteryBounty.envelopes(players: 0, bountyCents: 500) == [])
        #expect(MysteryBounty.envelopes(players: -3, bountyCents: 500) == [])
    }

    @Test func aBountyTooSmallToSplitGivesEveryEnvelopeTheBounty() {
        #expect(MysteryBounty.envelopes(players: 9, bountyCents: 1) == Array(repeating: 1, count: 9))
    }

    @Test func everyDealAddsUpToPlayersTimesTheBountyOneEnvelopeEach() {
        let bounties: [Int64] = [1, 2, 3, 7, 25, 99, 100, 250, 333, 500, 707, 1_000, 1_250, 2_000, 2_500, 10_000, 123_456]
        for players in 1...30 {
            for bounty in bounties {
                let envelopes = MysteryBounty.envelopes(players: players, bountyCents: bounty)
                let context = "\(players) players at \(bounty): \(envelopes)"
                #expect(envelopes.count == players, "\(context)")
                #expect(envelopes.reduce(0, +) == Int64(players) * bounty, "\(context)")
                #expect(envelopes == envelopes.sorted(by: >), "\(context)")
                #expect(envelopes.allSatisfy { $0 > 0 }, "\(context)")
            }
        }
    }

    @Test func bigEnvelopesAreFewAndSmallOnesMany() {
        for players in 5...30 {
            for bounty: Int64 in [100, 500, 1_000, 2_000, 2_500] {
                let envelopes = MysteryBounty.envelopes(players: players, bountyCents: bounty)
                let context = "\(players) players at \(bounty): \(envelopes)"
                let biggest = envelopes[0]
                let smallest = envelopes[envelopes.count - 1]
                #expect(biggest >= 3 * smallest, "\(context)")
                #expect(envelopes.filter { $0 == smallest }.count > envelopes.filter { $0 == biggest }.count, "\(context)")
                #expect(smallest < bounty, "the small ones are worth less than a bounty: \(context)")
            }
        }
    }

    @Test func whatIsLeftIsTheDealLessOneEnvelopePerAmountDrawn() {
        let deal: [Int64] = [1_500, 600, 600, 300, 300]
        #expect(MysteryBounty.remaining(deal, drawn: [600, 300]) == [1_500, 600, 300])
        #expect(MysteryBounty.remaining(deal, drawn: []) == deal)
        #expect(MysteryBounty.remaining(deal, drawn: [999]) == deal)
    }

    @Test func theEnvelopesLeftAreTheDealLessTheOnesDrawnWhileTheFieldStaysTheSame() {
        let deal = MysteryBounty.envelopes(players: 9, bountyCents: 500)
        #expect(MysteryBounty.left(players: 9, bountyCents: 500, drawn: [1_500, 300]) == MysteryBounty.remaining(deal, drawn: [1_500, 300]))
        #expect(MysteryBounty.left(players: 9, bountyCents: 500, drawn: []) == deal)
    }

    @Test func aPlayerJoiningAfterADrawLeavesExactlyTheMoneyNotYetDrawn() {
        let left = MysteryBounty.left(players: 10, bountyCents: 500, drawn: [1_500])
        #expect(left == [1_500, 400, 400, 200, 200, 200, 200, 200, 200])
        #expect(left.reduce(0, +) == 10 * 500 - 1_500)
    }

    @Test func aLateEntryAddsOneEnvelopeOfItsBountyAndDealsNothingAgain() {
        let left = MysteryBounty.left(players: 9, bountyCents: 500, drawn: [1_500], late: [500])
        #expect(left == [600, 600, 500, 300, 300, 300, 300, 300, 300])
        #expect(left.reduce(0, +) == 10 * 500 - 1_500)
        #expect(MysteryBounty.left(players: 9, bountyCents: 500, drawn: [1_500, 500], late: [500, 0]) ==
            [600, 600, 300, 300, 300, 300, 300, 300])
        #expect(MysteryBounty.lateEnvelopes([500, 0, 700, -5]) == [700, 500])
    }

    @Test func aPoolDrawnPastWhatIsInItLeavesNothing() {
        #expect(MysteryBounty.left(players: 2, bountyCents: 500, drawn: [1_500]) == [0])
        #expect(MysteryBounty.left(players: 1, bountyCents: 500, drawn: [1_500]) == [])
        #expect(MysteryBounty.left(players: 9, bountyCents: 0, drawn: [1_500]) == [])
    }

    @Test func theSameSeedDrawsTheSameEnvelopesAndAnEmptyPoolDrawsNothing() {
        let deal = MysteryBounty.envelopes(players: 9, bountyCents: 500)
        func drawAll(_ seed: UInt64) -> [Int64] {
            var random = SeededRandom(seed: seed)
            var left = deal
            return deal.map { _ in
                let cents = MysteryBounty.draw(left, using: &random)!
                left = MysteryBounty.remaining(left, drawn: [cents])
                return cents
            }
        }
        #expect(drawAll(35) == drawAll(35))
        #expect(drawAll(7).sorted() == deal.sorted())
        var random = SeededRandom(seed: 1)
        #expect(MysteryBounty.draw([], using: &random) == nil)
    }

    @Test func eachEnvelopeIsAsLikelyAsTheNext() {
        let deal = MysteryBounty.envelopes(players: 9, bountyCents: 500)
        var random = SeededRandom(seed: 2026)
        let draws = 90_000
        var counts: [Int64: Int] = [:]
        for _ in 0..<draws { counts[MysteryBounty.draw(deal, using: &random)!, default: 0] += 1 }
        let perEnvelope = Double(draws) / Double(deal.count)
        for (cents, envelopes) in [(Int64(1_500), 1.0), (600, 2.0), (300, 6.0)] {
            #expect(abs(Double(counts[cents]!) - perEnvelope * envelopes) <= perEnvelope * envelopes * 0.05, "\(cents)")
        }
    }
}
