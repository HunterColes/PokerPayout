// Ports core/src/test/.../domain/SettleTournamentUseCaseTest.kt, BountyModesTest.kt (the settlement
// cases; ProgressiveBounty's own are in BountyTests), HouseRakeTest.kt's settle-up example,
// LateEntriesTest.kt and PurchaseWindowTest.kt. The random sweeps check the same properties over their
// own seeded draws (see TestSupport).
import Testing
@testable import PokerPayoutKit

let settle = SettleTournament()

func money(buyIn: Int64, food: Int64 = 0, bounty: Int64 = 0, rebuy: Int64 = 0, addOn: Int64 = 0, mode: BountyMode = .standard) -> MoneySettings {
    MoneySettings(buyInCents: buyIn, foodCents: food, bountyCents: bounty, rebuyCents: rebuy, addOnCents: addOn, bountyMode: mode)
}

extension Settlement {
    func byId(_ id: Int) -> PlayerSettlement { forPlayer(id)! }

    var bountyWinnings: Int64 {
        players.reduce(0) { $0 + $1.knockoutBountyCents + $1.kingsBountyCents + $1.unclaimedBountyCents }
    }
}

extension RandomNumberGenerator {
    mutating func pick<T>(_ options: T...) -> T { options[Int.random(in: 0..<options.count, using: &self)] }
    mutating func bool() -> Bool { Bool.random(using: &self) }
    mutating func int(_ range: Range<Int>) -> Int { Int.random(in: range, using: &self) }
}

@Suite struct SettleTournamentTests {
    @Test func placesKnockoutBountiesAndTheChampionsBounties() {
        // 4 players, $100 buy-in, $10 bounty, 3:2:1. Player 1 knocks out 4, player 2 knocks out 1,
        // player 3 goes out with nobody credited.
        let players = [BankPlayer(id: 1, eliminatedBy: 2), BankPlayer(id: 2), BankPlayer(id: 3), BankPlayer(id: 4, eliminatedBy: 1)]
        let result = settle(players: players, eliminationOrder: [4, 1, 3], money: money(buyIn: 10_000, bounty: 1_000), weights: [3, 2, 1], rounding: .oneDollar)

        #expect(result.championId == 2)
        // $400 pool: 2nd 133.33 -> $133, 3rd 66.67 -> $67, 1st $200
        #expect([2, 1, 3, 4].map { result.byId($0).prizeCents } == [20_000, 6_700, 13_300, 0])
        #expect(result.byId(1).knockouts == 1)
        #expect(result.byId(1).knockoutBountyCents == 1_000)
        #expect(result.byId(2).knockoutBountyCents == 1_000)
        #expect(result.byId(2).kingsBountyCents == 1_000)
        // Player 3's bounty had no taker; the champion collects it
        #expect(result.byId(2).unclaimedBountyCents == 1_000)
        #expect(result.byId(2).winningsCents == 23_000)
        #expect(result.assignedCents == 44_000)
        #expect(result.assignedCents == result.pool.payableCents)
    }

    @Test func netPayIsWinningsMinusEverythingPaidInAndSumsToMinusTheFoodPool() {
        let players = [
            BankPlayer(id: 1, boughtIn: true, rebuys: 1),
            BankPlayer(id: 2, boughtIn: true, addOns: 1, eliminatedBy: 1),
            BankPlayer(id: 3, boughtIn: true, eliminatedBy: 1),
            BankPlayer(id: 4, boughtIn: true, eliminatedBy: 1),
        ]
        let result = settle(
            players: players, eliminationOrder: [4, 3, 2],
            money: money(buyIn: 10_000, food: 2_000, bounty: 1_000, rebuy: 5_000, addOn: 2_500), weights: [3, 2, 1], rounding: .oneDollar
        )
        // P1: 238 + 3 KOs x 10 + 10 king's bounty - (130 + 50) = 98
        #expect(result.players.map(\.netCents) == [9_800, 300, -5_100, -13_000])
        #expect(result.players.reduce(0) { $0 + $1.netCents } == -result.pool.foodCents)
        #expect(result.paidInCents == 4 * 13_000 + 5_000 + 2_500)
    }

    @Test func nothingIsAssignedTwiceWhenStaleDataCreditsAKnockoutOfTheChampion() {
        let players = [BankPlayer(id: 1, eliminatedBy: 2), BankPlayer(id: 2, eliminatedBy: 1)]
        let result = settle(players: players, eliminationOrder: [2, 1], money: money(buyIn: 1_000, bounty: 500), weights: [1], rounding: .oneDollar)
        #expect(result.championId == 1)
        #expect(result.assignedCents == result.pool.payableCents)
    }

