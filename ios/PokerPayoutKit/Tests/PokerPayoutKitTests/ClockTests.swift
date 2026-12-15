// Ports tournament-feature's domain/clock/ClockTimelineTest.kt, ClockLevelsTest.kt, ClockCueTimesTest.kt
// and domain/moments/BigMomentsTest.kt. MomentTracker's own tests on Android run with the clock's
// ViewModel (BigMomentsClockTest); MomentTrackerTests here check its rules on their own.
import Testing
@testable import PokerPayoutKit

private let defaultLevels = try! BlindStructureCalculator.generateSchedule(
    BlindStructureInput(players: 10, targetDurationMinutes: 180, smallestChip: 50, startingStack: 5_000, roundLengthMinutes: 20)
)

func timeline(_ breaks: BreakSettings = BreakSettings(), chipSet: ChipSetChips? = nil) -> ClockTimeline {
    ClockTimeline.build(regularLevels: defaultLevels, roundLengthMinutes: 20, breaks: breaks, smallestChip: 50, chipSet: chipSet)
}

func breaks(of timeline: ClockTimeline) -> [BreakSegment] { timeline.segments.compactMap(\.asBreak) }

@Suite struct ClockTimelineTests {
    @Test func withoutBreaksLevelsRunBackToBackThenThreeOvertimeLevels() {
        let timeline = timeline()
        #expect(timeline.segments.count == 12)
        #expect(timeline.segments.map(\.startSeconds) == (0..<12).map { $0 * 1_200 })
        #expect(timeline.regularEndSeconds == 10_800)
        #expect(timeline.endSeconds == 14_400)
        #expect(timeline.levels.filter(\.isOvertime).map(\.level.smallBlind) == [10_000, 20_000, 40_000])
    }

    @Test func breaksFollowEveryNthLevelButNeverTheLastRegularLevel() {
        let timeline = timeline(BreakSettings(everyLevels: 4, lengthMinutes: 10, message: " Last rebuy "))
        let breaks = breaks(of: timeline)
        #expect(breaks.map(\.afterLevel) == [4, 8])
        #expect(breaks.map(\.startSeconds) == [4_800, 10_200])
        #expect(breaks.allSatisfy { $0.durationSeconds == 600 && $0.message == "Last rebuy" })
        #expect(timeline.levels[4].startSeconds == 5_400)
        #expect(timeline.regularEndSeconds == 12_000)
        #expect(PokerPayoutKitTests.timeline(BreakSettings(everyLevels: 9)).segments.allSatisfy { !$0.isBreak })
    }

    @Test func lookingUpTheClockCrossesIntoABreakAndOutOfItOnTheExactSecond() {
        let timeline = timeline(BreakSettings(everyLevels: 4))
        #expect(timeline.segmentAt(4_799)?.asLevel?.level.level == 4)
        #expect(timeline.segmentAt(4_800)?.asBreak?.number == 1)
        #expect(timeline.segmentAt(5_399)?.isBreak == true)
        #expect(timeline.segmentAt(5_400)?.asLevel?.level.level == 5)
        #expect(timeline.nextLevelAfter(timeline.segmentIndexAt(4_800))?.level.level == 5)
        #expect(timeline.segmentAt(1_000_000) == timeline.segments.last)
    }

    @Test func overtimeLevelsAreRevealedAsTheClockReachesThem() {
        let timeline = timeline()
        #expect(timeline.overtimeLevelsRevealedAt(10_799) == 0)
        #expect(timeline.overtimeLevelsRevealedAt(10_800) == 1)
        #expect(timeline.overtimeLevelsRevealedAt(14_400) == 3)
        #expect(timeline.visibleSegmentsAt(0).count == 9)
        #expect(timeline.visibleSegmentsAt(10_800).count == 10)
    }

    @Test func colorUpsLandOnTheLevelTheChipDropsOutAtOrTheFirstBreakAfterIt() {
        let noBreaks = timeline()
        let onLevels = Dictionary(uniqueKeysWithValues: noBreaks.levels.filter { !$0.colorUp.isEmpty }.map { ($0.level.level, $0.colorUp) })
        #expect(onLevels == [4: [50], 7: [100], 8: [500], 9: [1_000]])
        let withBreaks = timeline(BreakSettings(everyLevels: 4))
        #expect(breaks(of: withBreaks).map(\.colorUp) == [[50], [100, 500, 1_000]])
        #expect(withBreaks.levels.allSatisfy { $0.colorUp.isEmpty })
    }

