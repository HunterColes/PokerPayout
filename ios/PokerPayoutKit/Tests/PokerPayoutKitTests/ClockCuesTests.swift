// Ports tournament-feature's domain/clock/ClockCuesTest.kt: the decisions and the playing. Its sound-pack
// cases (which slot each pack plays, a gone pack falling back to the classic) come with the packs in
// phase 5. ClockAnchorTests and ClockPhasesTests have no Kotlin test of their own: they check the rules
// written in TimeSource.kt and ClockPhases.kt.
import Testing
@testable import PokerPayoutKit

/// A monotonic clock that moves only when told to.
final class StepTime: TimeSource, @unchecked Sendable {
    var now: Int64 = 1_000_000
    var boot = 1
    var wallOffset: Int64 = 1_760_000_000_000
    func elapsedRealtimeMillis() -> Int64 { now }
    func wallClockMillis() -> Int64 { wallOffset + now }
    func bootCount() -> Int { boot }
}

/// Counts what the cues set off.
final class RecordingOutput: CueOutput {
    var sounds: [CueEvent] = []
    var buzzes: [SilentCue] = []
    var flashes: [SilentCue] = []
    func playSound(_ event: CueEvent) { sounds.append(event) }
    func vibrate(_ cue: SilentCue) { buzzes.append(cue) }
    func flash(_ cue: SilentCue) { flashes.append(cue) }
}

private let cueSound = ClockCue(kind: .sound, atMillis: 1_196_000)
private let change = ClockCue(kind: .levelChange, atMillis: 1_200_000)
private let warning = ClockCue(kind: .oneMinute, atMillis: 1_140_000)

@Suite struct ClockCuesTests {
    let time = StepTime()
    let output = RecordingOutput()

    func cues(_ switches: CueSwitches = CueSwitches()) -> ClockCues {
        ClockCues(output: output, switches: { switches }, time: time)
    }

    // decisions

    @Test func aLevelChangeVibratesAndFlashesItsOwnWay() {
        #expect(CueActions.of([change], vibrateOn: true, flashOn: true) == CueActions(sound: nil, vibrate: .levelChange, flash: .levelChange))
    }

    @Test func theMinuteWarningIsQuietButNotSilent() {
        #expect(CueActions.of([warning], vibrateOn: true, flashOn: true) == CueActions(sound: .oneMinute, vibrate: .oneMinute, flash: .oneMinute))
    }

    @Test func theCueSoundAloneVibratesNothing() {
        #expect(CueActions.of([cueSound], vibrateOn: true, flashOn: true) == CueActions(sound: .levelUp, vibrate: nil, flash: nil))
    }

    @Test func eachSwitchTurnsOffOnlyItsOwnCue() {
        #expect(CueActions.of([cueSound, change], vibrateOn: false, flashOn: true) == CueActions(sound: .levelUp, vibrate: nil, flash: .levelChange))
        #expect(CueActions.of([cueSound, change], vibrateOn: true, flashOn: false) == CueActions(sound: .levelUp, vibrate: .levelChange, flash: nil))
        #expect(CueActions.of([warning], vibrateOn: false, flashOn: false) == CueActions(sound: .oneMinute, vibrate: nil, flash: nil))
    }

    @Test func aLateLookThatPassesBothCallsOutTheChange() {
        let actions = CueActions.of([warning, cueSound, change], vibrateOn: true, flashOn: true)
        #expect(actions.vibrate == .levelChange)
        #expect(actions.flash == .levelChange)
        #expect(actions.sound == .levelUp)
    }

    @Test func aFreshInstallVibratesAndFlashes() {
        #expect(CueSwitches() == CueSwitches(vibrate: true, flash: true))
    }

    // playing

    @Test func playingACueSoundsBuzzesAndFlashesOnce() {
        let cues = cues()
        cues.play([cueSound])
        time.now += 4_000
        cues.play([change])
        #expect(output.sounds == [.levelUp])
        #expect(output.buzzes == [.levelChange])
        #expect(output.flashes == [.levelChange])
    }