    @Test func rebuysAndAddOnsCountAtThePriceEachWasBoughtAt() {
        // PP-085: one $10 rebuy, then the amount went to $15 and player 2 rebought twice
        let players = [
            BankPlayer(id: 1, boughtIn: true, rebuyPricesCents: [1_000]),
            BankPlayer(id: 2, boughtIn: true, rebuyPricesCents: [1_500, 1_500], addOnPricesCents: [500]),
            BankPlayer(id: 3, boughtIn: true, eliminatedBy: 1),
        ]
        let result = settle(players: players, eliminationOrder: [3], money: money(buyIn: 2_500, rebuy: 4_000, addOn: 9_900), weights: [2, 1], rounding: .oneDollar)
        #expect(result.pool.rebuyCents == 4_000)
        #expect(result.pool.addOnCents == 500)
        #expect(result.pool.prizePoolCents == 3 * 2_500 + 4_500)
        #expect(result.byId(1).costCents == 2_500 + 1_000)
        #expect(result.byId(1).rebuyCostCents == 1_000)
        #expect(result.byId(2).costCents == 2_500 + 3_000 + 500)
        #expect(result.byId(2).addOnCostCents == 500)
        #expect(result.paidInCents == 3 * 2_500 + 4_500)
    }

    @Test func withoutRecordedPricesEveryPurchaseCostsTodaysAmount() {
        let result = settle(
            players: [BankPlayer(id: 1, rebuys: 2), BankPlayer(id: 2, addOns: 1)], eliminationOrder: [],
            money: money(buyIn: 1_000, rebuy: 700, addOn: 300), weights: [1], rounding: .oneDollar
        )
        #expect(result.pool.rebuyCents == 1_400)
        #expect(result.pool.addOnCents == 300)
    }

    /// A Bank tab driven at random.
    struct RandomTournament {
        var random: SeededRandom
        let playerCount: Int
        let money: MoneySettings
        let weights: [Int]
        let rounding: PayoutRounding
        /// Half the tournaments record a price per purchase, and change the price as they go (PP-085).
        let priced: Bool
        var players: [Int: BankPlayer]
        var order: [Int] = []

        init(_ random: inout SeededRandom) {
            playerCount = random.int(1..<31)
            money = PokerPayoutKitTests.money(
                buyIn: random.pick(0, 1, 500, 1_000, 2_000, 2_500, 1_414, 10_000, 1_000_000),
                food: random.pick(0, 500, 707, 1_000),
                bounty: random.pick(0, 0, 200, 500, 354, 1_000),
                rebuy: random.pick(0, 500, 1_000, 177, 2_000),
                addOn: random.pick(0, 500, 1_500, 999)
            )
            switch random.int(0..<3) {
            case 0: weights = PayoutPreset.allCases.randomElement(using: &random)!.weightsFor(random.int(1..<10))
            case 1: weights = (0..<random.int(1..<10)).map { _ in random.int(1..<999) }.sorted(by: >)
            default: weights = (0..<random.int(1..<10)).map { _ in random.int(1..<999) }
            }
            rounding = PayoutRounding.allCases.randomElement(using: &random)!
            priced = random.bool()
            players = Dictionary(uniqueKeysWithValues: (1...playerCount).map { ($0, BankPlayer(id: $0)) })
            self.random = SeededRandom(seed: random.next())
        }

        func settled() -> Settlement {
            settle(players: players.values.sorted { $0.id < $1.id }, eliminationOrder: order, money: money, weights: weights, rounding: rounding)
        }

        var described: String { "players=\(playerCount) \(money) weights=\(weights) \(rounding) out=\(order)" }

        private var stillIn: [Int] { players.keys.sorted().filter { !order.contains($0) } }

        private mutating func prices(_ count: Int, _ today: Int64) -> [Int64] {
            (0..<count).map { _ in random.bool() ? today : random.pick(0, 500, 999, 1_234) }
        }

        mutating func act() {
            let id = random.int(1..<(playerCount + 1))
            var player = players[id]!
            switch random.int(0..<8) {
            case 0: player.boughtIn.toggle()
            case 1:
                let n = random.int(0..<21)
                if priced { player.rebuyPricesCents = prices(n, money.rebuyCents) } else { player.rebuys = n }
            case 2:
                let n = random.int(0..<21)
                if priced { player.addOnPricesCents = prices(n, money.addOnCents) } else { player.addOns = n }
            case 3, 4:
                knockOut(id)
                return
            case 5:
                guard order.contains(id) else { return } // back in the game
                order.removeAll { $0 == id }
                player.eliminatedBy = nil
            case 6: player.paidOut.toggle()
            default:
                payEveryoneOwed(fraction: Double.random(in: 0..<1, using: &random))
                return
            }
            players[id] = player
        }

