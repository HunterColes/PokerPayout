// Ports tools-feature's table/DealMathTest.kt (seeded SplitMix in place of Kotlin's Random).
import Testing
@testable import PokerPayoutKit

@Suite struct DealMathTests {
    private func near(_ a: Double, _ b: Double, _ epsilon: Double = 1e-9) -> Bool { abs(a - b) < epsilon }

    @Test func headsUpIcmIsEachPlayersChanceOf1stTimesTheGapPlus2nd() {
        let ev = Icm.expectedPrizes(stacks: [3_000, 1_000], prizes: [10_000, 5_000])
        #expect(near(ev[0], 8_750) && near(ev[1], 6_250))
        #expect(DealMath.deal(stacks: [3_000, 1_000], prizes: [10_000, 5_000]).icm == [8_750, 6_250])
    }

    @Test func threeHandedIcmMatchesTheHandWorkedExample() {
        let ev = Icm.expectedPrizes(stacks: [5_000, 3_000, 2_000], prizes: [5_000, 3_000, 2_000])
        #expect(near(ev[0], 5_000.0 / 2 + 3_000.0 * 19 / 56 + 2_000.0 * 9 / 56))
        #expect(near(ev[1], 3_275))
        #expect(near(ev[2], 1_000 + 3_000.0 * 2 / 7 + 2_000.0 * 18 / 35))
        #expect(DealMath.deal(stacks: [5_000, 3_000, 2_000], prizes: [5_000, 3_000, 2_000]).icm == [3_839, 3_275, 2_886])
    }

