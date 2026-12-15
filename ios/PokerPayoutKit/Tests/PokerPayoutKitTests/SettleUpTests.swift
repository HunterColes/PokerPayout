// Ports core/src/test/.../domain/settle/MinimumPaymentsTest.kt, SettleUpUseCaseTest.kt and
// property/SettleUpPropertiesTest.kt. Its last property ("any finished night settles square") drives
// Android's BankNight script generator; here SettleUpUseCaseTests' random nights check the same thing.
import Testing
@testable import PokerPayoutKit

/// Balances 1, 2, 3… in dollars, in that order.
private func balances(_ dollars: Int64...) -> [Balance] {
    dollars.enumerated().map { Balance($0.offset + 1, $0.element * 100) }
}

private func text(_ transfer: Transfer) -> String { "\(transfer.fromId) pays \(transfer.toId) \(transfer.amountCents / 100)" }

/// Every party ends at 0, to the cent: only parties owed money are paid, only parties owing pay, and
/// nobody is ever paid more than owed or pays more than owes.
private func checkSquares(_ what: String, _ nets: [Balance], _ payments: [Transfer]) {
    var net: [Int: Int64] = [:]
    for balance in nets { net[balance.id] = balance.cents }
    var received: [Int: Int64] = [:]
    var paid: [Int: Int64] = [:]
    for transfer in payments {
        #expect(transfer.amountCents > 0, "\(what): \(transfer)")
        #expect(net[transfer.fromId]! < 0, "\(what): only who owes pays (\(transfer))")
        #expect(net[transfer.toId]! > 0, "\(what): only who is owed is paid (\(transfer))")
        received[transfer.toId, default: 0] += transfer.amountCents
        paid[transfer.fromId, default: 0] += transfer.amountCents
        #expect(received[transfer.toId]! <= net[transfer.toId]!, "\(what): \(transfer) overpays")
        #expect(paid[transfer.fromId]! <= -net[transfer.fromId]!, "\(what): \(transfer) overcharges")
    }
    for (id, cents) in net {
        #expect((received[id] ?? 0) - (paid[id] ?? 0) == cents, "\(what): \(id) isn't square")
    }
}

/// The fewest payments by search over the payments themselves, independent of the subset search.
private func bruteForce(_ balances: [Int64]) -> Int {
    var open = balances
    func search(_ from: Int) -> Int {
        var first = from
        while first < open.count && open[first] == 0 { first += 1 }
        if first == open.count { return 0 }
        var best = Int.max
        for other in (first + 1)..<open.count {
            if open[other] == 0 || (open[other] > 0) == (open[first] > 0) { continue }
            let before = open[other]
            open[other] += open[first]
            let moved = open[first]
            open[first] = 0
            best = min(best, 1 + search(first + 1))
            open[first] = moved
            open[other] = before
        }
        return best
    }
    return search(0)
}

/// The most zero-sum groups, by trying every way to split the parties (a second, slower oracle).
private func mostZeroSumGroups(_ balances: [Int64]) -> Int {
    let all = (1 << balances.count) - 1
    let sums = (0...all).map { mask in balances.indices.reduce(Int64(0)) { mask & (1 << $1) != 0 ? $0 + balances[$1] : $0 } }
    var best = [Int](repeating: 0, count: all + 1)
    for mask in 1...all {
        guard sums[mask] == 0 else { best[mask] = -1; continue }
        let lowest = mask & -mask
        var most = 1
        var sub = (mask - 1) & mask
        while sub > 0 {
            let rest = mask ^ sub
            if sub & lowest != 0 && sums[sub] == 0 && best[rest] > 0 { most = max(most, 1 + best[rest]) }
            sub = (sub - 1) & mask
        }
        best[mask] = most
    }
    return best[all]
}

private let round: [Int64] = [500, 1_000, 2_000, 2_500, 4_000, 5_000]

/// `parties` balances in whole cents adding up to 0: either any amount up to $200 or `step` multiples,
/// with some parties square.
private func randomBalances(_ random: inout SeededRandom, parties: Int, step: Int64 = 0, maxSteps: Int64 = 0) -> [Balance] {
    if parties < 2 { return [Balance(1, 0)] }
    var amounts: [Int64] = (0..<(parties - 1)).map { _ in
        if random.int(0..<6) == 0 { return 0 }
        if step > 0 { return step * Int64.random(in: -maxSteps...maxSteps, using: &random) }
        if random.bool() { return round.randomElement(using: &random)! * (random.bool() ? 1 : -1) }
        return Int64.random(in: -20_000...20_000, using: &random)
    }
    amounts.append(-amounts.reduce(0, +))
    return amounts.shuffled(using: &random).enumerated().map { Balance($0.offset + 1, $0.element) }
}