    @Test func withoutAChipSetEachChipGoesIntoTheNextChipUpOfACommonHomeSet() {
        #expect(breaks(of: timeline(BreakSettings(everyLevels: 4))).map(\.colorUpSwaps) == [
            [ColorUpSwap(chip: 50, into: 100)],
            [ColorUpSwap(chip: 100, into: 500), ColorUpSwap(chip: 500, into: 1_000), ColorUpSwap(chip: 1_000, into: 5_000)],
        ])
    }

    private let ownSet = ChipSetChips(chips: [
        ChipRef(colour: .orange, value: 50), ChipRef(colour: .pink, value: 250),
        ChipRef(colour: .yellow, value: 1_000), ChipRef(colour: .brown, value: 5_000),
    ])

    @Test func withYourChipSetItsChipsColorUpEachIntoTheNextOfYoursStillInPlay() {
        let noBreaks = timeline(chipSet: ownSet)
        let swaps = Dictionary(uniqueKeysWithValues: noBreaks.levels.filter { !$0.colorUp.isEmpty }.map { ($0.level.level, $0.colorUpSwaps) })
        #expect(swaps == [
            7: [ColorUpSwap(chip: 50, into: 250)],
            8: [ColorUpSwap(chip: 250, into: 1_000)],
            9: [ColorUpSwap(chip: 1_000, into: 5_000)],
        ])
        let everyFour = BreakSettings(everyLevels: 4)
        let breaks = breaks(of: timeline(everyFour, chipSet: ownSet))
        #expect(breaks.map(\.colorUp) == [[], [50, 250, 1_000]])
        #expect(breaks[1].colorUpSwaps == [ColorUpSwap(chip: 50, into: 5_000), ColorUpSwap(chip: 250, into: 5_000), ColorUpSwap(chip: 1_000, into: 5_000)])
        #expect(timeline(everyFour).segments.map(\.startSeconds) == timeline(everyFour, chipSet: ownSet).segments.map(\.startSeconds))
    }

    @Test func aChipSetThatCantPayTheFirstSmallBlindKeepsTheCommonHomeSetsColorUps() {
        let noFifty = ChipSetChips(chips: [ChipRef(colour: .black, value: 100), ChipRef(colour: .purple, value: 500)])
        let breaks = BreakSettings(everyLevels: 4)
        #expect(timeline(breaks, chipSet: noFifty).segments == timeline(breaks).segments)
        #expect(timeline(breaks, chipSet: nil).segments == timeline(breaks).segments)
    }

    @Test func noLevelsNoTimeline() {
        #expect(ClockTimeline.build(regularLevels: [], roundLengthMinutes: 20).isEmpty)
        #expect(ClockTimeline.empty.segmentIndexAt(0) == -1)
    }
}

@Suite struct ClockLevelsTests {
    private func setup(roundLengthMinutes: Int = TournamentDefaults.roundLengthMinutes, smallestChip: Int = TournamentDefaults.smallestChip,
                       startingChips: Int = TournamentDefaults.startingChips, anteFromLevel: Int = 0) -> BlindStructureInput {
        BlindStructureInput(
            players: TournamentDefaults.playerCount, targetDurationMinutes: TournamentDefaults.gameDurationHours * 60,
            smallestChip: smallestChip, startingStack: startingChips, roundLengthMinutes: roundLengthMinutes, bigBlindAnteFromLevel: anteFromLevel
        )
    }

    @Test func aPlayableSetupClimbsFromTheSmallestChipToTheStackOneLevelPerRound() {
        let built = ClockLevels.of(setup())
        #expect(built.problem == nil)
        #expect(built.levels.count == 9)
        #expect(built.levels.first?.smallBlind == TournamentDefaults.smallestChip)
        #expect(built.levels.last?.smallBlind == TournamentDefaults.startingChips)
        #expect(built.levels.map(\.level) == Array(1...9))
    }