    @Test func icmAgreesWithEveryFinishingOrderWorkedOutOneByOne() {
        var random = SplitMix(seed: 20_261_008)
        for _ in 0..<300 {
            let players = Int(random.next() % 5) + 2
            let stacks = (0..<players).map { _ in Int64(random.next() % 19_999) + 1 }
            let prizes = descending(&random, players)
            let ev = Icm.expectedPrizes(stacks: stacks, prizes: prizes)
            let brute = bruteForce(stacks, prizes)
            for i in stacks.indices { #expect(near(ev[i], brute[i], 1e-6)) }
        }
    }

    @Test func winnerTakesAllMakesIcmAChipChop() {
        let deal = DealMath.deal(stacks: [5_000, 3_000, 2_000], prizes: [10_000, 0, 0])
        #expect(deal.icm == [5_000, 3_000, 2_000])
        #expect(deal.icm == deal.chipChop)
    }

    @Test func theChipChopGivesEveryoneTheSmallestPrizeThenTheRestByChips() {
        let deal = DealMath.deal(stacks: [5_000, 3_000, 2_000], prizes: [5_000, 3_000, 2_000])
        #expect(deal.floorCents == 2_000)
        #expect(deal.chipChop == [4_000, 3_200, 2_800])
    }

    @Test func equalStacksSplitEvenlyTheOddCentToTheFirstListed() {
        let deal = DealMath.deal(stacks: [1_000, 1_000, 1_000], prizes: [5_000, 3_000, 2_000])
        #expect(deal.icm == [3_334, 3_333, 3_333])
        #expect(deal.chipChop == [3_334, 3_333, 3_333])
    }

    @Test func savingSomeForTheWinnerTakesItOff1stAndSharesTheRest() {
        let deal = DealMath.deal(stacks: [5_000, 3_000, 2_000], prizes: [5_000, 3_000, 2_000], forWinnerCents: 1_000)
        #expect(deal.splitCents == 9_000 && deal.forWinnerCents == 1_000 && deal.icm.reduce(0, +) == 9_000)
        #expect(deal.chipChop == [3_500, 2_900, 2_600])
        let ev = Icm.expectedPrizes(stacks: [5_000, 3_000, 2_000], prizes: [4_000, 3_000, 2_000])
        for (player, cents) in deal.icm.enumerated() { #expect(abs(Double(cents) - ev[player]) < 1) }
    }

    @Test func aBigEnoughChipLeaderGetsMoreThan1stByChipChopNeverByIcm() {
        let deal = DealMath.deal(stacks: [9_800, 100, 100], prizes: [5_000, 3_000, 2_000])
        #expect(deal.chipChop[0] == 5_920)
        #expect(deal.icm[0] < 5_000)
    }

    @Test func placesPastThePrizesPayNothing() {
        let deal = DealMath.deal(stacks: [4_000, 3_000, 2_000, 1_000], prizes: [5_000, 3_000, 2_000])
        #expect(deal.floorCents == 0)
        #expect(deal.chipChop == [4_000, 3_000, 2_000, 1_000])
        #expect(deal.icm.reduce(0, +) == 10_000)
    }

    @Test func whatStopsADeal() {
        let prizes: [Int64] = [5_000, 3_000, 2_000]
        #expect(DealMath.problem(stacks: [5_000, nil, 2_000], prizes: prizes, forWinnerCents: 0) == .missingChips)
        #expect(DealMath.problem(stacks: [5_000, 0, 2_000], prizes: prizes, forWinnerCents: 0) == .missingChips)
        #expect(DealMath.problem(stacks: [1, 2, 3], prizes: [0, 0, 0], forWinnerCents: 0) == .noPrizes)
        #expect(DealMath.problem(stacks: [1, 2, 3], prizes: [5_000, 2_000, 3_000], forWinnerCents: 0) == .prizesGoUp(place: 3))
        #expect(DealMath.problem(stacks: [1, 2, 3], prizes: prizes, forWinnerCents: 2_001) == .tooMuchForWinner(maxCents: 2_000))
        #expect(DealMath.problem(stacks: [1, 2, 3], prizes: prizes, forWinnerCents: 2_000) == nil)
        #expect(DealMath.maxForWinner(prizes) == 2_000)
    }

    @Test func everyDealAddsUpToTheCentStaysBetweenTheSmallestPrizeAnd1stAndFollowsTheStacks() {
        var random = SplitMix(seed: 20_261_008)
        for _ in 0..<3_000 {
            let players = Int(random.next() % 9) + 2
            let stacks = (0..<players).map { _ in Int64(random.next() % 1_999_999) + 1 }
            let prizes = descending(&random, players)
            let forWinner = Int64(random.next() % UInt64(DealMath.maxForWinner(prizes) + 1))
            let deal = DealMath.deal(stacks: stacks, prizes: prizes, forWinnerCents: forWinner)
            let shared = [prizes[0] - forWinner] + prizes.dropFirst()
            #expect(deal.splitCents == shared.reduce(0, +))
            #expect(deal.icm.reduce(0, +) == deal.splitCents)
            #expect(deal.chipChop.reduce(0, +) == deal.splitCents)
            for cents in deal.icm { #expect(cents >= shared.min()! && cents <= shared.max()!) }
            for cents in deal.chipChop { #expect(cents >= shared.min()!) }
            for split in [deal.icm, deal.chipChop] {
                for a in stacks.indices { for b in stacks.indices where stacks[b] < stacks[a] { #expect(split[a] >= split[b]) } }
            }
        }
    }

    /// One prize per player, 1st first, never going up; the lower places may pay nothing.
    private func descending(_ random: inout SplitMix, _ players: Int) -> [Int64] {
        let prizes = (0..<players).map { _ in Int64(random.next() % 100_000) }.sorted(by: >)
        return prizes.reduce(0, +) == 0 ? [1] + prizes.dropFirst() : prizes
    }

    /// Malmuth-Harville the slow way: every finishing order, its chance, its prizes.
    private func bruteForce(_ stacks: [Int64], _ prizes: [Int64]) -> [Double] {
        var ev = [Double](repeating: 0, count: stacks.count)
        func walk(_ order: [Int], _ chance: Double) {
            if order.count == stacks.count {
                for (place, player) in order.enumerated() { ev[player] += chance * Double(place < prizes.count ? prizes[place] : 0) }
                return
            }
            let left = stacks.indices.filter { !order.contains($0) }
            let chips = Double(left.reduce(0) { $0 + stacks[$1] })
            for player in left { walk(order + [player], chance * Double(stacks[player]) / chips) }
        }
        walk([], 1)
        return ev
    }
}
