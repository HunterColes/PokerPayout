// Ports core/src/test/.../utils/BlindSetupAdvisorTest.kt and property/BlindPropertiesTest.kt.
import Foundation
import Testing
@testable import PokerPayoutKit

private func check(_ hours: Int, _ round: Int, _ chip: Int, _ stack: Int) -> BlindSetupProblem? {
    BlindSetupAdvisor.check(durationMinutes: hours * 60, roundLengthMinutes: round, smallestChip: chip, startingChips: stack)
}

@Suite struct BlindSetupAdvisorTests {
    @Test func theDefaultSetupIsValid() {
        #expect(check(3, 20, 50, 5_000) == nil)
    }

    @Test func aDurationThatIsntWholeRoundsNamesTheLeftoverAndTheNearestRoundLength() throws {
        let problem = try #require(check(3, 25, 50, 5_000))
        #expect(problem.kind == .unevenRounds)
        #expect(problem.explanation == "3 hours doesn't divide into 25-minute rounds: that's 7 rounds with 5 minutes left over.")
        #expect(problem.fixes == [.useRoundLength(minutes: 20, levels: 9)])
        #expect(problem.fixes[0].label == "Use 20-min rounds (9 levels)")
    }

    @Test func tooSteepAClimbOffersMoreShorterRoundsAndTheNearestSmallerStack() throws {
        let problem = try #require(check(3, 20, 50, 50_000))
        #expect(problem.kind == .tooSteep)
        #expect(problem.explanation.contains("more than doubling"))
        #expect(problem.fixes == [.useRoundLength(minutes: 15, levels: 12), .useStartingChips(12_000)])
        #expect(problem.fixes[1].label == "Use 12,000 starting chips")
    }

    @Test func tooFlatAClimbOffersFewerLongerRoundsAndTheNearestBiggerStack() throws {
        let problem = try #require(check(8, 10, 100, 1_000))
        #expect(problem.kind == .tooFlat)
        #expect(problem.explanation.contains("less than 30%"))
        #expect(problem.fixes.first == .useRoundLength(minutes: 80, levels: 6))
        if case .useStartingChips = problem.fixes.last {} else { Issue.record("\(problem.fixes)") }
    }

    @Test func aStackThatCantBeMadeFromTheSmallestChipSuggestsTheNearestThatCan() throws {
        let problem = try #require(check(3, 20, 25, 1_010))
        #expect(problem.kind == .stackNotMultipleOfChip)
        #expect(problem.explanation == "Starting chips (1,010) can't be made from 25 chips. Use a multiple of 25.")
        #expect(problem.fixes == [.useStartingChips(1_000)])
    }

    @Test func aStackNoBiggerThanTheSmallestChipIsExplained() throws {
        let problem = try #require(check(3, 20, 100, 50))
        #expect(problem.kind == .stackTooSmall)
        #expect(problem.explanation == "Starting chips (50) must be more than the smallest chip (100).")
        #expect(problem.fixes == [.useStartingChips(2_000)])
    }

    @Test func aSuggestedStackNeverMakesABigBlindTooBigToCount() throws {
        let problem = try #require(check(17, 15, 10, 20_000))
        #expect(!problem.fixes.isEmpty)
        for case let .useStartingChips(chips) in problem.fixes { #expect(chips <= BlindFittingAlgorithm.maxStartingChips) }
        #expect(check(17, 15, 10, 1_200_000_000) != nil)
        #expect(throws: BlindLadderError.self) {
            try BlindStructureCalculator.generateSchedule(BlindStructureInput(players: 9, targetDurationMinutes: 17 * 60, smallestChip: 10, startingStack: 1_200_000_000, roundLengthMinutes: 15))
        }
    }

    @Test func roundsLongerThanHalfTheGameLeaveTooFewLevels() throws {
        let problem = try #require(check(1, 45, 50, 5_000))
        #expect(problem.kind == .tooFewRounds)
        #expect(problem.fixes == [.useRoundLength(minutes: 5, levels: 12)])
    }