    @Test func theBigBlindAnteStartsAtItsLevel() {
        let built = ClockLevels.of(setup(anteFromLevel: 4))
        #expect(built.levels.prefix(3).allSatisfy { $0.ante == 0 })
        #expect(built.levels.dropFirst(3).allSatisfy { $0.ante == $0.bigBlind })
    }

    @Test func aSetupThatCantBePlayedSaysWhyAndHasNoLevels() {
        let uneven = ClockLevels.of(setup(roundLengthMinutes: 25))
        #expect(uneven.problem?.kind == .unevenRounds)
        #expect(uneven.levels.isEmpty)
        let tooSmall = ClockLevels.of(setup(smallestChip: 100, startingChips: 50))
        #expect(tooSmall.problem?.kind == .stackTooSmall)
        #expect(tooSmall.levels.isEmpty)
    }
}

@Suite struct ClockCueTimesTests {
    private let round: Int64 = 1_200_000
    private let minuteLevels = ClockTimeline.build(
        regularLevels: [BlindLevel(level: 1, smallBlind: 50, bigBlind: 100, ante: 0, roundStartMinute: 0), BlindLevel(level: 2, smallBlind: 100, bigBlind: 200, ante: 0, roundStartMinute: 1)],
        roundLengthMinutes: 1
    )

    private func crossed(_ timeline: ClockTimeline, _ from: Int64, _ to: Int64, _ lead: Int64 = ClockCueTimes.defaultLeadMillis) -> [ClockCue] {
        ClockCueTimes.crossed(timeline, fromMillis: from, toMillis: to, leadMillis: lead)
    }

    private func nextAfter(_ timeline: ClockTimeline, _ elapsed: Int64, _ lead: Int64 = ClockCueTimes.defaultLeadMillis) -> Int64? {
        ClockCueTimes.nextAfter(timeline, elapsedMillis: elapsed, leadMillis: lead)
    }

    private func soundOffset(_ timeline: ClockTimeline, _ cue: ClockCue, _ now: Int64, _ lead: Int64) -> Int64 {
        ClockCueTimes.soundOffsetMillis(timeline, cue: cue, nowMillis: now, leadMillis: lead)
    }

    /// One look a second, as the clock's screen looks.
    private func everySecond(_ timeline: ClockTimeline, _ from: Int64, _ to: Int64, _ lead: Int64 = ClockCueTimes.defaultLeadMillis) -> [ClockCue] {
        let first = from / 1_000 + 1
        let last = to / 1_000
        guard first <= last else { return [] }
        return (first...last).flatMap { second in crossed(timeline, second * 1_000 - 1_000, second * 1_000, lead) }
    }

