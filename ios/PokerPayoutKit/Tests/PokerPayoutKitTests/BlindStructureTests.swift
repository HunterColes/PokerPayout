// Ports core/src/test/.../utils/BlindStructureCalculatorTest.kt and BlindFittingAlgorithmTest.kt.
import Foundation
import Testing
@testable import PokerPayoutKit

private let minRate = BlindStructureConstants.minBlindGrowthRate
private let maxRate = BlindStructureConstants.maxBlindGrowthRate

private func message(of body: () throws -> Any) -> String? {
    do { _ = try body(); return nil } catch { return String(describing: error) }
}

/// A sweep of realistic setups: every accepted schedule keeps the rules, every rejected one says why.
@Suite struct BlindStructureCalculatorTests {
    enum Outcome {
        case accepted(BlindStructureInput, [BlindLevel])
        case rejected(BlindStructureInput, Error)
    }

    static let sweep: [Outcome] = {
        var outcomes: [Outcome] = []
        for hours in 1...8 {
            for roundLength in stride(from: 10, through: 60, by: 5) {
                for chip in [1, 5, 25, 50, 100] {
                    for stack in [1_000, 1_500, 2_000, 2_500, 3_000, 4_000, 5_000, 7_500, 10_000, 15_000, 20_000, 25_000, 30_000, 40_000, 50_000] {
                        let input = BlindStructureInput(
                            players: 9, targetDurationMinutes: hours * 60, smallestChip: chip,
                            startingStack: stack, roundLengthMinutes: roundLength
                        )
                        do { outcomes.append(.accepted(input, try BlindStructureCalculator.generateSchedule(input))) }
                        catch { outcomes.append(.rejected(input, error)) }
                    }
                }
            }
        }
        return outcomes
    }()

    static var accepted: [(BlindStructureInput, [BlindLevel])] {
        sweep.compactMap { if case let .accepted(input, levels) = $0 { (input, levels) } else { nil } }
    }

    static var rejected: [(BlindStructureInput, Error)] {
        sweep.compactMap { if case let .rejected(input, error) = $0 { (input, error) } else { nil } }
    }

    private func describe(_ input: BlindStructureInput) -> String {
        "\(input.targetDurationMinutes / 60)h/\(input.roundLengthMinutes)min \(input.smallestChip)->\(input.startingStack)"
    }

    private func expectEveryAccepted(_ property: String, _ check: (BlindStructureInput, [BlindLevel]) -> String?) {
        let violations = Self.accepted.compactMap { input, levels in check(input, levels).map { "\(describe(input)): \($0)" } }
        #expect(violations.isEmpty, "\(property): \(violations.count) of \(Self.accepted.count) violate it, e.g.\n\(violations.prefix(10).joined(separator: "\n"))")
    }

    @Test func sweepExercisesBothOutcomes() {
        #expect(Self.sweep.count == 8 * 11 * 5 * 15)
        #expect(Self.accepted.count > 1_000, "only \(Self.accepted.count) configurations accepted")
        #expect(!Self.rejected.isEmpty)
    }

    @Test func everyAcceptedScheduleStartsAtTheSmallestChipAndEndsAtTheStack() {
        expectEveryAccepted("first = smallest chip, last = starting stack") { input, levels in
            if levels.first!.smallBlind != input.smallestChip { return "starts at \(levels.first!.smallBlind)" }
            if levels.last!.smallBlind != input.startingStack { return "ends at \(levels.last!.smallBlind)" }
            return nil
        }
    }

    @Test func everyAcceptedScheduleStrictlyIncreasesInMultiplesOfTheSmallestChip() {
        expectEveryAccepted("strictly increasing multiples of the smallest chip") { input, levels in
            let blinds = levels.map(\.smallBlind)
            if blinds.contains(where: { $0 % input.smallestChip != 0 }) { return "not all multiples of \(input.smallestChip): \(blinds)" }
            if zip(blinds, blinds.dropFirst()).contains(where: { $1 <= $0 }) { return "not strictly increasing: \(blinds)" }
            return nil
        }
    }

