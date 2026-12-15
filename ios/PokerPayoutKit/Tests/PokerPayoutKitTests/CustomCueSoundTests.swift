// Ports core's audio/custom/CustomCueSoundPreferencesTest.kt and tournament-feature's
// domain/clock/CustomCueTimingTest.kt, with the same inputs. Left out: `preloadLeavesTheCustomSoundAlone`
// (the iPhone has no preload) and `theClocksScreenAndTheNotificationPlayEachChangeOnce` (the iPhone has
// one looker, the clock's screen; the notifications are scheduled ahead, not played by a second looker).
// Android checks the classic pack's file (`R.raw.blind_level_up`); here the event the pack is asked for.
import Testing
@testable import PokerPayoutKit

/// The phone's values in a dictionary: what a restart reads is what was written.
final class MemoryValues: PhoneValues {
    var saved: [String: Any] = [:]
    func bool(_ key: String) -> Bool? { saved[key] as? Bool }
    func string(_ key: String) -> String? { saved[key] as? String }
    func int64(_ key: String) -> Int64? { saved[key] as? Int64 }
    func set(_ key: String, _ value: Bool) { saved[key] = value }
    func set(_ key: String, _ value: String) { saved[key] = value }
    func set(_ key: String, _ value: Int64) { saved[key] = value }
    func remove(_ key: String) { saved[key] = nil }
}

private let uri = "content://picked/cue.mp3"

@Suite struct CustomCueSoundPrefsTests {
    let values = MemoryValues()

    @Test func nothingPickedIsOffWithNoSoundAndNothingMissing() {
        let prefs = CustomCueSoundPrefs(values)
        #expect(!prefs.isOn)
        #expect(prefs.sound == nil)
        #expect(!prefs.isMissing)
    }

    @Test func thePickedFileItsPeakAndEndSurviveARestartUnderTheSixKeys() {
        let before = CustomCueSoundPrefs(values)
        before.setSound(CustomCueSound(uri: uri, lengthMillis: 12_000, peakMillis: 4_000, endMillis: 9_000))
        before.setOn(true)
        before.setMissing(true)

        let after = CustomCueSoundPrefs(values) // a new instance: what a restart reads
        #expect(after.isOn)
        #expect(after.isMissing)
        #expect(after.sound == CustomCueSound(uri: uri, lengthMillis: 12_000, peakMillis: 4_000, endMillis: 9_000))
        #expect(Set(values.saved.keys) == Set(CustomCueSoundPrefs.allKeys))
        #expect(values.saved["cue_custom_on"] as? Bool == true)
        #expect(values.saved["cue_custom_uri"] as? String == uri)
        #expect(values.saved["cue_custom_length_ms"] as? Int64 == 12_000)
        #expect(values.saved["cue_custom_peak_ms"] as? Int64 == 4_000)
        #expect(values.saved["cue_custom_end_ms"] as? Int64 == 9_000)
        #expect(values.saved["cue_custom_missing"] as? Bool == true)
    }

    @Test func thePeakStaysWithinTheFileAndTheEndBetweenThePeakAndTheFilesEnd() {
        let prefs = CustomCueSoundPrefs(values)
        prefs.setSound(CustomCueSound(uri: uri, lengthMillis: 10_000))

        prefs.setPeak(15_000)
        #expect(prefs.sound?.peakMillis == 10_000)
        prefs.setPeak(-5)
        #expect(prefs.sound?.peakMillis == 0)

        prefs.setPeak(3_000)
        prefs.setEnd(1_000)
        #expect(prefs.sound?.endMillis == 3_000)
        prefs.setEnd(20_000)
        #expect(CustomCueSoundPrefs(values).sound?.endMillis == 10_000)
        prefs.setEnd(0)
        #expect(CustomCueSoundPrefs(values).sound?.endMillis == 0) // 0 plays to the end

        // A later peak pulls the end along
        prefs.setEnd(5_000)
        prefs.setPeak(7_000)
        #expect(prefs.sound == CustomCueSound(uri: uri, lengthMillis: 10_000, peakMillis: 7_000, endMillis: 7_000))
    }

    @Test func valuesSavedOutOfRangeReadBackClamped() {
        values.set("cue_custom_uri", uri)
        values.set("cue_custom_length_ms", Int64(8_000))
        values.set("cue_custom_peak_ms", Int64(9_000))
        values.set("cue_custom_end_ms", Int64(99_000))
        #expect(CustomCueSoundPrefs(values).sound == CustomCueSound(uri: uri, lengthMillis: 8_000, peakMillis: 8_000, endMillis: 8_000))
    }