        private mutating func knockOut(_ id: Int) {
            if order.contains(id) || stillIn.count <= 1 { return }
            let credit: Int? = switch random.int(0..<4) {
            case 0: nil // "Nobody"
            case 1: order.randomElement(using: &random) // someone already out
            default: stillIn.filter { $0 != id }.randomElement(using: &random)
            }
            order.append(id)
            players[id]!.eliminatedBy = credit
        }

        private mutating func payEveryoneOwed(fraction: Double = 1) {
            for owed in settled().players where owed.winningsCents > 0 && Double.random(in: 0..<1, using: &random) < fraction {
                players[owed.playerId]!.paidOut = true
            }
        }

        mutating func finish() {
            while stillIn.count > 1 { knockOut(stillIn.randomElement(using: &random)!) }
            for id in players.keys { players[id]!.paidOut = false }
            payEveryoneOwed()
        }
    }

    static func checkInvariants(_ result: Settlement, _ context: String) {
        let payable = result.pool.payableCents
        #expect(result.paidOutCents <= payable, "paid out \(result.paidOutCents) > \(payable): \(context)")
        #expect(result.assignedCents <= payable, "assigned \(result.assignedCents) > \(payable): \(context)")
        #expect(result.players.allSatisfy { $0.winningsCents >= 0 }, "\(context)")
        if !result.payoutTable.places.isEmpty {
            #expect(result.payoutTable.totalCents == result.pool.prizePoolCents, "\(context)")
        }
        if result.isComplete { #expect(result.assignedCents == payable, "\(context)") }
        // What the players paid for purchases is what the pool holds for them
        #expect(result.players.reduce(0) { $0 + $1.rebuyCostCents } == result.pool.rebuyCents, "\(context)")
        #expect(result.players.reduce(0) { $0 + $1.addOnCostCents } == result.pool.addOnCents, "\(context)")
    }

    /// Random tournaments, played one recorded action at a time. After every action nothing is paid out
    /// beyond the pools; once every place is decided, everything owed adds up to them exactly, to the
    /// cent; with everyone paid, the paid-out total equals it; and net pays sum to minus the food pool.
    @Test func moneyIsConservedThroughRandomSequencesOfBankActions() {
        var random = SeededRandom(seed: 1_204_2026)
        for tournament in 0..<Self.tournaments {
            var sim = RandomTournament(&random)
            for step in 0..<random.int(1..<Self.maxActions) {
                sim.act()
                Self.checkInvariants(sim.settled(), "tournament \(tournament) step \(step) \(sim.described)")
            }
            sim.finish()
            let result = sim.settled()
            let context = "tournament \(tournament) finished \(sim.described)"
            Self.checkInvariants(result, context)
            #expect(result.isComplete, "\(context)")
            #expect(result.assignedCents == result.pool.payableCents, "\(context)")
            #expect(result.paidOutCents == result.pool.payableCents, "\(context)")
            #expect(result.players.reduce(0) { $0 + $1.netCents } == -result.pool.foodCents, "\(context)")
        }
    }

    static let tournaments = 2_000
    static let maxActions = 60
}

@Suite struct BountyModesTests {
    func settleNight(_ players: [BankPlayer], _ order: [Int], _ money: MoneySettings) -> Settlement {
        settle(players: players, eliminationOrder: order, money: money, weights: [1], rounding: .oneDollar)
    }

    func money(_ bounty: Int64, _ mode: BountyMode) -> MoneySettings {
        PokerPayoutKitTests.money(buyIn: 2_000, bounty: bounty, mode: mode)
    }

    // Progressive