    @Test func theSameCueFromTwoClocksPlaysOnce() {
        let cues = cues()
        cues.play([warning]) // the clock's screen
        time.now += 300
        cues.play([warning]) // another look, a moment later
        time.now += 3_700
        cues.play([cueSound])
        cues.play([cueSound])
        #expect(output.buzzes == [.oneMinute])
        // The minute's sound is asked for once and the cue sound once; the pack decides if the minute is silent
        #expect(output.sounds == [.oneMinute, .levelUp])
    }

    @Test func theSameCueAgainAfterAJumpBackPlaysAgain() {
        let cues = cues()
        cues.play([warning])
        time.now += 61_000 // jumped back a level and played up to the same warning again
        cues.play([warning])
        #expect(output.buzzes == [.oneMinute, .oneMinute])
    }

    @Test func switchedOffCuesDoNothingButTheCueSoundStillPlays() {
        cues(CueSwitches(vibrate: false, flash: false)).play([cueSound, change])
        #expect(output.buzzes.isEmpty)
        #expect(output.flashes.isEmpty)
        #expect(output.sounds == [.levelUp])
    }

    @Test func nothingCrossedPlaysNothing() {
        cues().play([])
        #expect(output.buzzes.isEmpty)
        #expect(output.sounds.isEmpty)
    }

    @Test func aBigMomentPlaysItsSoundAndNeverBuzzesOrFlashes() {
        let cues = cues()
        cues.playMoment(.bigMoment)
        cues.playMoment(.champion)
        #expect(output.sounds == [.bigMoment, .champion])
        #expect(output.buzzes.isEmpty)
        #expect(output.flashes.isEmpty)
    }

    // looking at a timeline

    @Test func lookingAcrossAChangePlaysItsSoundThenItsBuzzOnce() {
        let timeline = timeline()
        let cues = cues()
        cues.look(timeline, fromMillis: 1_195_000, toMillis: 1_197_000)
        time.now += 3_000
        cues.look(timeline, fromMillis: 1_197_000, toMillis: 1_200_000)
        cues.look(timeline, fromMillis: 1_197_000, toMillis: 1_200_000) // a second looker
        #expect(output.sounds == [.levelUp])
        #expect(output.buzzes == [.levelChange])
    }

    @Test func aLongerLeadMidLevelStillSoundsTheChangeOnce() {
        let timeline = timeline()
        var lead = ClockCueTimes.defaultLeadMillis
        let cues = ClockCues(output: output, switches: { CueSwitches() }, time: time, leadMillis: { lead })
        cues.look(timeline, fromMillis: 1_190_000, toMillis: 1_191_000)
        // A 10-second lead now puts this change's sound at 1,190,000, already behind the last look
        lead = 10_000
        time.now += 1_000
        cues.look(timeline, fromMillis: 1_191_000, toMillis: 1_192_000)
        time.now += 1_000
        cues.look(timeline, fromMillis: 1_192_000, toMillis: 1_193_000)
        #expect(output.sounds == [.levelUp])
    }

    @Test func nextAfterUsesTheCurrentLead() {
        let timeline = timeline()
        #expect(cues().nextAfter(timeline, elapsedMillis: 1_150_000) == 1_196_000)
        let longer = ClockCues(output: output, switches: { CueSwitches() }, time: time, leadMillis: { 10_000 })
        #expect(longer.nextAfter(timeline, elapsedMillis: 1_150_000) == 1_190_000)
    }
}

@Suite struct ClockAnchorTests {
    /// The boot time, unlike Android's boot count, moves when the phone's time is changed.
    @Test func aChangedPhoneTimeIsNoRestart() {
        let boot = 1_765_000_000
        func restarted(_ now: Int, uptimeSeconds: Int64 = 86_400) -> Bool {
            SystemTimeSource.restarted(bootTime: boot, uptimeMillis: uptimeSeconds * 1_000, bootTimeNow: now)
        }
        #expect(!restarted(boot))
        #expect(!restarted(boot + 1))
        #expect(!restarted(boot - 3_600))
        #expect(!restarted(boot + 3_600))
        // Restarted the moment the anchor was saved, and ten minutes later
        #expect(restarted(boot + 86_400))
        #expect(restarted(boot + 86_400 + 600))
        // Saved a minute after the phone was switched on
        #expect(!restarted(boot + 1, uptimeSeconds: 60))
        #expect(restarted(boot + 90, uptimeSeconds: 60))
    }