    @Test func everyAcceptedScheduleNumbersItsLevelsAndStartsEachOnARoundBoundary() {
        expectEveryAccepted("level i starts at (i - 1) x round length, BB = 2 x SB, no ante") { input, levels in
            levels.enumerated().first { i, level in
                level.level != i + 1 || level.roundStartMinute != i * input.roundLengthMinutes ||
                    level.bigBlind != 2 * level.smallBlind || level.ante != 0
            }.map { "level index \($0.offset) is \($0.element)" }
        }
    }

    @Test func regularLevelsExactlyFillADurationThatDividesIntoWholeRounds() {
        expectEveryAccepted("levels x round length = duration") { input, levels in
            let duration = input.targetDurationMinutes
            let round = input.roundLengthMinutes
            return duration % round == 0 && levels.count * round != duration ? "\(levels.count) levels of \(round) min for \(duration) min" : nil
        }
    }

    @Test func everyStepOfAnAcceptedScheduleStaysWithinTheGrowthBounds() {
        expectEveryAccepted("every step within 1.3x-2.0x") { _, levels in
            let steps = zip(levels, levels.dropFirst()).map { Double($1.smallBlind) / Double($0.smallBlind) }
            let outOfBand = steps.filter { $0 < minRate - 1e-9 || $0 > maxRate + 1e-9 }
            return outOfBand.isEmpty ? nil : "\(levels.map(\.smallBlind)) has steps \(outOfBand)"
        }
    }

    @Test func everyRejectedConfigurationSaysWhyAndWhichWayToAdjust() {
        let unexplained = Self.rejected.filter { _, error in
            let message = String(describing: error)
            let explained = error is BlindLadderError && message.contains("growth rate") && (
                (message.contains("too high") && message.contains("Try more rounds or smaller starting chips")) ||
                    (message.contains("too low") && message.contains("Try fewer rounds or larger starting chips"))
            )
            return !explained
        }
        #expect(unexplained.isEmpty, "\(unexplained.count) rejections without an actionable reason, e.g. \(unexplained.prefix(5).map { "\(describe($0.0)): \($0.1)" })")
    }

    @Test func rejectionDirectionMatchesTheConfiguration() {
        let steep = message { try BlindStructureCalculator.generateSchedule(BlindStructureInput(players: 9, targetDurationMinutes: 60, smallestChip: 1, startingStack: 50_000, roundLengthMinutes: 10)) }
        let flat = message { try BlindStructureCalculator.generateSchedule(BlindStructureInput(players: 9, targetDurationMinutes: 480, smallestChip: 100, startingStack: 1_000, roundLengthMinutes: 10)) }
        #expect(steep?.contains("too high") == true, "\(String(describing: steep))")
        #expect(flat?.contains("too low") == true, "\(String(describing: flat))")
    }

    @Test func defaultTournamentGivesNineInBandLevelsFrom50To5000() throws {
        let schedule = try BlindStructureCalculator.generateSchedule(BlindStructureInput(players: 10, targetDurationMinutes: 180, smallestChip: 50, startingStack: 5_000, roundLengthMinutes: 20))
        #expect(schedule.count == 9)
        #expect(schedule.first!.smallBlind == 50)
        #expect(schedule.last!.smallBlind == 5_000)
        #expect(schedule.last!.roundStartMinute == 160)
        let steps = zip(schedule, schedule.dropFirst()).map { Double($1.smallBlind) / Double($0.smallBlind) }
        #expect(steps.allSatisfy { (minRate...maxRate).contains($0) }, "steps \(steps)")
    }