/// `size` non-zero balances adding up to 0.
private func randomGroup(_ random: inout SeededRandom, size: Int) -> [Int64] {
    while true {
        let amounts = (0..<(size - 1)).map { _ in Int64.random(in: -5_000...5_000, using: &random) }
        let last = -amounts.reduce(0, +)
        if last != 0 && !amounts.contains(0) { return amounts + [last] }
    }
}

@Suite struct MinimumPaymentsTests {
    // Cases you can check by hand

    @Test func theGreedyPassesCounterexampleTakes3Not4() throws {
        // +5 +4 −4 −3 −2: the 4 pays the 4, and the 3 and the 2 pay the 5. Greedy needs 4.
        let nets = balances(5, 4, -4, -3, -2)
        #expect(try MinimumPayments.greedy(nets).count == 4)
        #expect(try MinimumPayments.of(nets).map(text) == ["3 pays 2 4", "4 pays 1 3", "5 pays 1 2"])
    }

    @Test func pairsThatCancelPayEachOther() throws {
        #expect(try MinimumPayments.of(balances(10, -7, 7, -10)).map(text) == ["4 pays 1 10", "2 pays 3 7"])
    }

    @Test func oneWinnerIsPaidByEveryLoserOnceEach() throws {
        #expect(try MinimumPayments.of(balances(-20, -15, 75, -40)).map(text) == ["4 pays 3 40", "1 pays 3 20", "2 pays 3 15"])
    }

    @Test func everyoneSquarePaysNobodyAndAmountsKeepTheirCents() throws {
        #expect(try MinimumPayments.of([Balance(1, 0), Balance(2, 0)]).isEmpty)
        #expect(try MinimumPayments.of([]).isEmpty)
        #expect(try MinimumPayments.of([Balance(1, 1_283), Balance(2, -1_998), Balance(3, 715)])
            == [Transfer(fromId: 2, toId: 1, amountCents: 1_283), Transfer(fromId: 2, toId: 3, amountCents: 715)])
    }

    @Test func balancesThatDontAddUpToZeroAreRefused() {
        #expect(throws: MinimumPayments.Unbalanced(totalCents: 1)) { try MinimumPayments.of([Balance(1, 100), Balance(2, -99)]) }
    }

    @Test func theSameBalancesAlwaysGiveTheSameList() throws {
        let nets = balances(30, -10, -10, -10, 25, -25, 5, -5)
        #expect(try MinimumPayments.of(nets) == MinimumPayments.of(nets))
        // Eight parties in three groups: {+30 −10 −10 −10}, {+25 −25}, {+5 −5}
        #expect(try MinimumPayments.of(nets).count == 5)
    }

    // Against a brute force

    @Test func smallCasesTakeExactlyTheFewestPaymentsABruteForceFinds() throws {
        var random = SeededRandom(seed: 20_261_008)
        for run in 0..<1_500 {
            let nets = randomBalances(&random, parties: random.int(2..<9))
            let fewest = try MinimumPayments.of(nets)
            checkSquares("run \(run) \(nets)", nets, fewest)
            #expect(fewest.count == bruteForce(nets.map(\.cents).filter { $0 != 0 }), "run \(run) \(nets)")
        }
    }

    @Test func casesBuiltFromGroupsThatEachAddUpToZeroFindEveryGroup() throws {
        // k parties in g zero-sum groups need k − g; random balances rarely have groups, so build them
        var random = SeededRandom(seed: 20_261_009)
        var beatGreedy = 0
        let runs = 1_500
        for run in 0..<runs {
            let groups = (0..<random.int(1..<4)).map { _ in randomGroup(&random, size: random.int(2..<4)) }
            let nets = groups.flatMap { $0 }.shuffled(using: &random).enumerated().map { Balance($0.offset + 1, $0.element) }
            let fewest = try MinimumPayments.of(nets)
            checkSquares("run \(run) \(nets)", nets, fewest)
            #expect(fewest.count == bruteForce(nets.map(\.cents)), "run \(run) \(nets)")
            #expect(fewest.count <= nets.count - groups.count, "run \(run) \(nets)")
            if try fewest.count < MinimumPayments.greedy(nets).count { beatGreedy += 1 }
        }
        // The point of the search: on these, the greedy pass often needs more
        #expect(beatGreedy > runs / 10, "only \(beatGreedy) of \(runs) beat the greedy pass")
    }

    // Over random balances, any size

    @Test func randomBalancesSquareEveryoneInNoMorePaymentsThanTheGreedyPass() throws {
        var random = SeededRandom(seed: 20_261_010)
        for run in 0..<2_000 {
            let nets = randomBalances(&random, parties: random.int(1..<17))
            let fewest = try MinimumPayments.of(nets)
            let greedy = try MinimumPayments.greedy(nets)
            checkSquares("run \(run)", nets, fewest)
            checkSquares("run \(run), greedy", nets, greedy)
            #expect(fewest.count <= greedy.count, "run \(run): \(fewest.count) > greedy \(greedy.count)")
            let moving = nets.filter { $0.cents != 0 }.count
            #expect(fewest.count <= max(moving - 1, 0), "run \(run)")
            if moving <= MinimumPayments.exactMaxParties {
                #expect(try MinimumPayments.exact(nets) == fewest, "run \(run)")
            } else {
                #expect(greedy == fewest, "run \(run): above the exact limit, the greedy pass")
            }
        }
    }

    @Test func theExactSearchAtItsLimitWithRoundHomeGameAmounts() throws {
        // Eleven parties (ten players and the Bank) in $5 steps: plenty of zero-sum groups to find
        var random = SeededRandom(seed: 20_261_011)
        for run in 0..<200 {
            let nets = randomBalances(&random, parties: MinimumPayments.exactMaxParties, step: 500, maxSteps: 12)
            let fewest = try MinimumPayments.of(nets)
            checkSquares("run \(run)", nets, fewest)
            #expect(try fewest.count <= MinimumPayments.greedy(nets).count, "run \(run)")
            let moving = nets.map(\.cents).filter { $0 != 0 }
            #expect(fewest.count == moving.count - mostZeroSumGroups(moving), "run \(run)")
        }
    }
}