    let time = StepTime()

    @Test func aStoppedClockKeepsItsTime() {
        let anchor = ClockAnchor.stopped(90_000)
        time.now += 600_000
        #expect(anchor.elapsedAt(time) == 90_000)
        #expect(ClockAnchor.stopped(-5).elapsedMillis == 0)
    }

    @Test func aRunningClockCountsFromItsAnchorThroughSleep() {
        let anchor = ClockAnchor.runningFrom(90_000, time)
        time.now += 3_600_000 // an hour, asleep or not: the monotonic clock counts it
        #expect(anchor.elapsedAt(time) == 3_690_000)
    }

    @Test func aRebootFallsBackToTheWallClock() {
        let anchor = ClockAnchor.runningFrom(0, time)
        // Rebooted 20 minutes later: the monotonic clock restarted near zero
        time.boot = 2
        time.wallOffset += time.now + 1_200_000 - 5_000
        time.now = 5_000
        #expect(anchor.elapsedAt(time) == 1_200_000)
    }

    @Test func anUnknownBootTrustsTheMonotonicClockOnlyWhileItMovesForward() {
        let anchor = ClockAnchor(elapsedMillis: 0, running: true, realtimeMillis: time.now, wallMillis: time.wallClockMillis(), bootCount: -1)
        time.now += 60_000
        #expect(anchor.elapsedAt(time) == 60_000)
        // The monotonic clock went backward: a reboot, so the wall clock (still 60 s on) decides
        time.wallOffset += time.now
        time.now = 1_000
        time.wallOffset -= 1_000
        #expect(anchor.elapsedAt(time) == 60_000)
    }

    @Test func theWallClockGoingBackAfterARebootNeverGivesNegativeTime() {
        let anchor = ClockAnchor.runningFrom(30_000, time)
        time.boot = 2
        time.wallOffset -= 10_000_000
        #expect(anchor.elapsedAt(time) == 30_000)
    }
}

@Suite struct ClockPhasesTests {
    let time = StepTime()

    func state(running: Bool = true, finished: Bool = false, _ timeline: ClockTimeline = timeline(BreakSettings(everyLevels: 4))) -> SavedClockState {
        SavedClockState(anchor: running ? .runningFrom(0, time) : .stopped(0), timeline: timeline, finished: finished)
    }

    @Test func notStartedOrEmptyIsIdle() {
        #expect(ClockPhases.of(nil, elapsedMillis: 0) == .idle)
        #expect(ClockPhases.of(state(.empty), elapsedMillis: 0) == .idle)
    }

    @Test func runningIsALevelOrABreak() {
        #expect(ClockPhases.of(state(), elapsedMillis: 0) == .level)
        #expect(ClockPhases.of(state(), elapsedMillis: 4_799_999) == .level)
        #expect(ClockPhases.of(state(), elapsedMillis: 4_800_000) == .breakTime)
        #expect(ClockPhases.of(state(), elapsedMillis: 5_400_000) == .level)
    }

    @Test func pausedAndFinished() {
        #expect(ClockPhases.of(state(running: false), elapsedMillis: 4_800_000) == .paused)
        #expect(ClockPhases.of(state(finished: true), elapsedMillis: 0) == .finished)
        let clock = state()
        #expect(ClockPhases.of(clock, elapsedMillis: Int64(clock.timeline.endSeconds) * 1_000) == .finished)
    }

    @Test func theNextChangeIsTheNextSegmentsStartOrNothing() {
        #expect(ClockPhases.nextChange(state(), elapsedMillis: 0) == 1_200_000)
        #expect(ClockPhases.nextChange(state(), elapsedMillis: 4_800_000) == 5_400_000)
        #expect(ClockPhases.nextChange(state(running: false), elapsedMillis: 0) == nil)
        #expect(ClockPhases.nextChange(state(finished: true), elapsedMillis: 0) == nil)
        let clock = state()
        #expect(ClockPhases.nextChange(clock, elapsedMillis: Int64(clock.timeline.endSeconds) * 1_000) == nil)
    }
}