    @Test func eachLevelHasItsMinuteWarningItsCueSoundAndItsChangeInThatOrder() {
        #expect(everySecond(timeline(), 0, round) == [
            ClockCue(kind: .oneMinute, atMillis: round - 60_000),
            ClockCue(kind: .sound, atMillis: round - 4_000),
            ClockCue(kind: .levelChange, atMillis: round),
        ])
    }

    @Test func aLookSeesOnlyWhatItPassedTheFirstMomentItPassesIt() {
        let timeline = timeline()
        let warning = round - 60_000
        #expect(crossed(timeline, 0, warning - 1).isEmpty)
        #expect(crossed(timeline, warning - 1_000, warning) == [ClockCue(kind: .oneMinute, atMillis: warning)])
        #expect(crossed(timeline, warning, warning + 1_000).isEmpty)
        #expect(crossed(timeline, warning - 1_000, warning - 1_000).isEmpty)
    }

    @Test func aCueSleptThroughByMoreThanTwoSecondsStaysSilent() {
        let timeline = timeline()
        #expect(crossed(timeline, round - 5_000, round + ClockCueTimes.graceMillis).map(\.kind) == [.sound, .levelChange])
        #expect(crossed(timeline, round - 5_000, round + ClockCueTimes.graceMillis + 1).isEmpty)
        let warning = round - 60_000
        #expect(crossed(timeline, warning - 1_000, warning + 3_000).isEmpty)
    }

    /// iPhone only: every cue ahead, however far, the soonest first (the notifications are scheduled
    /// from it), and the same cues a look a second would pass.
    @Test func upcomingListsEveryCueAheadSoonestFirst() {
        let timeline = timeline()
        let ahead = ClockCueTimes.upcoming(timeline, afterMillis: 0)
        #expect(ahead.map(\.atMillis) == ahead.map(\.atMillis).sorted())
        #expect(ahead.filter { $0.kind == .sound }.count == timeline.segments.count)
        #expect(Array(ahead.prefix(3)) == everySecond(timeline, 0, round))
        #expect(ClockCueTimes.upcoming(timeline, afterMillis: round - 4_000).first == ClockCue(kind: .levelChange, atMillis: round))
        #expect(ClockCueTimes.upcoming(timeline, afterMillis: Int64(timeline.endSeconds) * 1_000).isEmpty)
    }

    @Test func breaksHaveTheSameCues() {
        let withBreaks = timeline(BreakSettings(everyLevels: 4, lengthMinutes: 10))
        let breakOne = breaks(of: withBreaks)[0]
        let breakEnd = Int64(breakOne.startSeconds + breakOne.durationSeconds) * 1_000
        #expect(everySecond(withBreaks, Int64(breakOne.startSeconds) * 1_000, breakEnd) == [
            ClockCue(kind: .oneMinute, atMillis: breakEnd - 60_000),
            ClockCue(kind: .sound, atMillis: breakEnd - 4_000, event: .breakEnd),
            ClockCue(kind: .levelChange, atMillis: breakEnd, event: .breakEnd),
        ])
    }

    @Test func eachChangeSaysWhatItIsForTheSoundPack() {
        let withBreaks = timeline(BreakSettings(everyLevels: 4, lengthMinutes: 10))
        let all = everySecond(withBreaks, 0, Int64(withBreaks.endSeconds) * 1_000)
        let changes = all.filter { $0.kind == .sound }.map(\.event)
        let level = CueEvent.levelUp
        #expect(changes == [level, level, level, .breakStart, .breakEnd, level, level, level, .breakStart, .breakEnd, level, level, level, .gameOver])
        #expect(all.filter { $0.kind == .levelChange }.map(\.event) == changes)
        #expect(all.filter { $0.kind == .oneMinute }.allSatisfy { $0.event == .oneMinute })
    }

    @Test func aMinuteLongLevelHasNoMinuteWarning() {
        let cues = everySecond(minuteLevels, 0, Int64(minuteLevels.endSeconds) * 1_000)
        #expect(!cues.contains { $0.kind == .oneMinute })
        #expect(cues.filter { $0.kind == .levelChange }.count == minuteLevels.segments.count)
        #expect(cues.filter { $0.kind == .sound }.count == minuteLevels.segments.count)
    }

    @Test func theNextCueIsTheEarliestOneStillAhead() {
        let timeline = timeline()
        let end = Int64(timeline.endSeconds) * 1_000
        #expect(nextAfter(timeline, 0) == round - 60_000)
        #expect(nextAfter(timeline, round - 60_000) == round - 4_000)
        #expect(nextAfter(timeline, round - 4_000) == round)
        #expect(nextAfter(timeline, round) == 2 * round - 60_000)
        #expect(nextAfter(timeline, end - 1) == end)
        #expect(nextAfter(timeline, end) == nil)
    }

    @Test func theCueSoundKeepsItsOldTimingExactly() {
        let timeline = timeline(BreakSettings(everyLevels: 3, lengthMinutes: 5))
        let end = Int64(timeline.endSeconds) * 1_000
        #expect(everySecond(timeline, 0, end).filter { $0.kind == .sound }.map(\.atMillis) == timeline.segments.map { Int64($0.endSeconds) * 1_000 - 4_000 })
        #expect(crossed(timeline, -1, end).filter { $0.kind == .sound }.map(\.atMillis) == [end - 4_000])
    }

    @Test func a1Lead8000OnA60SecondLevel() throws {
        let lead: Int64 = 8_000
        let sounds = everySecond(minuteLevels, 0, 60_000, lead).filter { $0.kind == .sound }
        #expect(sounds == [ClockCue(kind: .sound, atMillis: 52_000)])
        #expect(nextAfter(minuteLevels, 51_000, lead) == 52_000)
        let cue = try #require(sounds.first)
        #expect(soundOffset(minuteLevels, cue, 52_000, lead) == 0)
        #expect(soundOffset(minuteLevels, cue, 53_500, lead) == 1_500)
        let late = try #require(crossed(minuteLevels, 51_000, 53_500, lead).first { $0.kind == .sound })
        let peakAt = 53_500 + (lead - soundOffset(minuteLevels, late, 53_500, lead))
        #expect(abs(peakAt - 60_000) <= 100, "peak at \(peakAt)")
    }

    @Test func a2ASegmentShorterThanTheLead() throws {
        let lead: Int64 = 63_000
        let start = Int64(minuteLevels.segments[1].startSeconds) * 1_000
        let sounds = crossed(minuteLevels, start - 1_000, start, lead).filter { $0.kind == .sound }
        #expect(sounds == [ClockCue(kind: .sound, atMillis: start, event: .levelUp)])
        #expect(soundOffset(minuteLevels, try #require(sounds.first), start, lead) == 3_000)
        #expect(nextAfter(minuteLevels, start - 1_000, lead) == start)
    }

    @Test func a2OneLookCrossingTwoCueSounds() {
        let lead: Int64 = 63_000
        let sounds = crossed(minuteLevels, -1, 60_000, lead).filter { $0.kind == .sound }
        #expect(sounds.map(\.atMillis) == [0, 60_000])
        #expect(soundOffset(minuteLevels, sounds[0], 60_000, lead) == lead)
        #expect(soundOffset(minuteLevels, sounds[1], 60_000, lead) == 3_000)
    }

    @Test func a3PausedBeforeTheSoundAndResumedAfterItsTime() {
        let lead: Int64 = 8_000
        let timeline = timeline()
        let soundAt = round - lead
        let beforePause = everySecond(timeline, 0, soundAt - 1_000, lead) + crossed(timeline, soundAt - 1_000, soundAt - 500, lead)
        #expect(!beforePause.contains { $0.kind == .sound })
        #expect(crossed(timeline, soundAt - 500, soundAt - 500, lead).isEmpty)
        let resumed = crossed(timeline, soundAt - 500, soundAt + 700, lead).filter { $0.kind == .sound }
        #expect(resumed == [ClockCue(kind: .sound, atMillis: soundAt)])
        #expect(soundOffset(timeline, resumed[0], soundAt + 700, lead) == 700)
        let after = crossed(timeline, soundAt + 700, soundAt + 2_000, lead) + crossed(timeline, soundAt + 2_000, soundAt + 2_000, lead) +
            everySecond(timeline, soundAt + 2_000, round, lead)
        #expect(!after.contains { $0.kind == .sound })
    }

    @Test func a4Lead0TheSoundFallsOnTheChangeItself() {
        let timeline = timeline()
        let atChange = crossed(timeline, round - 1_000, round, 0)
        #expect(atChange == [ClockCue(kind: .sound, atMillis: round), ClockCue(kind: .levelChange, atMillis: round)])
        #expect(soundOffset(timeline, atChange[0], round, 0) == 0)
        #expect(!crossed(timeline, round - 5_000, round - 1_000, 0).contains { $0.kind == .sound })
    }

    @Test func a4TheDefaultLeadIsTheOld4Seconds() {
        let timeline = timeline(BreakSettings(everyLevels: 3, lengthMinutes: 5))
        let end = Int64(timeline.endSeconds) * 1_000
        #expect(everySecond(timeline, 0, end) == everySecond(timeline, 0, end, 4_000))
        for elapsed in stride(from: Int64(0), through: end, by: 30_000) {
            #expect(nextAfter(timeline, elapsed) == nextAfter(timeline, elapsed, 4_000))
        }
    }

    @Test func h1ALeadLongerThanTheWholeTimeline() {
        let end = Int64(minuteLevels.endSeconds) * 1_000
        let lead = end + 10_000
        let sounds = everySecond(minuteLevels, -1_000, end, lead).filter { $0.kind == .sound }
        #expect(sounds.map(\.atMillis) == minuteLevels.segments.map { Int64($0.startSeconds) * 1_000 })
        #expect(nextAfter(minuteLevels, -1, lead) == 0)
        for (segment, cue) in zip(minuteLevels.segments, sounds) {
            let start = Int64(segment.startSeconds) * 1_000
            #expect(soundOffset(minuteLevels, cue, start, lead) == start - (Int64(segment.endSeconds) * 1_000 - lead))
        }
        let last = sounds[sounds.count - 1]
        #expect(soundOffset(minuteLevels, last, last.atMillis - 30_000, lead) >= 0)
    }

    @Test func h2ALeadAtTheLastSegment() throws {
        let lead: Int64 = 8_000
        let timeline = timeline()
        let end = Int64(timeline.endSeconds) * 1_000
        let found = crossed(timeline, end - lead - 1_000, end - lead, lead)
        #expect(found.count == 1)
        let sound = try #require(found.first)
        #expect(sound == ClockCue(kind: .sound, atMillis: end - lead, event: .gameOver))
        #expect(nextAfter(timeline, end - lead - 1, lead) == end - lead)
        #expect(soundOffset(timeline, sound, end - lead + 500, lead) == 500)
        #expect(soundOffset(timeline, sound, end - lead - 2_000, lead) == 0)
        #expect(nextAfter(timeline, end, lead) == nil)
    }
}