    struct Setup: Equatable { var hours, round, chip, stack: Int }

    private func sweep(_ rounds: [Int], _ stacks: [Int]) -> [Setup] {
        (1...8).flatMap { hours in rounds.flatMap { round in [1, 5, 25, 50, 100].flatMap { chip in stacks.map { Setup(hours: hours, round: round, chip: chip, stack: $0) } } } }
    }

    @Test func everyOfferedFixGivesAValidSetup() {
        let problems = sweep([10, 15, 20, 25, 30, 40, 45, 60], [500, 1_000, 1_010, 2_500, 5_000, 7_500, 20_000, 50_000, 100_000])
            .compactMap { setup in check(setup.hours, setup.round, setup.chip, setup.stack).map { (setup, $0) } }
        for (setup, problem) in problems {
            for fix in problem.fixes {
                var fixed = setup
                switch fix {
                case let .useRoundLength(minutes, _): fixed.round = minutes
                case let .useStartingChips(chips): fixed.stack = chips
                }
                let after = check(fixed.hours, fixed.round, fixed.chip, fixed.stack)
                #expect(after == nil, "\(setup): \(fix) still fails: \(after?.explanation ?? "")")
            }
        }
        #expect(problems.count > 100, "got \(problems.count)")
    }

    @Test func anAcceptedSetupAlwaysBuildsASchedule() throws {
        for setup in sweep([10, 15, 20, 30, 60], [1_000, 5_000, 20_000]) where check(setup.hours, setup.round, setup.chip, setup.stack) == nil {
            let levels = try BlindStructureCalculator.generateSchedule(BlindStructureInput(players: 9, targetDurationMinutes: setup.hours * 60, smallestChip: setup.chip, startingStack: setup.stack, roundLengthMinutes: setup.round))
            #expect(levels.count == setup.hours * 60 / setup.round)
        }
    }
}

/// The blind rules as properties over seeded random setups.
@Suite struct BlindPropertyTests {
    struct Setup: Equatable, CustomStringConvertible {
        var hours, roundMinutes, chip, stack, anteFrom: Int
        var minutes: Int { hours * 60 }
        var input: BlindStructureInput {
            BlindStructureInput(players: 9, targetDurationMinutes: minutes, smallestChip: chip, startingStack: stack, roundLengthMinutes: roundMinutes, bigBlindAnteFromLevel: anteFrom)
        }
        func check() -> BlindSetupProblem? {
            BlindSetupAdvisor.check(durationMinutes: minutes, roundLengthMinutes: roundMinutes, smallestChip: chip, startingChips: stack)
        }
        func with(_ fix: BlindSetupFix) -> Setup {
            var copy = self
            switch fix {
            case let .useRoundLength(minutes, _): copy.roundMinutes = minutes
            case let .useStartingChips(chips): copy.stack = chips
            }
            return copy
        }
        var description: String { "\(hours)h/\(roundMinutes)min \(chip)->\(stack) ante@\(anteFrom)" }
    }

    static func setup(_ random: inout SeededRandom) -> Setup {
        let roundMinutes = Int.random(in: 0...3, using: &random) == 0 ? Int.random(in: 1...999, using: &random) : Int.random(in: 1...24, using: &random) * 5
        let mantissas = [1, 2, 3, 4, 5, 6, 7, 8, 10, 12, 15, 20, 25, 30, 40, 50, 60, 75, 80]
        let stack = Int.random(in: 0...2, using: &random) == 0
            ? Int.random(in: 1...999_999_999, using: &random)
            : min(mantissas.randomElement(using: &random)! * Int(pow(10.0, Double(Int.random(in: 0...7, using: &random)))), 999_999_999)
        return Setup(
            hours: Int.random(in: 1...24, using: &random), roundMinutes: roundMinutes,
            chip: SmallestChipChoices.values.randomElement(using: &random)!, stack: stack,
            anteFrom: Int.random(in: 0...12, using: &random)
        )
    }