    @Test func pickingANewFileClearsMissingAndClearingForgetsTheFileAndTurnsItOff() {
        let prefs = CustomCueSoundPrefs(values)
        prefs.setSound(CustomCueSound(uri: uri, lengthMillis: 10_000))
        prefs.setOn(true)
        prefs.setMissing(true)

        prefs.setPeak(2_000) // the same file: still missing
        #expect(prefs.isMissing)
        prefs.setSound(CustomCueSound(uri: "content://picked/other.ogg", lengthMillis: 5_000))
        #expect(!prefs.isMissing)

        prefs.clear()
        #expect(prefs.sound == nil)
        #expect(!prefs.isOn)
    }
}

/// Plays the pack's sounds and, when it opens, the custom file, remembering each start.
final class FilePlayingOutput: CueOutput {
    var sounds: [CueEvent] = []
    var opens = true
    /// Each start of the file: (play time, offset into the file).
    var starts: [(Int64, Int64)] = []
    var tries: [(String, Int64, Int64)] = []
    var playNow: Int64 = 0
    func playSound(_ event: CueEvent) { sounds.append(event) }
    func vibrate(_ cue: SilentCue) {}
    func flash(_ cue: SilentCue) {}
    func playFile(_ uri: String, offsetMillis: Int64, endMillis: Int64) -> Bool {
        tries.append((uri, offsetMillis, endMillis))
        if opens { starts.append((playNow, offsetMillis)) }
        return opens
    }
}

/// The custom cue sound's timing (#21, epic #2): with a fake clock and a fake player, the file starts its
/// peak before each change, part way in when the look comes late, so the peak lands on the change; an
/// unreadable file falls back to the pack's sound at the packs' lead; switching custom mid-level neither
/// repeats nor skips a cue.
@Suite struct CustomCueTimingTests {
    static let peak: Int64 = 8_000
    static let defaultLead: Int64 = 4_000
    static let file = "content://picked/cue.ogg"

    let values = MemoryValues()
    let output = FilePlayingOutput()
    let time = StepTime()
    /// Ten 1-minute levels.
    let timeline = ClockTimeline.build(
        regularLevels: (1...10).map { BlindLevel(level: $0, smallBlind: 25 * $0, bigBlind: 50 * $0, ante: 0, roundStartMinute: $0 - 1) },
        roundLengthMinutes: 1
    )
    var custom: CustomCueSoundPrefs { CustomCueSoundPrefs(values) }

    func pickFile(peak: Int64 = peak, on: Bool = true) {
        custom.setSound(CustomCueSound(uri: Self.file, lengthMillis: 10_000, peakMillis: peak))
        custom.setOn(on)
    }

    func cues() -> ClockCues {
        ClockCues(output: output, switches: { CueSwitches() }, time: time, custom: custom)
    }

    /// Looks at the clock at each play time in `looks`, as a looker does, from `from`.
    func lookAt(_ cues: ClockCues, _ looks: [Int64], from: Int64 = 0) {
        var seen = from
        for now in looks {
            output.playNow = now
            time.now = 5_000_000 + now
            cues.look(timeline, fromMillis: seen, toMillis: now)
            seen = now
        }
    }

    func everySecond(from start: Int64, count: Int) -> [Int64] { (0..<Int64(count)).map { start + $0 * 1_000 } }

    func expectPeakOnChange(_ start: (Int64, Int64), change: Int64 = 60_000) {
        let peak = start.0 + (Self.peak - start.1)
        #expect(abs(peak - change) <= 100, "peak at \(peak), change at \(change)")
    }

    @Test func aLookOnTimeStartsTheFileItsPeakBeforeTheChange() {
        pickFile()
        lookAt(cues(), everySecond(from: 0, count: 60))
        #expect(output.starts.count == 1)
        #expect(output.starts.first.map { $0 == (52_000, 0) } == true)
        output.starts.first.map { expectPeakOnChange($0) }
        #expect(!output.sounds.contains(.levelUp))
    }

    @Test func aLateLookStartsPartWayInAndThePeakStillLands() {
        pickFile()
        lookAt(cues(), [51_000, 52_700, 53_700])
        #expect(output.starts.count == 1)
        #expect(output.starts.first.map { $0 == (52_700, 700) } == true)
        output.starts.first.map { expectPeakOnChange($0) }
    }

    @Test func theFileEndIsPassedToThePlayer() {
        custom.setSound(CustomCueSound(uri: Self.file, lengthMillis: 10_000, peakMillis: Self.peak, endMillis: 9_000))
        custom.setOn(true)
        lookAt(cues(), [51_000, 52_000])
        #expect(output.tries.count == 1)
        #expect(output.tries.first.map { $0 == (Self.file, 0, 9_000) } == true)
    }