    @Test func eachKnockoutPaysHalfTheBountyAndPutsHalfOnTheEliminatorsHead() {
        // 4 players at $5. Player 1 knocks out 4, player 2 knocks out 1 (with 1's grown bounty), then 3.
        let players = [BankPlayer(id: 1, eliminatedBy: 2), BankPlayer(id: 2), BankPlayer(id: 3, eliminatedBy: 2), BankPlayer(id: 4, eliminatedBy: 1)]
        let result = settleNight(players, [4, 1, 3], money(500, .progressive))
        #expect(result.championId == 2)
        // Player 1: $2.50 from player 4's $5, and went out carrying $7.50
        #expect(result.byId(1).knockoutBountyCents == 250)
        #expect(result.byId(1).headBountyCents == 750)
        // Player 2: $3.75 from player 1's $7.50 and $2.50 from player 3's $5; their bounty grew to $11.25
        #expect(result.byId(2).knockouts == 2)
        #expect(result.byId(2).knockoutBountyCents == 625)
        #expect(result.byId(2).headBountyCents == 1_125)
        #expect(result.byId(2).kingsBountyCents == 1_125)
        #expect(result.byId(2).unclaimedBountyCents == 0)
        #expect(result.byId(3).headBountyCents == 500)
        #expect(result.bountyMode == .progressive)
        #expect(result.bountyWinnings == result.pool.bountyCents)
        #expect(result.assignedCents == result.pool.payableCents)
    }

    @Test func aKnockoutNobodyWasCreditedWithLeavesItsBountyForTheChampion() {
        let players = [BankPlayer(id: 1), BankPlayer(id: 2), BankPlayer(id: 3, eliminatedBy: 1)]
        let result = settleNight(players, [3, 2], money(500, .progressive))
        let champion = result.byId(1)
        #expect(champion.knockoutBountyCents == 250)
        #expect(champion.kingsBountyCents == 750)
        #expect(champion.unclaimedBountyCents == 500)
        #expect(result.bountyWinnings == 1_500)
    }

    @Test func anEliminatorAlreadyOutTakesTheWholeBountyInCash() {
        let players = [BankPlayer(id: 1), BankPlayer(id: 2, eliminatedBy: 1), BankPlayer(id: 3, eliminatedBy: 2)]
        let result = settleNight(players, [2, 3], money(500, .progressive))
        #expect(result.byId(2).knockoutBountyCents == 500)
        #expect(result.byId(2).headBountyCents == 500)
        #expect(result.byId(1).knockoutBountyCents == 250)
        #expect(result.byId(1).kingsBountyCents == 750)
        #expect(result.bountyWinnings == 1_500)
    }

    @Test func beforeTheChampionIsKnownOnlyTheCashHalvesAreOwedAndHeadsShowTheBounties() {
        let players = (1...5).map { BankPlayer(id: $0, eliminatedBy: $0 == 5 ? 1 : nil) }
        let result = settleNight(players, [5], money(500, .progressive))
        #expect(result.players.map(\.headBountyCents) == [750, 500, 500, 500, 500])
        #expect(result.bountyWinnings == 250)
        #expect(result.players.reduce(0) { $0 + $1.kingsBountyCents + $1.unclaimedBountyCents } == 0)
    }

    // Mystery

    @Test func eachCreditedKnockoutWinsItsEnvelopeAndTheChampionTakesTheEnvelopesLeft() {
        #expect(MysteryBounty.envelopes(players: 4, bountyCents: 500) == [1_200, 400, 200, 200])
        let players = [
            BankPlayer(id: 1),
            BankPlayer(id: 2, eliminatedBy: 1, bountyDrawCents: 200),
            BankPlayer(id: 3), // nobody credited: no envelope drawn
            BankPlayer(id: 4, eliminatedBy: 1, bountyDrawCents: 1_200),
        ]
        let result = settleNight(players, [4, 3, 2], money(500, .mystery))
        let champion = result.byId(1)
        #expect(champion.knockouts == 2)
        #expect(champion.knockoutBountyCents == 1_400)
        #expect(result.envelopesLeft == [400, 200])
        #expect(champion.kingsBountyCents == 600)
        #expect(champion.unclaimedBountyCents == 0)
        #expect(result.bountyWinnings == 2_000)
        #expect(result.assignedCents == result.pool.payableCents)
    }

    @Test func anEnvelopeRecordedOnAKnockoutNobodyIsCreditedWithGoesBackInThePool() {
        let players = [BankPlayer(id: 1), BankPlayer(id: 2), BankPlayer(id: 3), BankPlayer(id: 4, bountyDrawCents: 1_200)]
        let result = settleNight(players, [4], money(500, .mystery))
        #expect(result.envelopesLeft == [1_200, 400, 200, 200])
        #expect(result.bountyWinnings == 0)
    }