@Suite struct SettleUpPropertiesTests {
    /// 2 to 14 parties, the last squaring the rest.
    static func randomBalances(_ random: inout SeededRandom, ids: (Int) -> Int = { $0 + 1 }, scale: Int64 = 1) -> [Balance] {
        let amounts = (0..<random.int(1..<14)).map { _ in Int64.random(in: -50_000...50_000, using: &random) }
        return (amounts + [-amounts.reduce(0, +)]).enumerated().map { Balance(ids($0.offset), $0.element * scale) }
    }

    @Test func theSameBalancesInBiggerMoneySettleInTheSamePaymentsScaled() throws {
        var random = SeededRandom(seed: 2026_1008_51)
        for _ in 0..<2_000 {
            let seed = random.next()
            let scale = Int64.random(in: 2...1_000, using: &random)
            var a = SeededRandom(seed: seed)
            var b = SeededRandom(seed: seed)
            let small = try MinimumPayments.of(Self.randomBalances(&a))
            let big = try MinimumPayments.of(Self.randomBalances(&b, scale: scale))
            #expect(big == small.map { Transfer(fromId: $0.fromId, toId: $0.toId, amountCents: $0.amountCents * scale) }, "x\(scale)")
        }
    }

    @Test func idsAreOnlyLabels() throws {
        var random = SeededRandom(seed: 2026_1008_52)
        for _ in 0..<2_000 {
            let seed = random.next()
            let offset = random.int(1..<1_001)
            var a = SeededRandom(seed: seed)
            let plainBalances = Self.randomBalances(&a)
            let count = plainBalances.count
            // New ids, the other way round: the first seat gets the biggest
            let renumber = { (seat: Int) in offset + (count - seat) * 7 }
            var b = SeededRandom(seed: seed)
            let renumbered = try MinimumPayments.of(Self.randomBalances(&b, ids: renumber))
            let expected = try MinimumPayments.of(plainBalances).map {
                Transfer(fromId: renumber($0.fromId - 1), toId: renumber($0.toId - 1), amountCents: $0.amountCents)
            }
            #expect(renumbered == expected)
        }
    }

    @Test func aPartyAlreadySquareChangesNobodysPayments() throws {
        var random = SeededRandom(seed: 2026_1008_53)
        for _ in 0..<2_000 {
            let plain = Self.randomBalances(&random)
            #expect(try MinimumPayments.of(plain + [Balance(999, 0)]) == MinimumPayments.of(plain))
        }
    }
}

@Suite struct SettleUpUseCaseTests {
    /// 4 players, $20 buy-in, $5 food, $5 bounty; 2:1 over 2 places by $1. Player 1 wins.
    let money = MoneySettings(buyInCents: 2_000, foodCents: 500, bountyCents: 500, rebuyCents: 1_000, addOnCents: 0)

    func night(_ players: [BankPlayer], order: [Int] = [4, 3, 2]) -> SettleUp? {
        let settlement = settle(players: players, eliminationOrder: order, money: money, weights: [2, 1], rounding: .oneDollar)
        return SettleUp.of(settlement, players: players, money: money)
    }