    @Test func theLooksWakeForTheCustomCue() {
        pickFile()
        #expect(cues().leadMillis() == Self.peak)
        #expect(cues().nextAfter(timeline, elapsedMillis: 1_000) == 52_000)
        custom.setOn(false)
        #expect(cues().nextAfter(timeline, elapsedMillis: 1_000) == 56_000)
    }

    @Test func anUnreadableFilePlaysThePacksSoundAtThePacksLead() {
        pickFile()
        output.opens = false
        let cues = cues()

        lookAt(cues, [51_000, 52_000, 53_000, 54_000, 55_000])
        #expect(output.tries.count == 1)
        #expect(output.tries.first.map { $0 == (Self.file, 0, 0) } == true)
        #expect(output.sounds.isEmpty) // not 8 s early
        #expect(custom.isMissing)

        lookAt(cues, [56_000, 57_000, 60_000], from: 55_000)
        #expect(output.sounds == [.levelUp])
        #expect(cues.leadMillis() == Self.defaultLead)
        // The next level's change tries no file again
        lookAt(cues, everySecond(from: 61_000, count: 60), from: 60_000)
        #expect(output.tries.count == 1)
        #expect(output.sounds == [.levelUp, .levelUp])
    }

    @Test func anUnreadableFileFoundByALateLookPlaysThePackAtOnce() {
        pickFile()
        output.opens = false
        lookAt(cues(), [50_000, 57_000])
        #expect(output.sounds == [.levelUp])
        #expect(custom.isMissing)
    }

    @Test func customOffPlaysThePackAndNoFile() {
        pickFile(on: false)
        lookAt(cues(), everySecond(from: 0, count: 60))
        #expect(output.tries.isEmpty)
        #expect(output.sounds == [.levelUp])
    }

    @Test func theMinuteWarningAndTheBigMomentsStayOnThePack() {
        pickFile()
        let cues = cues()
        cues.play([ClockCue(kind: .oneMinute, atMillis: 60_000)])
        cues.playMoment(.champion)
        #expect(output.tries.isEmpty)
        #expect(output.sounds == [.oneMinute, .champion])
    }

    @Test func theSettingSurvivesARestart() {
        pickFile()
        let again = ClockCues(output: output, switches: { CueSwitches() }, time: time, custom: CustomCueSoundPrefs(values))
        lookAt(again, [51_000, 52_000])
        #expect(output.starts.count == 1)
        #expect(output.starts.first.map { $0 == (52_000, 0) } == true)
    }

    // hardening

    @Test func switchingCustomOnMidLevelBetweenLooksNeitherSkipsNorRepeats() {
        let cues = cues()
        lookAt(cues, [51_000, 53_000]) // the pack's cue (56 s) is still ahead
        pickFile() // its 52 s start has passed between the looks
        lookAt(cues, [54_000, 55_000, 56_000, 57_000, 60_000], from: 53_000)

        #expect(output.starts.count == 1)
        #expect(output.starts.first.map { $0 == (54_000, 2_000) } == true)
        output.starts.first.map { expectPeakOnChange($0) }
        #expect(output.sounds.isEmpty)
    }

    @Test func switchingCustomOffAfterItPlayedDoesNotPlayThePackToo() {
        pickFile()
        let cues = cues()
        lookAt(cues, [51_000, 52_000, 53_000])
        custom.setOn(false)
        lookAt(cues, [54_000, 56_000, 57_000, 60_000], from: 53_000)

        #expect(output.starts.count == 1)
        #expect(output.sounds.isEmpty)
        // The next change plays the pack, once
        lookAt(cues, everySecond(from: 61_000, count: 60), from: 60_000)
        #expect(output.sounds == [.levelUp])
    }

    @Test func switchingCustomOffBeforeItsCuePlaysThePackOnTime() {
        pickFile()
        let cues = cues()
        lookAt(cues, [50_000, 51_000])
        custom.setOn(false)
        lookAt(cues, [52_000, 55_000, 56_000], from: 51_000)
        #expect(output.starts.isEmpty)
        #expect(output.sounds == [.levelUp])
    }

    @Test func aCueTheDeviceSleptThroughStaysSilent() {
        pickFile()
        lookAt(cues(), [51_000, 62_500]) // past the change plus the grace
        #expect(output.starts.isEmpty)
        #expect(output.sounds.isEmpty)
    }
}