    @Test func aSavedGameWithNoModeSettlesExactlyAsBefore() {
        let players = [BankPlayer(id: 1, eliminatedBy: 2), BankPlayer(id: 2), BankPlayer(id: 3), BankPlayer(id: 4, eliminatedBy: 1)]
        let plain = MoneySettings(buyInCents: 10_000, foodCents: 0, bountyCents: 1_000, rebuyCents: 0, addOnCents: 0)
        #expect(plain.bountyMode == .standard)
        let result = settleNight(players, [4, 1, 3], plain)
        #expect(result.byId(1).knockoutBountyCents == 1_000)
        #expect(result.byId(2).knockoutBountyCents == 1_000)
        #expect(result.byId(2).kingsBountyCents == 1_000)
        #expect(result.byId(2).unclaimedBountyCents == 1_000)
        #expect(result.players.allSatisfy { $0.headBountyCents == 1_000 })
        #expect(result.envelopesLeft.isEmpty)
    }

    // Conservation, property-style

    static func assertConsistent(_ result: Settlement, _ context: String) {
        #expect(result.assignedCents <= result.pool.payableCents, "\(context)")
        #expect(result.bountyWinnings <= result.pool.bountyCents, "\(context)")
        #expect(result.players.allSatisfy { $0.knockoutBountyCents >= 0 && $0.kingsBountyCents >= 0 && $0.headBountyCents >= 0 }, "\(context)")
        if result.bountyMode == .progressive && result.championId == nil {
            // Every bounty is on the head of someone still in, paid out in cash, or waiting for the champion
            let onHeads = result.players.filter { $0.place == nil }.reduce(0) { $0 + $1.headBountyCents }
            let waiting = result.pool.bountyCents - onHeads - result.players.reduce(0) { $0 + $1.knockoutBountyCents }
            #expect(waiting >= 0, "\(context)")
        }
    }

    /// Random nights in each mode, recorded one knockout at a time in a random order: credited to someone
    /// still in, to someone already out, or to nobody; players brought back now and then; mystery
    /// envelopes drawn from what the settlement says is left. At the end the bounties add up to the bounty
    /// pool to the cent, and the mystery pool is down to the champion's.
    @Test(arguments: BountyMode.allCases)
    func bountiesAddUpToTheBountyPoolOverRandomKnockoutOrders(_ mode: BountyMode) {
        var random = SeededRandom(seed: 35_2026 + UInt64(BountyMode.allCases.firstIndex(of: mode)!))
        for night in 0..<700 {
            let playerCount = random.int(2..<31)
            let money = money(random.pick(0, 1, 3, 200, 333, 500, 775, 1_000, 2_500), mode)
            var players = Dictionary(uniqueKeysWithValues: (1...playerCount).map { ($0, BankPlayer(id: $0)) })
            var order: [Int] = []
            func settled() -> Settlement { settleNight(players.values.sorted { $0.id < $1.id }, order, money) }
            func stillIn() -> [Int] { players.keys.sorted().filter { !order.contains($0) } }
            func knockOut(_ id: Int) {
                if order.contains(id) || stillIn().count <= 1 { return }
                let credit: Int? = switch random.int(0..<4) {
                case 0: nil
                case 1: order.randomElement(using: &random)
                default: stillIn().filter { $0 != id }.randomElement(using: &random)
                }
                // As the Bank does: a credited mystery knockout draws one of the envelopes left
                let draw = mode == .mystery && credit != nil ? MysteryBounty.draw(settled().envelopesLeft, using: &random) : nil
                order.append(id)
                players[id]!.eliminatedBy = credit
                players[id]!.bountyDrawCents = draw
            }
            for step in 0..<random.int(0..<40) {
                let id = random.int(1..<(playerCount + 1))
                if order.contains(id) && random.int(0..<4) == 0 {
                    // Back in the game: the knockout and its envelope are taken back
                    order.removeAll { $0 == id }
                    players[id]!.eliminatedBy = nil
                    players[id]!.bountyDrawCents = nil
                } else {
                    knockOut(id)
                }
                Self.assertConsistent(settled(), "\(mode) night \(night) step \(step) out=\(order)")
            }
            while stillIn().count > 1 { knockOut(stillIn().randomElement(using: &random)!) }
            let result = settled()
            let context = "\(mode) night \(night) finished bounty=\(money.bountyCents) out=\(order)"
            Self.assertConsistent(result, context)
            #expect(result.isComplete, "\(context)")
            #expect(result.bountyWinnings == result.pool.bountyCents, "\(context)")
            #expect(result.assignedCents == result.pool.payableCents, "\(context)")
            if mode == .mystery && result.pool.bountyCents > 0 {
                let credited = result.players.reduce(0) { $0 + $1.knockouts }
                let champion = result.byId(result.championId!)
                #expect(result.envelopesLeft.count == playerCount - credited, "\(context)")
                #expect(result.envelopesLeft.reduce(0, +) == champion.kingsBountyCents, "\(context)")
            }
        }
    }
}

@Suite struct RakedNightTests {
    @Test func aRakedNightPaysEveryBountyWholeAndTheBankKeepsTheRakeWithTheFood() throws {
        // 4 players, $20 buy-in, $5 food, $5 bounty, a 10% rake: $80 in for prizes, $8 to the house
        let money = MoneySettings(buyInCents: 2_000, foodCents: 500, bountyCents: 500, rebuyCents: 0, addOnCents: 0, bountyMode: .standard, rake: .of(1_000))
        let players = [
            BankPlayer(id: 1, boughtIn: true),
            BankPlayer(id: 2, boughtIn: true, eliminatedBy: 1),
            BankPlayer(id: 3, boughtIn: true, eliminatedBy: 1),
            BankPlayer(id: 4, boughtIn: true, eliminatedBy: 2),
        ]
        let settlement = settle(players: players, eliminationOrder: [4, 3, 2], money: money, weights: [65, 35], rounding: .oneDollar)
        #expect(settlement.pool.rakeCents == 800)
        #expect(settlement.payoutTable.totalCents == 7_200)
        #expect(settlement.payoutTable.places.map(\.amountCents) == [4_700, 2_500])
        // Bounties: 1 took 3's and 2's and keeps their own; 2 took 4's. All $20 of them, unraked.
        #expect(settlement.bountyWinnings == 2_000)
        #expect(settlement.assignedCents == settlement.pool.payableCents)
        // Everyone paid in ($120); the bank owes the winners $92 and keeps the food ($20) and the rake ($8)
        let up = try #require(SettleUp.of(settlement, players: players, money: money))
        #expect(up.balancesCents.reduce(0) { $0 + $1.cents } == 0)
        #expect(settlement.paidInCents == 12_000)
        #expect(up.balance(SettleUp.bankId) == -9_200)
        #expect(settlement.paidInCents + up.balance(SettleUp.bankId)! == 2_000 + 800)
    }
}

@Suite struct LateEntriesTests {
    /// $20 buy-in, $5 food, $5 bounty: $30 to sit down.
    let money = PokerPayoutKitTests.money(buyIn: 2_000, food: 500, bounty: 500)

