// Ports tournament-feature's domain/clock/ClockPhases.kt, ClockPhase from core/audio/music/MusicAutoPlay.kt
// and SavedClock.State from domain/clock/SavedClock.kt. Reading the saved clock from storage is the app's.

/// Where the clock is, for the music ("Play with the clock"). The raw values are the Android names.
public enum ClockPhase: String, Sendable {
    /// Not started, or reset.
    case idle = "IDLE"
    /// Running, in a blind level.
    case level = "LEVEL"
    /// Running, in a break.
    case breakTime = "BREAK"
    /// Started and paused.
    case paused = "PAUSED"
    /// The last level has ended.
    case finished = "FINISHED"
}

/// A started clock: where it stands (`anchor`) and what it plays (`timeline`).
public struct SavedClockState: Equatable, Sendable {
    public var anchor: ClockAnchor
    public var timeline: ClockTimeline
    public var finished: Bool

    public init(anchor: ClockAnchor, timeline: ClockTimeline, finished: Bool) {
        self.anchor = anchor
        self.timeline = timeline
        self.finished = finished
    }
}

public enum ClockPhases {
    /// The phase of `clock` at `elapsedMillis` of play; not started (or reset) is `.idle`.
    public static func of(_ clock: SavedClockState?, elapsedMillis: Int64) -> ClockPhase {
        guard let clock, !clock.timeline.isEmpty else { return .idle }
        if clock.finished || elapsedMillis >= Int64(clock.timeline.endSeconds) * 1_000 { return .finished }
        if !clock.anchor.running { return .paused }
        return clock.timeline.segmentAt(Int(elapsedMillis / 1_000))?.isBreak == true ? .breakTime : .level
    }

    /// When the running `clock` next moves from one segment to another after `elapsedMillis` (the next
    /// level or break starts, or the game ends), in play milliseconds; nil when paused or over.
    public static func nextChange(_ clock: SavedClockState?, elapsedMillis: Int64) -> Int64? {
        guard let clock, clock.anchor.running, !clock.finished else { return nil }
        return clock.timeline.segments.lazy.map { Int64($0.endSeconds) * 1_000 }.first { $0 > elapsedMillis }
    }
}