@Suite struct BigMomentsTests {
    private func reached(_ players: Int, left: Int, paid: Int = 3, seats: Int = 9) -> Set<BigMoment> {
        BigMoments.reached(Field(players: players, left: left, paid: paid, seatsPerTable: seats))
    }

    @Test func theMockupsNightOfNineThreePaidOnOneTable() {
        #expect(reached(9, left: 9) == [])
        #expect(reached(9, left: 5) == [])
        #expect(reached(9, left: 4) == [.bubble])
        #expect(reached(9, left: 3) == [.bubble, .inTheMoney])
        #expect(reached(9, left: 2) == [.bubble, .inTheMoney, .headsUp])
        #expect(reached(9, left: 1) == Set(BigMoment.allCases).subtracting([.finalTable]))
    }

    @Test func aNightOnTwoTablesReachesTheFinalTableWhenEveryoneLeftFitsOne() {
        #expect(reached(14, left: 10) == [])
        #expect(reached(14, left: 9) == [.finalTable])
        #expect(reached(14, left: 6, seats: 6) == [.finalTable])
        #expect(reached(14, left: 7, seats: 6) == [])
        #expect(reached(14, left: 1) == Set(BigMoment.allCases))
    }

    @Test func aMomentTheNightStartedAtIsNoMoment() {
        #expect(reached(4, left: 4) == [])
        #expect(reached(4, left: 3) == [.inTheMoney])
        #expect(reached(9, left: 9, seats: 9) == [])
        #expect(reached(2, left: 2, paid: 1) == [])
        #expect(reached(2, left: 1, paid: 1) == [.inTheMoney, .champion])
        #expect(reached(3, left: 3, paid: 3) == [])
    }

