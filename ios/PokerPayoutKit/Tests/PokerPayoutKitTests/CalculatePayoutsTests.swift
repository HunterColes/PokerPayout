// Ports core/src/test/.../domain/CalculatePayoutsUseCaseTest.kt.
import Testing
@testable import PokerPayoutKit

/// The one payout calculation shared by the Tournament and Bank tabs. Amounts are in cents.
@Suite struct CalculatePayoutsTests {
    private let calculate = CalculatePayouts()

    private func amounts(_ pool: Int64, _ weights: [Int], _ players: Int, _ rounding: PayoutRounding = .oneDollar) -> [Int64] {
        calculate(prizePoolCents: pool, weights: weights, playerCount: players, rounding: rounding).places.map(\.amountCents)
    }

    @Test func inYenPlacesBelow1stAreRoundedTo500YenAndTheTableStillAddsUp() {
        // A ¥23,000 pool, 50/30/20: 2nd's ¥6,900 rounds to ¥7,000, 3rd's ¥4,600 to ¥4,500, 1st gets the rest
        let yen = calculate(prizePoolCents: 2_300_000, weights: [50, 30, 20], playerCount: 9, rounding: .fiveDollars, currency: .yen)
        #expect(yen.places.map(\.amountCents) == [1_150_000, 700_000, 450_000])
        // The same night in dollars rounds to $5s: $6,900 and $4,600 stay as they are
        let dollars = calculate(prizePoolCents: 2_300_000, weights: [50, 30, 20], playerCount: 9, rounding: .fiveDollars, currency: .dollar)
        #expect(dollars.places.map(\.amountCents) == [1_150_000, 690_000, 460_000])
        // The picked currency is the default
        MoneyFormat.withCurrency(.yen) {
            #expect(calculate(prizePoolCents: 2_300_000, weights: [50, 30, 20], playerCount: 9, rounding: .fiveDollars) == yen)
        }
    }

    @Test func thePlacesStepperStopsWhereAPlaceWouldBePaidNothing() {
        let standard = PayoutSettings(weights: PayoutPreset.standard.weightsFor(3), preset: .standard, rounding: .tenDollars)
        // $10 shared by 9 at $10 steps: 2nd's $3.64 would round to $0, so only 1st is paid
        #expect(calculate.payablePlaces(prizePoolCents: 1_000, settings: standard, playerCount: 9) == 1)
        // $1,000 at $1 steps: 9th's 1% is $10, so all 9 places pay
        var oneDollar = standard
        oneDollar.rounding = .oneDollar
        #expect(calculate.payablePlaces(prizePoolCents: 100_000, settings: oneDollar, playerCount: 9) == 9)
    }

    @Test func thePlacesStepperHasOnePlaceNotACrashWithNoPlayers() {
        let standard = PayoutSettings(weights: PayoutPreset.standard.weightsFor(1), preset: .standard, rounding: .oneDollar)
        #expect(calculate.payablePlaces(prizePoolCents: 0, settings: standard, playerCount: 0) == 1)
        #expect(calculate.payablePlaces(prizePoolCents: 4_000, settings: standard, playerCount: -1) == 1)
    }

    @Test func defaultWeightsForSixPlayersPayTwoPlaces() {
        // 6 x $20 = $120 split 35:20 -> 2nd 43.64 -> $44, 1st gets the rest
        let table = calculate(prizePoolCents: 12_000, weights: PayoutPreset.standard.weightsFor(PayoutPlaces.recommended(6)), playerCount: 6)
        #expect(table.places.map(\.place) == [1, 2])
        #expect(table.places.map(\.amountCents) == [7_600, 4_400])
    }

    @Test func truncatedDefaultWeightsPayExactlyThatManyPlaces() {
        let weights = Array(TournamentConstants.defaultPayoutWeights.prefix(6))
        let table = calculate(prizePoolCents: 18 * 2_000, weights: weights, playerCount: 18)
        #expect(table.places.map(\.weight) == weights)
        #expect(table.totalCents == 18 * 2_000)
    }

    @Test func customWeightsWithinThePlayerCountAreAllPaid() {
        #expect(amounts(12_000, [40, 30, 20, 10], 6) == [4_800, 3_600, 2_400, 1_200])
    }

    @Test func sharesAreTheStructuresPercentages() {
        let table = calculate(prizePoolCents: 30_000, weights: [50, 30, 20], playerCount: 3)
        #expect(table.places.map(\.amountCents) == [15_000, 9_000, 6_000])
        #expect(table.places.map(\.sharePercent) == [50.0, 30.0, 20.0])
        #expect(table.places.map(\.ordinal) == ["1st", "2nd", "3rd"])
    }

