// Ports core/src/test/.../utils/ChipColorUpTest.kt, ChipInventoryTest.kt, ChipSetChipsTest.kt and
// KeptBackEstimateTest.kt.
import Testing
@testable import PokerPayoutKit

private func ladder(_ smallBlinds: Int..., anteFrom: Int = 0) -> [BlindLevel] {
    smallBlinds.enumerated().map { i, sb in
        BlindLevel(level: i + 1, smallBlind: sb, bigBlind: 2 * sb, ante: anteFrom >= 1 && anteFrom <= i + 1 ? 2 * sb : 0, roundStartMinute: i * 20)
    }
}

@Suite struct ColorUpTests {
    @Test func theSmallestChipPickerOffersTheRealChipValues() {
        #expect(SmallestChipChoices.values == [1, 5, 10, 20, 25, 50, 100, 250, 500, 1_000, 2_000, 5_000])
    }

    @Test func anOldFreeEntrySmallestChipBecomesTheLargestRealChipThatDividesIt() {
        #expect([15, 30, 75, 7, 150, 1_500, 10_000, 40, 0].map(SmallestChipChoices.normalize) == [5, 10, 25, 1, 50, 500, 5_000, 20, 1])
        for value in SmallestChipChoices.values { #expect(SmallestChipChoices.normalize(value) == value) }
    }

    @Test func chipsColorUpIntoTheNextChipOfACommonSetThatTheyDivide() {
        #expect([1, 5, 25, 50, 10, 20, 250, 5_000].map { ColorUpPlanner.nextChipUp($0) } == [5, 25, 100, 100, 100, 100, 500, 25_000])
        #expect(ColorUpPlanner.nextChipUp(100_000) == nil)
    }

    @Test func theDefaultScheduleDropsThe50sAt300And100sAt1500() {
        #expect(ColorUpPlanner.plan(ladder(50, 100, 150, 300, 500, 800, 1_500, 3_000, 5_000), smallestChip: 50) ==
            [3: [50], 6: [100], 7: [500], 8: [1_000]])
    }

    @Test func aChipStaysWhileAnyLaterLevelStillNeedsIt() {
        #expect(ColorUpPlanner.plan(ladder(25, 50, 100, 200, 400, 750), smallestChip: 25).isEmpty)
    }

    @Test func severalChipsCanGoAtTheSameLevel() {
        #expect(ColorUpPlanner.plan(ladder(1, 2, 4, 8, 16, 500, 1_000), smallestChip: 1) == [5: [1, 5, 25, 100], 6: [500]])
    }

    @Test func antesCountAsAmountsThatNeedChips() {
        #expect(ColorUpPlanner.plan(ladder(25, 50, 100, 200, 400), smallestChip: 25) ==
            ColorUpPlanner.plan(ladder(25, 50, 100, 200, 400, anteFrom: 1), smallestChip: 25))
    }
}

@Suite struct ChipInventoryTests {
    private func chip(_ colour: ChipColour, _ value: Int, _ count: Int) -> InventoryChip { InventoryChip(colour: colour, value: value, count: count) }

    @Test func theStartingSetIsTheMockups500Chips() {
        let set = ChipInventory.homeSet
        #expect(set.chips.map(\.value) == [25, 100, 500, 1_000])
        #expect(set.chips.map(\.colour) == [.green, .black, .purple, .yellow])
        #expect(set.totalChips == 500)
        #expect(set.totalValue == 168_750)
    }

    @Test func aSetIsSortedClampedAndKeepsColoursAndValuesUnique() {
        let set = ChipInventory.of([
            chip(.black, 100, 150), chip(.white, 25, 20_000), chip(.black, 500, 10), chip(.red, 100, 10), chip(.blue, 0, -3),
        ])
        #expect(set.chips == [chip(.blue, 1, 0), chip(.white, 25, ChipInventory.maxCount), chip(.black, 100, 150)])
        #expect(set.owned.map(\.colour) == [.white, .black])
        #expect(set.missingColours.contains(.red) && !set.missingColours.contains(.white))
    }

    @Test func encodeAndDecodeRoundTripAndDecodingSkipsWhatDoesntParse() {
        let set = ChipInventory.of([chip(.white, 25, 300), chip(.red, 100, 0), chip(.brown, 5_000, 12)])
        #expect(set.encode() == "white:25:300;red:100:0;brown:5000:12")
        #expect(ChipInventory.decode(set.encode()) == set)
        #expect(ChipInventory.decode("") == .empty)
        #expect(ChipInventory.decode(nil) == nil)
        #expect(ChipInventory.decode("green:25:10;purple:x:3;nope:5:5;black:100;yellow:1000:-1;orange:0:4")!.chips == [chip(.green, 25, 10)])
    }

    @Test func changingAColourKeepsTheSetValid() {
        let set = ChipInventory.homeSet
        #expect(set.withCount(.black, 149)[.black]!.count == 149)
        #expect(set.withCount(.brown, 5) == set)
        #expect(set.withChip(chip(.pink, 250, 50))!.chips.map(\.value) == [25, 100, 250, 500, 1_000])
        #expect(set.withChip(chip(.pink, 100, 50)) == nil)
        #expect(set.withChip(chip(.green, 5, 50)) == nil)
        #expect(set.withChip(chip(.white, 25, 120), replacing: .green)!.chips.first == chip(.white, 25, 120))
        #expect(set.withChip(chip(.green, 50, 150), replacing: .green)!.chips.first == chip(.green, 50, 150))
        #expect(set.without(.green).chips.map(\.value) == [100, 500, 1_000])
    }