    static func playable(_ random: inout SeededRandom) -> Setup {
        var current = setup(&random)
        for _ in 0..<3 {
            guard let problem = current.check() else { return current }
            guard let fix = problem.fixes.first else { break }
            current = current.with(fix)
        }
        if current.check() == nil { return current }
        return Setup(hours: 3, roundMinutes: 20, chip: current.chip, stack: current.chip * 100, anteFrom: current.anteFrom)
    }

    private func checkLevel(_ setup: Setup, _ level: BlindLevel, _ number: Int) {
        #expect(level.level == number, "\(setup)")
        #expect(level.smallBlind > 0 && level.bigBlind == 2 * level.smallBlind, "\(setup): level \(number)")
        let anteExpected = (1...max(number, 1)).contains(setup.anteFrom) ? level.bigBlind : 0
        #expect(level.ante == anteExpected, "\(setup): level \(number) has ante \(level.ante), expected \(anteExpected)")
        #expect(level.roundStartMinute == (number - 1) * setup.roundMinutes, "\(setup): level \(number)")
    }

    @Test func theAdvisorAcceptsExactlyTheSetupsTheCalculatorCanBuild() {
        var random = SeededRandom(seed: 2026_1008_21)
        for _ in 0..<2_000 {
            let setup = Self.setup(&random)
            let problem = setup.check()
            let built = Result { try BlindStructureCalculator.generateSchedule(setup.input) }
            if problem == nil {
                switch built {
                case let .success(levels): #expect(levels.count == setup.minutes / setup.roundMinutes, "\(setup)")
                case let .failure(error): Issue.record("\(setup): accepted, but not built: \(error)")
                }
            } else if ![.unevenRounds, .tooFewRounds].contains(problem!.kind) {
                if case let .success(levels) = built { Issue.record("\(setup): refused (\(problem!.kind)) but built \(levels.map(\.smallBlind))") }
            }
        }
    }

    @Test func everyLadderBuiltKeepsEveryRuleAndOvertimeKeepsDoubling() throws {
        var random = SeededRandom(seed: 2026_1008_22)
        for _ in 0..<2_000 {
            let setup = Self.playable(&random)
            let levels = try BlindStructureCalculator.generateSchedule(setup.input)
            let smallBlinds = levels.map(\.smallBlind)
            #expect(smallBlinds.first == setup.chip, "\(setup)")
            #expect(smallBlinds.last == setup.stack, "\(setup)")
            #expect(smallBlinds.allSatisfy { $0 % setup.chip == 0 }, "\(setup): \(smallBlinds)")
            for (from, to) in zip(smallBlinds, smallBlinds.dropFirst()) {
                #expect(to * 10 >= from * 13 && to <= 2 * from, "\(setup): \(from) -> \(to) in \(smallBlinds)")
            }
            for (index, level) in levels.enumerated() { checkLevel(setup, level, index + 1) }
            var withOvertime = levels
            for _ in 0..<BlindStructureCalculator.maxOvertimeLevels {
                guard let next = BlindStructureCalculator.generateNextOvertimeLevel(withOvertime, roundLengthMinutes: setup.roundMinutes, bigBlindAnteFromLevel: setup.anteFrom) else { break }
                #expect(next.smallBlind == 2 * withOvertime.last!.smallBlind, "\(setup)")
                checkLevel(setup, next, withOvertime.count + 1)
                withOvertime.append(next)
            }
        }
    }

    @Test func everyRefusedSetupSaysWhyAndEveryFixItOffersWorks() {
        var random = SeededRandom(seed: 2026_1008_23)
        for _ in 0..<2_000 {
            let setup = Self.setup(&random)
            guard let problem = setup.check() else { continue }
            #expect(!problem.explanation.trimmingCharacters(in: .whitespaces).isEmpty, "\(setup)")
            for fix in problem.fixes {
                let fixed = setup.with(fix)
                #expect(fixed != setup, "\(setup): the fix '\(fix.label)' changes nothing")
                let after = fixed.check()
                #expect(after == nil, "\(setup): the fix '\(fix.label)' still fails: \(after?.explanation ?? "")")
            }
        }
    }
}