    @Test func aLateEntryPaysThePriceItWasBoughtAtInThePoolAndInWhatItCost() {
        // Player 5 joined late when the buy-in was $15 and the bounty $7; the amounts changed since
        let late = EntryPrice(buyInCents: 1_500, foodCents: 500, bountyCents: 700)
        let players = (1...4).map { BankPlayer(id: $0, boughtIn: true) } + [BankPlayer(id: 5, boughtIn: true, entryPrice: late)]
        let result = settle(players: players, eliminationOrder: [], money: money, weights: [1], rounding: .oneDollar)
        #expect(result.pool == PoolBreakdown(buyInCents: 9_500, foodCents: 2_500, bountyCents: 2_700, rebuyCents: 0, addOnCents: 0))
        #expect(result.byId(5).costCents == 2_700)
        #expect(result.byId(1).costCents == 3_000)
        #expect(result.paidInCents == 4 * 3_000 + 2_700)
        // Its bounty is its own: knocking it out pays $7
        #expect(result.byId(5).headBountyCents == 700)
    }

    @Test func knockingOutALateEntryPaysItsOwnBountyAndTheChampionKeepsTheirs() {
        let late = EntryPrice(buyInCents: 2_000, foodCents: 500, bountyCents: 700)
        let players = [BankPlayer(id: 1), BankPlayer(id: 2, eliminatedBy: 1), BankPlayer(id: 3, eliminatedBy: 1, entryPrice: late)]
        let result = settle(players: players, eliminationOrder: [3, 2], money: money, weights: [1], rounding: .oneDollar)
        #expect(result.byId(1).knockoutBountyCents == 1_200)
        #expect(result.byId(1).kingsBountyCents == 500)
        #expect(result.assignedCents == result.pool.payableCents)
    }

