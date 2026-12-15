// Ports tournament-feature's domain/clock/ClockCueTimes.kt, and CueEvent from core/audio/packs/SoundPacks.kt.

/// The moments the clock can play a sound for: one slot each in a sound pack. The raw values are the
/// Android names.
public enum CueEvent: String, CaseIterable, Sendable {
    /// A new blind level starts.
    case levelUp = "LEVEL_UP"
    /// One minute left in a level or a break.
    case oneMinute = "ONE_MINUTE"
    /// A break starts.
    case breakStart = "BREAK_START"
    /// A break ends and play starts again.
    case breakEnd = "BREAK_END"
    /// The last level ends.
    case gameOver = "GAME_OVER"
    /// A big moment: the bubble, the final table, in the money, heads-up.
    case bigMoment = "BIG_MOMENT"
    /// One player left.
    case champion = "CHAMPION"
}

/// The moments the clock calls out.
public enum ClockCueKind: Sendable {
    /// The cue sound, a few seconds before a level, a break or the game ends, so it peaks on the change.
    case sound
    /// The level (or break) changes: vibrate and flash.
    case levelChange
    /// One minute left in a level or break: vibrate and flash.
    case oneMinute
}

/// One cue: what it is, when, in milliseconds of play, and the `event` it calls out.
public struct ClockCue: Equatable, Hashable, Sendable {
    public var kind: ClockCueKind
    public var atMillis: Int64
    public var event: CueEvent

    public init(kind: ClockCueKind, atMillis: Int64, event: CueEvent? = nil) {
        self.kind = kind
        self.atMillis = atMillis
        self.event = event ?? (kind == .oneMinute ? .oneMinute : .levelUp)
    }
}

/// When the clock's cues fall, from the timeline alone. Every segment has a cue sound a lead before its
/// end, a level change at its end, and a one-minute warning when it is longer than a minute. A segment
/// shorter than the lead has its sound at its start, played part way in so its peak still lands on the
/// change. Crossing-based: a cue sounds when a look at the clock passes it, so pausing or resuming can't
/// skip or repeat one, and one more than `graceMillis` stale stays silent rather than sounding late.
public enum ClockCueTimes {
    /// A cue this late is skipped rather than played late.
    public static let graceMillis: Int64 = 2_000
    /// The bundled packs' lead: from the cue sound's start to the change it peaks on (4 seconds).
    public static let defaultLeadMillis: Int64 = 4_000
    private static let warningMillis: Int64 = 60_000

    private struct Due {
        let cue: ClockCue
        let latestMillis: Int64
    }

    /// What the end of segment `index` is: a new level, a break starting or ending, or the end of the game.
    private static func changeAt(_ timeline: ClockTimeline, _ index: Int) -> CueEvent {
        let segments = timeline.segments
        guard index + 1 < segments.count else { return .gameOver }
        if segments[index + 1].isBreak { return .breakStart }
        if segments[index].isBreak { return .breakEnd }
        return .levelUp
    }

    /// The cue sound of segment `index`: `leadMillis` before its end, never before its start.
    private static func soundAt(_ timeline: ClockTimeline, _ index: Int, _ leadMillis: Int64) -> Int64 {
        let segment = timeline.segments[index]
        return max(Int64(segment.startSeconds) * 1_000, Int64(segment.endSeconds) * 1_000 - leadMillis)
    }

    private static func dueIn(_ timeline: ClockTimeline, _ index: Int, _ leadMillis: Int64) -> [Due] {
        let segment = timeline.segments[index]
        let change = changeAt(timeline, index)
        let end = Int64(segment.endSeconds) * 1_000
        let sound = soundAt(timeline, index, leadMillis)
        let warning = end - warningMillis
        var due: [Due] = []
        if Int64(segment.durationSeconds) * 1_000 > warningMillis {
            due.append(Due(cue: ClockCue(kind: .oneMinute, atMillis: warning, event: .oneMinute), latestMillis: warning + graceMillis))
        }
        // The cue sound keeps its old window: until graceMillis after the change itself
        due.append(Due(cue: ClockCue(kind: .sound, atMillis: sound, event: change), latestMillis: end + graceMillis))
        due.append(Due(cue: ClockCue(kind: .levelChange, atMillis: end, event: change), latestMillis: end + graceMillis))
        return due
    }

    private static func allDue(_ timeline: ClockTimeline, _ leadMillis: Int64) -> [Due] {
        timeline.segments.indices.flatMap { dueIn(timeline, $0, leadMillis) }
    }

    /// The cues passed between two looks at the clock, after `fromMillis` up to and including `toMillis`
    /// of play, leaving out any too stale to sound. The earlier change's sound comes first.
    public static func crossed(_ timeline: ClockTimeline, fromMillis: Int64, toMillis: Int64, leadMillis: Int64 = defaultLeadMillis) -> [ClockCue] {
        if toMillis <= fromMillis { return [] }
        return allDue(timeline, leadMillis)
            .filter { $0.cue.atMillis > fromMillis && $0.cue.atMillis <= toMillis && toMillis <= $0.latestMillis }
            .map(\.cue)
    }

    /// Every cue still ahead after `elapsedMillis` of play, the soonest first (iPhone only: the app
    /// schedules a notification for each, since iOS may not keep it running to look).
    public static func upcoming(_ timeline: ClockTimeline, afterMillis elapsedMillis: Int64, leadMillis: Int64 = defaultLeadMillis) -> [ClockCue] {
        allDue(timeline, leadMillis).map(\.cue).filter { $0.atMillis > elapsedMillis }.sorted { $0.atMillis < $1.atMillis }
    }

    /// When the next cue falls after `elapsedMillis` of play, or nil when none is left.
    public static func nextAfter(_ timeline: ClockTimeline, elapsedMillis: Int64, leadMillis: Int64 = defaultLeadMillis) -> Int64? {
        allDue(timeline, leadMillis).map(\.cue.atMillis).filter { $0 > elapsedMillis }.min()
    }

    /// How far into the sound file to start `cue` (a sound cue from `crossed` with the same `leadMillis`)
    /// when played at `nowMillis` of play, so its peak lands on the change. Any other cue starts at 0.
    public static func soundOffsetMillis(_ timeline: ClockTimeline, cue: ClockCue, nowMillis: Int64, leadMillis: Int64) -> Int64 {
        guard let index = timeline.segments.indices.first(where: {
            cue.kind == .sound && soundAt(timeline, $0, leadMillis) == cue.atMillis && changeAt(timeline, $0) == cue.event
        }) else { return 0 }
        let start = Int64(timeline.segments[index].endSeconds) * 1_000 - leadMillis
        return max(0, nowMillis - start)
    }
}