    @Test func nothingPaidSoNoBubbleAndNoMoneyButHeadsUpAndAChampion() {
        #expect(reached(6, left: 2, paid: 0) == [.headsUp])
        #expect(reached(6, left: 1, paid: 0) == [.headsUp, .champion])
    }

    @Test func whenOneKnockoutReachesTwoMomentsTheBiggerOneShows() {
        #expect(BigMoments.headline(reached(6, left: 2, paid: 2).subtracting(reached(6, left: 3, paid: 2))) == .headsUp)
        #expect(BigMoments.headline(reached(6, left: 2, paid: 1).subtracting(reached(6, left: 3, paid: 1))) == .headsUp)
        #expect(BigMoments.headline(reached(6, left: 1, paid: 1).subtracting(reached(6, left: 2, paid: 1))) == .champion)
        #expect(BigMoments.headline([.bubble, .finalTable]) == .finalTable)
        #expect(BigMoments.headline([.finalTable, .inTheMoney]) == .inTheMoney)
        #expect(BigMoments.headline([]) == nil)
    }

    @Test func theChampionsCueIsTheChampionsEveryOtherMomentSharesOne() {
        #expect(Set(BigMoment.allCases.filter { $0 != .champion }.map(\.cue)) == [.bigMoment])
        #expect(BigMoment.champion.cue == .champion)
    }