    @Test func aBigBlindAnteEqualsTheBigBlindFromItsFirstLevelOn() throws {
        let schedule = try BlindStructureCalculator.generateSchedule(BlindStructureInput(players: 9, targetDurationMinutes: 180, smallestChip: 25, startingStack: 6_400, roundLengthMinutes: 20, bigBlindAnteFromLevel: 3))
        #expect(schedule.prefix(2).allSatisfy { $0.ante == 0 }, "no ante before level 3: \(schedule)")
        #expect(schedule.dropFirst(2).allSatisfy { $0.ante == $0.bigBlind }, "BB ante from level 3: \(schedule)")
        let overtime = BlindStructureCalculator.generateNextOvertimeLevel(schedule, roundLengthMinutes: 20, bigBlindAnteFromLevel: 3)!
        #expect(overtime.ante == overtime.bigBlind)
        #expect(BlindStructureCalculator.generateNextOvertimeLevel(schedule, roundLengthMinutes: 20)!.ante == 0)
    }

    @Test func overtimeLevelsDoubleTheLastLevelAndContinueTheClock() throws {
        let schedule = try BlindStructureCalculator.generateSchedule(BlindStructureInput(players: 9, targetDurationMinutes: 180, smallestChip: 50, startingStack: 5_000, roundLengthMinutes: 20))
        let first = BlindStructureCalculator.generateNextOvertimeLevel(schedule, roundLengthMinutes: 20)
        #expect(first == BlindLevel(level: 10, smallBlind: 10_000, bigBlind: 20_000, ante: 0, roundStartMinute: 180))
        let second = BlindStructureCalculator.generateNextOvertimeLevel(schedule + [first!], roundLengthMinutes: 20)
        #expect(second == BlindLevel(level: 11, smallBlind: 20_000, bigBlind: 40_000, ante: 0, roundStartMinute: 200))
        #expect(BlindStructureCalculator.generateNextOvertimeLevel([], roundLengthMinutes: 20) == nil)
    }

    @Test func overtimeStopsBeforeTheBigBlindWouldOverflow() throws {
        let schedule = try BlindStructureCalculator.generateSchedule(BlindStructureInput(players: 9, targetDurationMinutes: 120, smallestChip: 5_000, startingStack: 500_000_000, roundLengthMinutes: 5))
        let first = BlindStructureCalculator.generateNextOvertimeLevel(schedule, roundLengthMinutes: 5)!
        #expect(first.smallBlind == 1_000_000_000 && first.bigBlind == 2_000_000_000)
        #expect(BlindStructureCalculator.generateNextOvertimeLevel(schedule + [first], roundLengthMinutes: 5) == nil)
    }

    @Test func nonPositiveInputsAreRejected() {
        let valid = BlindStructureInput(players: 9, targetDurationMinutes: 180, smallestChip: 50, startingStack: 5_000, roundLengthMinutes: 20)
        var inputs: [BlindStructureInput] = []
        var input = valid; input.players = 0; inputs.append(input)
        input = valid; input.targetDurationMinutes = 0; inputs.append(input)
        input = valid; input.smallestChip = 0; inputs.append(input)
        input = valid; input.startingStack = -1; inputs.append(input)
        input = valid; input.roundLengthMinutes = 0; inputs.append(input)
        for input in inputs {
            #expect(throws: InvalidBlindInput.self, "\(input)") { try BlindStructureCalculator.generateSchedule(input) }
        }
    }
}

@Suite struct BlindFittingAlgorithmTests {
    @Test(arguments: [
        (6, 50, 1600, [50, 100, 200, 400, 800, 1600]),
        (4, 50, 400, [50, 100, 200, 400]),
        (9, 10, 2560, [10, 20, 40, 80, 160, 320, 640, 1280, 2560]),
        (5, 25, 400, [25, 50, 100, 200, 400]),
        (8, 25, 3200, [25, 50, 100, 200, 400, 800, 1600, 3200]),
    ])
    func aDoublingLadderIsAPerfectFit(rounds: Int, chip: Int, stack: Int, blinds: [Int]) throws {
        let result = try BlindFittingAlgorithm.fitBlinds(numRounds: rounds, smallestChip: chip, startingChips: stack)
        #expect(abs(result.calculatedGrowthRate - 2.0) < 0.001)
        #expect(result.blinds == blinds)
        #expect(abs(result.fitScore - 1.0) < 0.001)
    }