    @Test func neverPaysMorePlacesThanThereArePlayers() {
        let table = calculate(prizePoolCents: 6_000, weights: [40, 25, 15, 10, 6, 4], playerCount: 3)
        #expect(table.places.count == 3)
        #expect(table.totalCents == 6_000)
        // 40:25:15 of $60 -> 2nd 18.75 -> $19, 3rd 11.25 -> $11, 1st $30
        #expect(table.places.map(\.amountCents) == [3_000, 1_900, 1_100])
    }

    @Test func remainderCentsGoTo1st() {
        // 7 x $13 = $91, 35:20 -> 2nd 33.09 -> $33, 1st $58
        #expect(amounts(9_100, [35, 20], 7) == [5_800, 3_300])
        // $100.50 pool, 2:1 -> 2nd 33.50 -> $34 (half up), 1st $66.50 keeps the odd 50 cents
        #expect(amounts(10_050, [2, 1], 4) == [6_650, 3_400])
    }

    @Test func fiveDollarRoundingRoundsLowerPlacesToTheNearestFive() {
        #expect(amounts(23_000, [50, 30, 20], 9, .fiveDollars) == [11_500, 7_000, 4_500])
    }

    @Test func tenDollarRoundingOfTheStandardNinePlaceTable() {
        let table = amounts(90_000, TournamentConstants.defaultPayoutWeights, 30, .tenDollars)
        #expect(table == [31_000, 18_000, 14_000, 9_000, 7_000, 5_000, 3_000, 2_000, 1_000])
        #expect(table.reduce(0, +) == 90_000)
    }

    @Test func roundingUpTheLowerPlacesNeverLeaves1stWithLessThan2nd() {
        #expect(amounts(6_000, [1, 1, 1, 1], 4, .tenDollars) == [3_000, 1_000, 1_000, 1_000])
    }

    @Test func aPlaceThatWouldRoundToNothingIsntPaid() {
        let table = amounts(27_000, TournamentConstants.defaultPayoutWeights, 27, .tenDollars)
        #expect(table == [9_000, 5_000, 4_000, 3_000, 2_000, 2_000, 1_000, 1_000])
        #expect(amounts(27_000, TournamentConstants.defaultPayoutWeights, 27).count == 9)
        #expect(amounts(500, [50, 30, 20], 9, .tenDollars) == [500])
    }

    @Test func noWeightsNoPlayersOrNoMoney() {
        #expect(amounts(10_000, [], 5) == [])
        #expect(amounts(10_000, [3, 2, 1], 0) == [])
        #expect(amounts(0, [3, 2], 5) == [0, 0])
        #expect(amounts(-500, [1], 5) == [0])
    }

    /// For any pool, player count, structure and rounding the table adds up to the pool exactly, pays at
    /// most min(players, 9) places, never a negative amount, lower places in whole units, and more to
    /// better places when the weights say so.
    @Test func payoutTablesAlwaysAddUpToThePrizePool() {
        var random = SeededRandom(seed: 20261004)
        for iteration in 0..<20_000 {
            let players = Int.random(in: 1..<31, using: &random)
            let pool: Int64 = switch Int.random(in: 0..<4, using: &random) {
            case 0: Int64.random(in: 0..<1_000, using: &random)
            case 1: Int64(players) * Int64.random(in: 1..<200, using: &random) * 100
            default: Int64.random(in: 0..<10_000_000, using: &random)
            }
            let weights: [Int] = switch Int.random(in: 0..<3, using: &random) {
            case 0: PayoutPreset.allCases.randomElement(using: &random)!.weightsFor(Int.random(in: 1..<10, using: &random))
            case 1: (0..<Int.random(in: 1..<12, using: &random)).map { _ in Int.random(in: 1..<1_000, using: &random) }.sorted(by: >)
            default: (0..<Int.random(in: 0..<12, using: &random)).map { _ in Int.random(in: -5..<1_000, using: &random) }
            }
            let rounding = PayoutRounding.allCases.randomElement(using: &random)!
            let table = calculate(prizePoolCents: pool, weights: weights, playerCount: players, rounding: rounding)
            let context = "#\(iteration) pool=\(pool) players=\(players) weights=\(weights) \(rounding)"
            #expect(table.prizePoolCents == pool, "\(context)")
            if !table.places.isEmpty { #expect(table.totalCents == pool, "\(context)") }
            #expect(table.places.count <= min(players, PayoutPlaces.max), "\(context)")
            #expect(table.places.allSatisfy { $0.amountCents >= 0 }, "\(context)")
            #expect(table.places.dropFirst().allSatisfy { $0.amountCents % rounding.unitCents == 0 }, "\(context)")
            let positive = weights.filter { $0 > 0 }
            if positive == positive.sorted(by: >) {
                #expect(zip(table.places, table.places.dropFirst()).allSatisfy { $0.amountCents >= $1.amountCents }, "\(context)")
                if pool > 0 { #expect(table.places.allSatisfy { $0.amountCents > 0 }, "a place paid nothing: \(context)") }
            }
        }
    }
}