    @Test func anOldCalculatorStackBecomesASetForEveryPlayerTwiceOverInRollsOf25() {
        let set = ChipInventory.fromLastStack([(50, 9), (100, 8), (250, 5), (500, 3), (1_000, 1)], players: 5)!
        #expect(set.chips == [chip(.orange, 50, 100), chip(.black, 100, 100), chip(.pink, 250, 50), chip(.purple, 500, 50), chip(.yellow, 1_000, 25)])
        #expect(ChipInventory.fromLastStack([(30, 4)], players: 5) == nil)
        #expect(ChipInventory.fromLastStack([], players: 5) == nil)
    }

    @Test func coloursAreSavedByKeyAndMatchTheStandardChips() {
        for colour in ChipColour.allCases { #expect(ChipColour.fromKey(colour.key) == colour) }
        #expect(ChipColour.allCases.map(\.standardValue) == [1, 5, 10, 20, 25, 50, 100, 250, 500, 1_000, 2_000, 5_000])
        #expect(ChipColour.forStandardValue(100) == .black)
        #expect(ChipColour.forStandardValue(30) == nil)
    }
}

@Suite struct ChipSetChipsTests {
    private let mine = ChipInventory.of([
        InventoryChip(colour: .white, value: 25, count: 200),
        InventoryChip(colour: .red, value: 100, count: 200),
        InventoryChip(colour: .green, value: 500, count: 0),
        InventoryChip(colour: .black, value: 1_000, count: 100),
    ])

    @Test func aSetTheAppFilledInIsntSetUpYetAndNeitherIsOneWithNoChips() {
        #expect(ChipSetChips.of(ChipSetSettings()) == nil)
        #expect(ChipSetChips.of(ChipSetSettings(inventory: mine, inventoryReviewed: false)) == nil)
        #expect(ChipSetChips.of(ChipSetSettings(inventory: .empty, inventoryReviewed: true)) == nil)
    }

    @Test func aSetYouChangedIsTheChipsYouOwnSmallestFirstInYourColours() {
        let chips = ChipSetChips.of(ChipSetSettings(inventory: mine, inventoryReviewed: true))
        #expect(chips == ChipSetChips(chips: [ChipRef(colour: .white, value: 25), ChipRef(colour: .red, value: 100), ChipRef(colour: .black, value: 1_000)]))
        #expect(chips?.colourOf(25) == .white)
        #expect(chips?.colourOf(500) == nil)
    }

    @Test func theColorUpChainStartsAtTheLargestChipThatPaysTheFirstSmallBlind() {
        let chips = ChipSetChips(chips: [25, 50, 100, 500].map { ChipRef(colour: ChipColour.forStandardValue($0) ?? .grey, value: $0) })
        #expect(chips.chainFor(25) == [25, 50, 100, 500])
        #expect(chips.chainFor(50) == [50, 100, 500])
        #expect(chips.chainFor(75) == [25, 50, 100, 500])
        #expect(chips.chainFor(300) == [100, 500])
        #expect(chips.chainFor(10) == [])
        #expect(chips.chainFor(0) == [])
    }
}

@Suite struct KeptBackEstimateTests {
    private func estimate(_ players: Int, rebuyCents: Int64 = 0, addOnCents: Int64 = 0, rebuyUntilLevel: Int = 0) -> KeptBackEstimate {
        .of(players: players, rebuyCents: rebuyCents, addOnCents: addOnCents, rebuyUntilLevel: rebuyUntilLevel)
    }

    @Test func noRebuysAndNoAddOnsKeepNothingBack() {
        #expect(estimate(9, rebuyUntilLevel: 4) == KeptBackEstimate(rebuyStacks: 0, addOnStacks: 0, rebuyCutoff: true))
        #expect(estimate(9).stacks == 0)
        #expect(KeptBackEstimate.none.stacks == 0)
    }

    @Test func rebuysWithACutoffKeepBackAboutHalfThePlayersRoundedUp() {
        for (players, stacks) in [(2, 1), (5, 3), (9, 5), (10, 5), (30, 15)] {
            let kept = estimate(players, rebuyCents: 4_000, rebuyUntilLevel: 4)
            #expect(kept.rebuyStacks == stacks, "\(players) players")
            #expect(kept.stacks == stacks)
            #expect(kept.rebuyCutoff)
        }
    }

    @Test func rebuysOpenAllGameKeepBackOneEach() {
        let kept = estimate(9, rebuyCents: 4_000)
        #expect(kept == KeptBackEstimate(rebuyStacks: 9, addOnStacks: 0, rebuyCutoff: false))
        #expect(kept.stacks == 9)
    }

    @Test func addOnsKeepBackOneEachOnTopOfTheRebuys() {
        #expect(estimate(9, addOnCents: 1_000).stacks == 9)
        let night = estimate(9, rebuyCents: 4_000, addOnCents: 1_000, rebuyUntilLevel: 4)
        #expect(night == KeptBackEstimate(rebuyStacks: 5, addOnStacks: 9, rebuyCutoff: true))
        #expect(night.stacks == 14)
        #expect(!night.capped)
    }

    @Test func aBigTableIsCappedAtWhatTheStepperAllows() {
        let kept = estimate(30, rebuyCents: 2_000, addOnCents: 1_000)
        #expect(kept.wanted == 60)
        #expect(kept.stacks == ChipSetSettings.reserveRange.upperBound)
        #expect(kept.capped)
    }

    @Test func oddInputsKeepNothingBackRatherThanANegativeNumber() {
        #expect(estimate(-3, rebuyCents: 4_000, addOnCents: 1_000).stacks == 0)
        #expect(estimate(9, rebuyCents: -1, addOnCents: -1).stacks == 0)
    }
}