    @Test func defaultTournamentConfigurationFitsWithinTheBounds() throws {
        let result = try BlindFittingAlgorithm.fitBlinds(numRounds: 9, smallestChip: 50, startingChips: 5000)
        #expect(abs(result.calculatedGrowthRate - 1.7783) < 0.0001)
        #expect(result.blinds.count == 9)
        #expect(result.blinds.first == 50)
        #expect(result.blinds.last == 5000)
        #expect(result.blinds.allSatisfy { $0 % 50 == 0 })
        let steps = zip(result.blinds, result.blinds.dropFirst()).map { Double($1) / Double($0) }
        #expect(steps.allSatisfy { (minRate...maxRate).contains($0) }, "steps \(steps)")
        #expect(result.fitScore > 0.9)
    }

    @Test func calculatedGrowthRateIsTheAverageStep() throws {
        #expect(abs(try BlindFittingAlgorithm.fitBlinds(numRounds: 11, smallestChip: 25, startingChips: 2500).calculatedGrowthRate - 1.5849) < 0.0001)
        #expect(abs(try BlindFittingAlgorithm.fitBlinds(numRounds: 7, smallestChip: 100, startingChips: 6400).calculatedGrowthRate - 2.0) < 1e-9)
    }

    @Test func tooFewRoundsExceedsTheMaximumGrowthRate() {
        let error = message { try BlindFittingAlgorithm.fitBlinds(numRounds: 3, smallestChip: 25, startingChips: 5000) }
        #expect(error?.contains("growth rate 14.142 is too high") == true, "\(String(describing: error))")
    }

    @Test func tooManyRoundsFallsBelowTheMinimumGrowthRate() {
        let error = message { try BlindFittingAlgorithm.fitBlinds(numRounds: 50, smallestChip: 25, startingChips: 5000) }
        #expect(error?.contains("growth rate 1.114 is too low") == true, "\(String(describing: error))")
    }

    @Test func invalidInputsAreRejected() {
        #expect(throws: InvalidBlindInput.self) { try BlindFittingAlgorithm.fitBlinds(numRounds: 1, smallestChip: 25, startingChips: 5000) }
        #expect(throws: InvalidBlindInput.self) { try BlindFittingAlgorithm.fitBlinds(numRounds: 9, smallestChip: 0, startingChips: 5000) }
        #expect(throws: InvalidBlindInput.self) { try BlindFittingAlgorithm.fitBlinds(numRounds: 9, smallestChip: 100, startingChips: 50) }
    }

    @Test func levelsStrictlyIncreaseOrTheConfigurationIsRejected() {
        if let fit = try? BlindFittingAlgorithm.fitBlinds(numRounds: 5, smallestChip: 25, startingChips: 100) {
            #expect(zip(fit.blinds, fit.blinds.dropFirst()).allSatisfy { $1 > $0 })
        }
        if let fit = try? BlindFittingAlgorithm.fitBlinds(numRounds: 9, smallestChip: 25, startingChips: 1010) {
            #expect(fit.blinds.allSatisfy { $0 % 25 == 0 })
        }
    }

    @Test func anAverageRateInBandIsStillRejectedWhenWholeChipsCantClimbThatSlowly() {
        for (rounds, chip, stack) in [(15, 25, 1000), (5, 25, 100)] {
            do {
                _ = try BlindFittingAlgorithm.fitBlinds(numRounds: rounds, smallestChip: chip, startingChips: stack)
                Issue.record("\(rounds) rounds \(chip)->\(stack) was accepted")
            } catch let error as BlindLadderError {
                #expect(error.problem == .tooFlat)
                #expect(error.message.contains("too low") && error.message.contains("Try fewer rounds or larger starting chips"), "\(error.message)")
            } catch {
                Issue.record("\(error)")
            }
        }
    }