    /// Theo (4) is knocked out by Dana (1) and re-enters as entry 5; Priya (3) goes out, then Theo's
    /// second entry (by Dana again), then Marcus (2). Five entries: Dana wins with both of Theo's bounties.
    @Test func aReEntryIsAnEntryOfItsOwnAndTheBustBeforeItKeepsItsPlaceAndKnockout() {
        let players = [
            BankPlayer(id: 1, boughtIn: true),
            BankPlayer(id: 2, boughtIn: true),
            BankPlayer(id: 3, boughtIn: true),
            BankPlayer(id: 4, boughtIn: true, eliminatedBy: 1),
            BankPlayer(id: 5, boughtIn: true, eliminatedBy: 1, entryPrice: .of(money), reEntryOf: 4),
        ]
        let result = settle(players: players, eliminationOrder: [4, 3, 5, 2], money: money, weights: [50, 30, 20], rounding: .oneDollar)
        #expect(result.standings.placeByPlayer == [4: 5, 3: 4, 5: 3, 2: 2, 1: 1])
        #expect(result.pool.prizePoolCents == 10_000)
        #expect(result.byId(1).knockouts == 2)
        #expect(result.byId(1).knockoutBountyCents == 1_000)
        // Theo's second entry finished 3rd: $20 of the $100
        #expect(result.byId(5).prizeCents == 2_000)
        #expect(result.assignedCents == result.pool.payableCents)
    }

    @Test func aProgressiveReEntryStartsWithAFreshBounty() {
        var pko = money
        pko.bountyMode = .progressive
        let players = [BankPlayer(id: 1), BankPlayer(id: 2, eliminatedBy: 1), BankPlayer(id: 3, entryPrice: .of(pko), reEntryOf: 2)]
        let result = settle(players: players, eliminationOrder: [2], money: pko, weights: [1], rounding: .oneDollar)
        #expect(result.byId(1).headBountyCents == 750)
        #expect(result.byId(3).headBountyCents == 500)
        #expect(result.byId(1).knockoutBountyCents == 250)
    }

    @Test func aMysteryLateEntryAddsItsEnvelopeToTheOnesLeft() {
        var mystery = money
        mystery.bountyMode = .mystery
        let players = (1...9).map { BankPlayer(id: $0) } + [BankPlayer(id: 10, entryPrice: .of(mystery))]
        let result = settle(players: players, eliminationOrder: [], money: mystery, weights: [1], rounding: .oneDollar)
        // Nine players' deal (1 x $15, 2 x $6, 6 x $3) and the late entry's $5
        #expect(result.envelopesLeft == [1_500, 600, 600, 500, 300, 300, 300, 300, 300, 300])
        #expect(result.envelopesLeft.reduce(0, +) == result.pool.bountyPoolCents)
    }

    @Test func aPlayerWhoReEnteredSettlesOnceForBothEntries() throws {
        let players = [
            BankPlayer(id: 1, boughtIn: true),
            BankPlayer(id: 2, boughtIn: true),
            BankPlayer(id: 3, boughtIn: false, eliminatedBy: 1),
            BankPlayer(id: 4, boughtIn: false, eliminatedBy: 1, entryPrice: .of(money), reEntryOf: 3),
        ]
        let result = settle(players: players, eliminationOrder: [3, 4, 2], money: money, weights: [1], rounding: .oneDollar)
        let plan = try #require(SettleUp.of(result, players: players, money: money))
        // Player 3 owes both entries, $60, under their first entry's id
        #expect(Set(plan.balancesCents.map(\.id)) == [1, 2, 3, SettleUp.bankId])
        #expect(plan.balance(3) == -6_000)
        #expect(plan.balancesCents.reduce(0) { $0 + $1.cents } == 0)
    }

    @Test func historyListsAPlayerWhoReEnteredOnceAtTheirBestPlaceWithBothEntriesAdded() throws {
        let players = [
            BankPlayer(id: 1, boughtIn: true, paidOut: true),
            BankPlayer(id: 2, boughtIn: true, paidOut: true, eliminatedBy: 1),
            BankPlayer(id: 3, boughtIn: true, paidOut: true, eliminatedBy: 1),
            BankPlayer(id: 4, boughtIn: true, paidOut: true, eliminatedBy: 2, entryPrice: .of(money), reEntryOf: 3),
        ]
        let result = settle(players: players, eliminationOrder: [3, 4, 2], money: money, weights: [70, 30], rounding: .oneDollar)
        let lines = try #require(NightResults.of(result, bank: players, names: [1: "Dana", 2: "Marcus", 3: "Theo", 4: "Theo"]))
        #expect(lines.map(\.name) == ["Dana", "Marcus", "Theo"])
        #expect(lines.map(\.place) == [1, 2, 3])
        let theo = lines.last!
        #expect(theo.entryCents == 2 * 3_000)
        #expect(theo.prizeCents == 0)
        #expect(lines.reduce(0) { $0 + $1.wonCents } == result.pool.payableCents)
    }
}

@Suite struct PurchaseWindowTests {
    func at(_ level: Int, onBreak: Bool = false, breaks: [Int] = [4, 8], finished: Bool = false) -> ClockStatus {
        ClockStatus(started: true, level: level, onBreak: onBreak, breakAfterLevels: breaks, finished: finished)
    }

