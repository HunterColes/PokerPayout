// Ports core/src/test/.../domain/HouseRakeTest.kt. Its settle-up example is in BankTests (RakedNightTests).
import Testing
@testable import PokerPayoutKit

@Suite struct HouseRakeTests {
    private let calculate = CalculatePayouts()

    @Test func noneTakesNothingAndIsTheDefaultEverywhere() {
        #expect(HouseRake.none.isNone)
        #expect(HouseRake.none.centsOf(45_000) == 0)
        #expect(MoneySettings.default.rake == .none)
        #expect(PoolBreakdown.empty.rake == .none)
        #expect(PoolBreakdown.empty.rakeCents == 0)
    }

    @Test func theRakeRoundsDownToTheCent() {
        #expect(HouseRake.of(500).centsOf(40_000) == 2_000)
        #expect(HouseRake.of(250).centsOf(12_345) == 308)
        #expect(HouseRake.of(50).centsOf(199) == 0)
        #expect(HouseRake.of(50).centsOf(200) == 1)
        #expect(HouseRake.of(2_500).centsOf(10_000) == 2_500)
    }

    @Test func inYenTheRakeRoundsDownToTheWholeYen() {
        #expect(HouseRake.of(250).centsOf(123_400, currency: .yen) == 3_000)
        #expect(HouseRake.of(250).centsOf(123_400, currency: .dollar) == 3_085)
    }

    @Test func anyPoolHoweverLargeIsRakedExactly() {
        let pool = Int64.max / 2
        // The exact rake, from the full 128-bit product, which a plain Int64 multiply would overflow
        let exact = Int64(10_000).dividingFullWidth(pool.multipliedFullWidth(by: 2_500)).quotient
        #expect(HouseRake.of(2_500).centsOf(pool) == exact)
        #expect(HouseRake.of(500).centsOf(-1_000) == 0)
    }

    @Test func theScaleIs0To25PercentInHalfPercentSteps() {
        #expect(HouseRake.of(500).basisPoints == 500)
        #expect(HouseRake.of(-50).basisPoints == 0)
        #expect(HouseRake.of(3_000).basisPoints == 2_500)
        #expect(HouseRake.of(225).basisPoints == 250)
        #expect(HouseRake.of(224).basisPoints == 200)
        #expect(HouseRake.of(25).basisPoints == 50)
        #expect(HouseRake.of(24).basisPoints == 0)
        #expect(HouseRake.of(Int(Int32.max)).basisPoints == 2_500)
        #expect(HouseRake.of(.max).basisPoints == 2_500)
    }

    @Test func aTypedPercentageEitherDecimalMarkGoesOntoTheScale() {
        #expect(HouseRake.parse("5")?.basisPoints == 500)
        #expect(HouseRake.parse("2.5")?.basisPoints == 250)
        #expect(HouseRake.parse("2,5")?.basisPoints == 250)
        #expect(HouseRake.parse(" 5% ")?.basisPoints == 500)
        #expect(HouseRake.parse("10.")?.basisPoints == 1_000)
        #expect(HouseRake.parse(".5")?.basisPoints == 50)
        #expect(HouseRake.parse("")?.basisPoints == 0)
        #expect(HouseRake.parse("30")?.basisPoints == 2_500)
        #expect(HouseRake.parse("2.3")?.basisPoints == 250)
        #expect(HouseRake.parse("2.25")?.basisPoints == 250)
        #expect(HouseRake.parse(".") == nil)
        #expect(HouseRake.parse("five") == nil)
        #expect(HouseRake.parse("1.2.3") == nil)
        #expect(HouseRake.parse("-5") == nil)
    }

    @Test func theFieldLetsThroughWhatCouldBecomeAPercentage() {
        for text in ["", "2", "25", "2.", "2,5", "2.25", ".5", "100"] { #expect(HouseRake.isTypable(text), "\(text)") }
        for text in ["1000", "2.255", "2.5.", "2,5,", "a", "-1", "5%"] { #expect(!HouseRake.isTypable(text), "\(text)") }
    }

    @Test func itReadsAsAPercentage() {
        #expect(HouseRake.of(500).label == "5%")
        #expect(HouseRake.of(250).label == "2.5%")
        #expect(HouseRake.none.label == "0%")
        #expect(HouseRake.none.fieldText() == "0")
        #expect(HouseRake.of(2_500).fieldText() == "25")
        #expect(HouseRake.of(250).fieldText() == "2.5")
        #expect(HouseRake.of(250).fieldText(decimalSeparator: ",") == "2,5")
    }

    @Test func theRakeComesOffThePrizePoolOnly() {
        // 10 players: $40 buy-in, $5 food, $10 bounty; 2 rebuys and 3 add-ons at $40 and $10; 5% rake
        let money = MoneySettings(buyInCents: 4_000, foodCents: 500, bountyCents: 1_000, rebuyCents: 4_000, addOnCents: 1_000, rake: .of(500))
        let pool = PoolBreakdown.of(money: money, playerCount: 10, rebuyCount: 2, addOnCount: 3)
        #expect(pool.prizeInCents == 51_000)
        #expect(pool.rakeCents == 2_550)
        #expect(pool.prizePoolCents == 48_450)
        #expect(pool.bountyPoolCents == 10_000)
        #expect(pool.foodCents == 5_000)
        #expect(pool.payableCents == 58_450)
        #expect(pool.totalCents == 66_000)
        #expect(pool.totalCents == pool.prizePoolCents + pool.rakeCents + pool.bountyPoolCents + pool.foodCents)
    }

    @Test func thePlacesShareThePoolAfterTheRake() {
        // $450 in for prizes, a 5% rake: $22.50 to the house, $427.50 for the places. 35/20/15 in $5s.
        let pool = PoolBreakdown(buyInCents: 45_000, foodCents: 0, bountyCents: 0, rebuyCents: 0, addOnCents: 0).withRake(.of(500))
        let table = calculate(pool: pool, weights: [35, 20, 15], playerCount: 9, rounding: .fiveDollars)
        #expect(table.places.map(\.amountCents) == [21_750, 12_000, 9_000])
        #expect(table.prizePoolCents == 42_750)
        #expect(table.rakeCents == 2_250)
        #expect(table.totalCents + table.rakeCents == 45_000)
        #expect(table.takenInCents == 45_000)
    }

    @Test func at0PercentTheTableIsExactlyTheOneBeforeTheRake() {
        let pool = PoolBreakdown(buyInCents: 45_000, foodCents: 0, bountyCents: 0, rebuyCents: 0, addOnCents: 0).withRake(.none)
        let before = calculate(prizePoolCents: 45_000, weights: [35, 20, 15], playerCount: 9, rounding: .fiveDollars)
        #expect(calculate(pool: pool, weights: [35, 20, 15], playerCount: 9, rounding: .fiveDollars) == before)
        #expect(before.places.map(\.amountCents) == [22_500, 13_000, 9_500])
    }
}
