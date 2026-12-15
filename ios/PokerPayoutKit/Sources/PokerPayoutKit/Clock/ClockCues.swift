// Ports tournament-feature's domain/clock/ClockCues.kt: SilentCue, CueActions and the rules of ClockCues
// (which cues a look passed, at which lead, and that each plays once), with the custom cue sound (its
// file, its peak, a missing file falling back to the pack). Deliberate difference: the sound itself goes
// through `CueOutput`, which the app backs with the picked sound pack (an empty slot is silent) and the
// app's copy of the custom file.

/// The quiet cues (PP-083): a vibration and a gold flash of the clock, for a muted phone or a quiet room.
public enum SilentCue: Sendable {
    /// The level (or break) has changed: three long pulses, two gold flashes.
    case levelChange
    /// One minute left: two short taps, one flash.
    case oneMinute
}

/// What the cues crossed at one look set off, given the Sound section's switches: the `sound` of one
/// event from the sound pack (nil for none), and at most one vibration and one flash.
public struct CueActions: Equatable, Sendable {
    public var sound: CueEvent?
    public var vibrate: SilentCue?
    public var flash: SilentCue?

    public init(sound: CueEvent?, vibrate: SilentCue?, flash: SilentCue?) {
        self.sound = sound
        self.vibrate = vibrate
        self.flash = flash
    }

    public static func of(_ crossed: [ClockCue], vibrateOn: Bool, flashOn: Bool) -> CueActions {
        let kinds = Set(crossed.map(\.kind))
        // A level change outranks the minute warning when one look passes both (a late look)
        let silent: SilentCue? = kinds.contains(.levelChange) ? .levelChange : kinds.contains(.oneMinute) ? .oneMinute : nil
        // So does the change's sound (the cue sound's moment) over the minute's
        let sound = crossed.first { $0.kind == .sound }?.event ?? crossed.first { $0.kind == .oneMinute }?.event
        return CueActions(sound: sound, vibrate: vibrateOn ? silent : nil, flash: flashOn ? silent : nil)
    }
}

/// Where the cues go: the sound pack's sound for an event, the vibration and the clock's flash.
public protocol CueOutput: AnyObject {
    func playSound(_ event: CueEvent)
    func vibrate(_ cue: SilentCue)
    func flash(_ cue: SilentCue)
    /// Plays the custom cue sound's file `uri` from `offsetMillis` in, stopping with a short fade at
    /// `endMillis` (0: to the end); false when it can't be opened, and then the pack's sound plays.
    func playFile(_ uri: String, offsetMillis: Int64, endMillis: Int64) -> Bool
}

public extension CueOutput {
    func playFile(_ uri: String, offsetMillis: Int64, endMillis: Int64) -> Bool { false }
}

/// The Sound section's switches for the quiet cues. A fresh install has both on.
public struct CueSwitches: Equatable, Sendable {
    public var vibrate: Bool
    public var flash: Bool

    public init(vibrate: Bool = true, flash: Bool = true) {
        self.vibrate = vibrate
        self.flash = flash
    }
}

/// Plays the clock's cues. With a custom cue sound on (`CustomCueSoundPrefs`), the four change sounds
/// play the host's file instead, started its peak before the change (part way in when the look comes
/// late), so the peak lands on the change. A file that can't be opened sets `cue_custom_missing` and the
/// pack's sound plays at the packs' lead instead. The minute warning and the big moments stay on the pack.
/// The clock's lookers ask `crossed` and `nextAfter` here, so they use the same
/// lead. Two lookers may report the same cue (on iPhone, the clock's screen and a look on coming back to
/// the app): each cue plays once, as one reported again within `sameCueMillis` (on the monotonic clock)
/// is the same moment.
public final class ClockCues {
    private let output: CueOutput
    private let switches: () -> CueSwitches
    private let time: TimeSource
    private let lead: (() -> Int64)?
    private let custom: CustomCueSoundPrefs?

    /// The cues played lately, with when (monotonic).
    private var played: [ClockCue: Int64] = [:]
    /// The changes whose sound played lately, with when (monotonic), keyed by the change's end on the
    /// timeline: a switch of the lead moves a change's sound cue, and it must still play once.
    private var sounded: [ChangeKey: Int64] = [:]
    /// The lead the last `crossed` used, to carry a cue across the lead switching mid-level.
    private var lastLead: Int64?

    public init(
        output: CueOutput,
        switches: @escaping () -> CueSwitches,
        time: TimeSource,
        custom: CustomCueSoundPrefs? = nil,
        leadMillis: (() -> Int64)? = nil
    ) {
        self.output = output
        self.switches = switches
        self.time = time
        self.custom = custom
        self.lead = leadMillis
    }

    /// Play time from the cue sound's start to the change: the custom sound's peak, else the packs' lead
    /// (a test may pass its own).
    public func leadMillis() -> Int64 { lead?() ?? custom?.playing?.peakMillis ?? ClockCueTimes.defaultLeadMillis }

    /// The cues a look passed, after `fromMillis` up to `toMillis` of play, at the current lead. When the
    /// lead changed since the last look, a change's sound also counts as passed when it was still ahead at
    /// the old lead and is due at the new one, so the switch doesn't skip it; `play` keeps it from repeating.
    public func crossed(_ timeline: ClockTimeline, fromMillis: Int64, toMillis: Int64, lead: Int64? = nil) -> [ClockCue] {
        let lead = lead ?? leadMillis()
        let before = lastLead ?? lead
        lastLead = lead
        let crossed = ClockCueTimes.crossed(timeline, fromMillis: fromMillis, toMillis: toMillis, leadMillis: lead)
        if before == lead { return crossed }
        let sounds = ClockCueTimes.crossed(timeline, fromMillis: min(fromMillis, fromMillis + before - lead), toMillis: toMillis, leadMillis: lead)
            .filter { $0.kind == .sound }
        return sounds + crossed.filter { $0.kind != .sound }
    }