    @Test func noCutoffIsOpenAllNightStartedOrNot() {
        #expect(PurchaseWindow.rebuys(cutoffLevel: 0, clock: at(20)) == .noCutoff)
        #expect(PurchaseWindow.addOns(cutoffLevel: 0, clock: at(20, finished: true)) == .noCutoff)
        #expect(PurchaseWindow.lateEntries(cutoffLevel: 0, clock: at(20)) == .noCutoff)
    }

    /// PP-116: late entry until level 3 is open through level 3 and closes when it ends, as rebuys do.
    @Test func lateEntryIsOpenThroughTheCutoffLevelAndClosesWhenItEnds() {
        #expect((1...5).map { PurchaseWindow.lateEntries(cutoffLevel: 3, clock: at($0)).isOpen } == [true, true, true, false, false])
        #expect(PurchaseWindow.lateEntries(cutoffLevel: 3, clock: .notStarted) == .openUntilLevel(3))
        #expect(PurchaseWindow.lateEntries(cutoffLevel: 4, clock: at(4, onBreak: true)) == .closedAfterLevel(4))
        #expect(PurchaseWindow.lateEntries(cutoffLevel: 4, clock: at(2, finished: true)) == .closedAfterLevel(4))
    }

    @Test func beforeTheClockStartsBothAreOpen() {
        #expect(PurchaseWindow.rebuys(cutoffLevel: 4, clock: .notStarted) == .openUntilLevel(4))
        #expect(PurchaseWindow.addOns(cutoffLevel: 4, clock: .notStarted) == .openUntilLevel(4))
    }

    @Test func rebuysAreOpenThroughTheCutoffLevelAndCloseWhenItEnds() {
        #expect((1...6).map { PurchaseWindow.rebuys(cutoffLevel: 4, clock: at($0)).isOpen } == [true, true, true, true, false, false])
        // The break after level 4 starts when level 4 ends
        #expect(PurchaseWindow.rebuys(cutoffLevel: 4, clock: at(4, onBreak: true)) == .closedAfterLevel(4))
        // A break before the cutoff doesn't close anything
        #expect(PurchaseWindow.rebuys(cutoffLevel: 4, clock: at(2, onBreak: true, breaks: [2])) == .openUntilLevel(4))
    }

    @Test func addOnsRunToTheEndOfTheFirstBreakAfterTheCutoff() {
        #expect(PurchaseWindow.addOns(cutoffLevel: 4, clock: at(3)) == .openUntilBreak(number: 1, afterLevel: 4))
        #expect(PurchaseWindow.addOns(cutoffLevel: 4, clock: at(4)) == .openUntilBreak(number: 1, afterLevel: 4))
        #expect(PurchaseWindow.addOns(cutoffLevel: 4, clock: at(4, onBreak: true)) == .openUntilBreak(number: 1, afterLevel: 4))
        #expect(PurchaseWindow.addOns(cutoffLevel: 4, clock: at(5)) == .closedAfterBreak(number: 1))
        // Cutoff 5 with breaks after 4 and 8: break 2 is the first after it
        #expect(PurchaseWindow.addOns(cutoffLevel: 5, clock: at(8, onBreak: true)) == .openUntilBreak(number: 2, afterLevel: 8))
        #expect(PurchaseWindow.addOns(cutoffLevel: 5, clock: at(9)) == .closedAfterBreak(number: 2))
    }

    @Test func withNoBreakAfterTheCutoffAddOnsCloseWithTheRebuys() {
        #expect(PurchaseWindow.addOns(cutoffLevel: 9, clock: at(9)) == .openUntilLevel(9))
        #expect(PurchaseWindow.addOns(cutoffLevel: 9, clock: at(10)) == .closedAfterLevel(9))
        #expect(PurchaseWindow.addOns(cutoffLevel: 2, clock: at(3, breaks: [])) == .closedAfterLevel(2))
    }

    @Test func aFinishedClockClosesBoth() {
        #expect(PurchaseWindow.rebuys(cutoffLevel: 12, clock: at(9, finished: true)) == .closedAfterLevel(12))
        #expect(PurchaseWindow.addOns(cutoffLevel: 4, clock: at(4, finished: true)) == .closedAfterBreak(number: 1))
    }
}