    @Test func aStackThatIsntAWholeNumberOfSmallestChipsIsRejectedWithTheNearestMultiples() {
        do {
            _ = try BlindFittingAlgorithm.fitBlinds(numRounds: 9, smallestChip: 25, startingChips: 1010)
            Issue.record("accepted")
        } catch let error as BlindLadderError {
            #expect(error.problem == .stackNotMultipleOfChip)
            #expect(error.message.contains("Try 1000 or 1025"), "\(error.message)")
        } catch {
            Issue.record("\(error)")
        }
    }

    @Test func feasibleStacksAreExactlyTheSlowestToFastestClimb() throws {
        #expect(BlindFittingAlgorithm.feasibleStackRange(numRounds: 9, smallestChip: 50) == 1_000...12_800)
        #expect(BlindFittingAlgorithm.isFeasible(numRounds: 9, smallestChip: 50, startingChips: 1_000))
        #expect(BlindFittingAlgorithm.isFeasible(numRounds: 9, smallestChip: 50, startingChips: 12_800))
        #expect(!BlindFittingAlgorithm.isFeasible(numRounds: 9, smallestChip: 50, startingChips: 950))
        #expect(!BlindFittingAlgorithm.isFeasible(numRounds: 9, smallestChip: 50, startingChips: 12_850))
        #expect(!BlindFittingAlgorithm.isFeasible(numRounds: 9, smallestChip: 50, startingChips: 1_025))
        #expect(try BlindFittingAlgorithm.fitBlinds(numRounds: 9, smallestChip: 50, startingChips: 1_000).blinds == [50, 100, 150, 200, 300, 400, 550, 750, 1_000])
        #expect(try BlindFittingAlgorithm.fitBlinds(numRounds: 9, smallestChip: 50, startingChips: 12_800).blinds == (0...8).map { 50 << $0 })
    }

    @Test func theDefaultLadderReadsLikeAPrintedBlindSheet() throws {
        #expect(try BlindFittingAlgorithm.fitBlinds(numRounds: 9, smallestChip: 50, startingChips: 5_000).blinds ==
            [50, 100, 150, 300, 500, 800, 1_500, 3_000, 5_000])
    }

    @Test func theFallbackLadderIsInBandWheneverTheConfigurationIsFeasible() {
        for (rounds, chip, stack) in [(9, 50, 5_000), (15, 25, 5_000), (9, 50, 1_000), (12, 1, 1_000), (30, 1, 50_000)] {
            let ladder = BlindLadderSearch.greedyLadder(rounds, chip, Int64(stack / chip)).map { $0 * Int64(chip) }
            #expect(ladder.first == Int64(chip))
            #expect(ladder.last == Int64(stack))
            #expect(zip(ladder, ladder.dropFirst()).allSatisfy { 13 * $0 <= 10 * $1 && $1 <= 2 * $0 }, "out of band: \(ladder)")
        }
    }

    @Test func consecutiveGrowthRatesWithinBounds() throws {
        let blinds = try BlindFittingAlgorithm.fitBlinds(numRounds: 12, smallestChip: 25, startingChips: 5000).blinds
        for (a, b) in zip(blinds, blinds.dropFirst()) {
            let rate = Double(b) / Double(a)
            #expect(rate >= minRate && rate <= maxRate, "\(a) -> \(b)")
        }
    }

    @Test func smoothNumbersPreferredAboveTheThreshold() throws {
        let blinds = try BlindFittingAlgorithm.fitBlinds(numRounds: 15, smallestChip: 25, startingChips: 5000).blinds
        let above = blinds.filter { $0 > BlindStructureConstants.smoothNumberThreshold }
        let smooth = above.filter { $0 % 10 == 0 }
        let percentage = above.isEmpty ? 100.0 : Double(smooth.count) / Double(above.count) * 100
        #expect(percentage >= 60.0, "\(blinds)")
    }
}