    /// When the next cue falls after `elapsedMillis` of play, at the current lead.
    public func nextAfter(_ timeline: ClockTimeline, elapsedMillis: Int64) -> Int64? {
        ClockCueTimes.nextAfter(timeline, elapsedMillis: elapsedMillis, leadMillis: leadMillis())
    }

    /// Looks at `timeline` between two looks of play and plays what was crossed.
    public func look(_ timeline: ClockTimeline, fromMillis: Int64, toMillis: Int64) {
        let lead = leadMillis()
        play(crossed(timeline, fromMillis: fromMillis, toMillis: toMillis, lead: lead), look: Look(timeline: timeline, nowMillis: toMillis, lead: lead))
    }

    /// Plays what the `crossed` cues call for, leaving out any already played.
    public func play(_ crossed: [ClockCue]) { play(crossed, look: nil) }

    private func play(_ crossed: [ClockCue], look: Look?) {
        if crossed.isEmpty { return }
        let now = time.elapsedRealtimeMillis()
        played = played.filter { (0..<Self.sameCueMillis).contains(now - $0.value) }
        sounded = sounded.filter { (0..<Self.sameChangeMillis).contains(now - $0.value) }
        let fresh = crossed.filter { cue in
            played[cue] == nil && !(cue.kind == .sound && sounded[changeOf(cue, look)] != nil)
        }
        for cue in fresh { played[cue] = now }
        for cue in fresh where cue.kind == .sound { sounded[changeOf(cue, look)] = now }
        let switches = switches()
        let actions = CueActions.of(fresh, vibrateOn: switches.vibrate, flashOn: switches.flash)
        if let event = actions.sound {
            let cue = fresh.first { $0.kind == .sound }
            let handled = cue.map { Self.changeEvents.contains(event) && playCustom($0, look) } ?? false
            if !handled { output.playSound(event) }
        }
        if let vibrate = actions.vibrate { output.vibrate(vibrate) }
        if let flash = actions.flash { output.flash(flash) }
    }

    /// Plays the custom sound for the change sound `cue`; false when the pack's should play instead (custom
    /// off, or the file can't be opened). An unopened file is marked missing; when the packs' cue time is
    /// still ahead, it is left for the look that crosses it (true here, so nothing plays early).
    private func playCustom(_ cue: ClockCue, _ look: Look?) -> Bool {
        guard let custom, let sound = custom.playing else { return false }
        let lead = sound.peakMillis
        let at = look?.nowMillis ?? cue.atMillis
        let offset = look.map { ClockCueTimes.soundOffsetMillis($0.timeline, cue: cue, nowMillis: at, leadMillis: lead) } ?? 0
        let opened = output.playFile(sound.uri, offsetMillis: offset, endMillis: sound.endMillis)
        if !opened {
            custom.setMissing(true)
            // The packs' cue for this change comes at the default lead: a later look crosses it as usual
            played[cue] = nil
            sounded[changeOf(cue, look)] = nil
            lastLead = ClockCueTimes.defaultLeadMillis
        }
        let packAt = look.flatMap { look in
            look.timeline.segments.first { soundAt($0, lead) == cue.atMillis }.map { soundAt($0, ClockCueTimes.defaultLeadMillis) }
        }
        return opened || (packAt.map { at < $0 } ?? false)
    }

    /// PP-111: a big moment's sound (`.bigMoment`, `.champion`). The moment itself shows on the clock, so
    /// it neither vibrates nor flashes.
    public func playMoment(_ event: CueEvent) { output.playSound(event) }

    /// The same cue reported again within this long is the one already played. A real second pass (after
    /// a jump back or a nudge) is at least a minute away, since every level and break is.
    static let sameCueMillis: Int64 = 5_000
    /// A change's sound is played once within this long, whatever lead found it. Longer than any lead plus
    /// the grace, shorter than a level, so a real second pass still plays.
    static let sameChangeMillis: Int64 = 55_000
    /// The sounds timed to peak on a change: the only ones a custom sound replaces.
    static let changeEvents: Set<CueEvent> = [.levelUp, .breakStart, .breakEnd, .gameOver]

    /// One look at the clock: its `timeline`, the play time `nowMillis` and the `lead` its cues were found with.
    private struct Look {
        let timeline: ClockTimeline
        let nowMillis: Int64
        let lead: Int64
    }

    /// Which change a sound cue calls out: its end in play time, or the cue itself without a look.
    private enum ChangeKey: Hashable {
        case end(Int64)
        case cue(ClockCue)
    }

    private func changeOf(_ cue: ClockCue, _ look: Look?) -> ChangeKey {
        guard let look, let segment = look.timeline.segments.first(where: { soundAt($0, look.lead) == cue.atMillis }) else {
            return .cue(cue)
        }
        return .end(Int64(segment.endSeconds) * 1_000)
    }

    /// Where a segment's cue sound falls at `lead`: `lead` before its end, never before its start.
    private func soundAt(_ segment: ClockSegment, _ lead: Int64) -> Int64 {
        max(Int64(segment.startSeconds) * 1_000, Int64(segment.endSeconds) * 1_000 - lead)
    }
}