    func players(boughtIn: Bool, paidOut: Bool = false) -> [BankPlayer] {
        [
            BankPlayer(id: 1, boughtIn: boughtIn, paidOut: paidOut),
            BankPlayer(id: 2, boughtIn: boughtIn, paidOut: paidOut, eliminatedBy: 1),
            BankPlayer(id: 3, boughtIn: boughtIn, paidOut: paidOut, eliminatedBy: 1),
            BankPlayer(id: 4, boughtIn: boughtIn, paidOut: paidOut, eliminatedBy: 2),
        ]
    }

    @Test func nothingToSettleUntilThereIsAChampion() {
        #expect(night(players(boughtIn: false), order: [4, 3]) == nil)
    }

    @Test func everyonePaidInSoTheBankPaysEachWinnerWhatTheyWon() throws {
        // Pool $80: 1st $53, 2nd $27. Bounties: 1 takes 2 and 3 ($10) and keeps their own ($5); 2 takes 4 ($5).
        let result = try #require(night(players(boughtIn: true)))
        #expect(result.balancesCents == [Balance(1, 6_800), Balance(2, 3_200), Balance(3, 0), Balance(4, 0), Balance(SettleUp.bankId, -10_000)])
        #expect(result.transfers == [
            Transfer(fromId: SettleUp.bankId, toId: 1, amountCents: 6_800),
            Transfer(fromId: SettleUp.bankId, toId: 2, amountCents: 3_200),
        ])
    }

    @Test func nobodyPaidInSoThePlayersPayEachOtherAndTheBankGetsTheFood() throws {
        let result = try #require(night(players(boughtIn: false)))
        // Everyone owes their $30 entry; the Bank, holding nothing, is owed the $20 food
        #expect(result.balancesCents == [Balance(1, 3_800), Balance(2, 200), Balance(3, -3_000), Balance(4, -3_000), Balance(SettleUp.bankId, 2_000)])
        #expect(result.transfers.count == 4, "no group of them adds up to 0, so 5 parties need 4")
        #expect(result.transfers.filter { $0.toId == SettleUp.bankId }.reduce(0) { $0 + $1.amountCents } == 2_000)
    }

    @Test func everyonePaidInAndPaidOutIsSquare() throws {
        let result = try #require(night(players(boughtIn: true, paidOut: true)))
        #expect(result.isSquare)
        #expect(result.balancesCents.allSatisfy { $0.cents == 0 })
    }

    @Test func rebuysArePaidWhenRecordedSoTheBankHoldsThem() throws {
        let withRebuy = players(boughtIn: true).map { player in
            var player = player
            if player.id == 3 { player.rebuyPricesCents = [1_000] }
            return player
        }
        // Pool $90 now: 1st $60, 2nd $30; the Bank holds $130, keeps $20 food and pays $110
        #expect(try #require(night(withRebuy)).balance(SettleUp.bankId) == -11_000)
    }

    @Test func randomNightsBalanceToZeroAndTheBankAlwaysEndsWithTheFoodMoney() throws {
        var random = SeededRandom(seed: 20_261_009)
        for run in 0..<500 {
            let count = random.int(2..<11)
            let players = (1...count).map { id in
                let eliminator = random.int(1..<(count + 1))
                let credited = random.bool()
                return BankPlayer(
                    id: id, boughtIn: random.bool(), paidOut: random.int(0..<4) == 0,
                    eliminatedBy: eliminator != id && credited ? eliminator : nil,
                    rebuyPricesCents: Array(repeating: 1_000, count: random.int(0..<3))
                )
            }
            let order = Array(Array(1...count).shuffled(using: &random).dropFirst())
            let settlement = settle(players: players, eliminationOrder: order, money: money, weights: [3, 2, 1], rounding: .oneDollar)
            let result = try #require(SettleUp.of(settlement, players: players, money: money), "run \(run)")
            #expect(result.balancesCents.reduce(0) { $0 + $1.cents } == 0, "run \(run)")
            // What the Bank took in and paid out, then the settle-up: it ends holding the food money
            let moved = result.transfers.reduce(Int64(0)) { total, transfer in
                transfer.toId == SettleUp.bankId ? total + transfer.amountCents
                    : transfer.fromId == SettleUp.bankId ? total - transfer.amountCents : total
            }
            #expect(settlement.paidInCents - settlement.paidOutCents + moved == settlement.pool.foodCents, "run \(run)")
            #expect(try result.transfers.count <= MinimumPayments.greedy(result.balancesCents).count, "run \(run)")
        }
    }
}