    @Test func oneKnockoutAtATimeEachMomentComesOnceAndUndoTakesThemBackInTurn() {
        var random = SeededRandom(seed: 2026_1009_111)
        for _ in 0..<300 {
            let players = Int.random(in: 2...30, using: &random)
            let paid = min(Int.random(in: 0...30, using: &random), players)
            let seats = Int.random(in: 3...10, using: &random)
            let field = { (left: Int) in Field(players: players, left: left, paid: paid, seatsPerTable: seats) }
            var before = BigMoments.reached(field(players))
            #expect(before.isEmpty)
            var seen: [BigMoment] = []
            for left in stride(from: players - 1, through: 1, by: -1) {
                let now = BigMoments.reached(field(left))
                #expect(now.isSuperset(of: before), "a knockout to \(left) left lost \(before.subtracting(now))")
                seen += now.subtracting(before)
                before = now
            }
            #expect(seen.count == Set(seen).count, "a moment came twice: \(seen)")
            #expect(seen.contains(.champion) && (players <= 2 || seen.contains(.headsUp)), "\(seen)")
            for left in 2...players {
                let now = BigMoments.reached(field(left))
                #expect(before.isSuperset(of: now), "an Undo to \(left) left brought \(now.subtracting(before))")
                before = now
            }
            #expect(before.isEmpty)
        }
    }
}

@Suite struct MomentTrackerTests {
    final class MemoryStore: MomentMarksStore {
        var marked: [String: Int]?
        var out = 0
        var writes = 0
        func bigMomentsMarked() -> [String: Int]? { marked }
        func bigMomentsOut() -> Int { out }
        func setBigMoments(_ marked: [String: Int], out: Int) {
            self.marked = marked
            self.out = out
            writes += 1
        }
    }

    private func field(_ left: Int) -> Field { Field(players: 9, left: left, paid: 3, seatsPerTable: 9) }

    @Test func aKnockoutBringsEachMomentOnceAndARestartMarksNothingAgain() {
        let store = MemoryStore()
        let tracker = MomentTracker(store: store)
        #expect(tracker.look(field(9)).fresh.isEmpty)
        #expect(tracker.look(field(4)).headline == .bubble)
        #expect(tracker.look(field(4)).fresh.isEmpty) // a second look at the same field
        #expect(tracker.look(field(3)).headline == .inTheMoney)
        // A restart: a new tracker over the same marks shows nothing again
        #expect(MomentTracker(store: store).look(field(3)).fresh.isEmpty)
    }

    @Test func anUndoTakesTheMomentAwaySoItShowsAgain() {
        let tracker = MomentTracker(store: MemoryStore())
        _ = tracker.look(field(9))
        _ = tracker.look(field(4))
        let undone = tracker.look(field(5))
        #expect(undone.fresh.isEmpty)
        #expect(!undone.marked.contains(.bubble))
        #expect(tracker.look(field(4)).headline == .bubble)
    }

    @Test func aLateEntryNeitherBringsNorTakesAMoment() {
        let tracker = MomentTracker(store: MemoryStore())
        _ = tracker.look(field(9))
        _ = tracker.look(field(4))
        // A late entry: one more player, one more left, the same number out
        let late = tracker.look(Field(players: 10, left: 5, paid: 3, seatsPerTable: 9))
        #expect(late.fresh.isEmpty)
        #expect(late.marked.contains(.bubble))
        #expect(tracker.look(Field(players: 10, left: 4, paid: 3, seatsPerTable: 9)).fresh.isEmpty)
    }

    @Test func theFirstLookTakesWhatIsReachedAsOldNewsAndWritesOnlyOnAChange() {
        let store = MemoryStore()
        let tracker = MomentTracker(store: store)
        #expect(tracker.look(field(3)).fresh.isEmpty)
        #expect(store.marked == ["BUBBLE": 6, "IN_THE_MONEY": 6])
        let writes = store.writes
        _ = tracker.look(field(3))
        #expect(store.writes == writes)
    }
}
