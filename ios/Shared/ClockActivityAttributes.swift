import ActivityKit
import Foundation

/// The clock on the Lock Screen and in the Dynamic Island (phase 5; it stands in for Android's live-clock
/// notification). Built into both the app and the widget extension. The time left counts down by itself
/// (`Text(timerInterval:)`), so there are no per-second updates; the app updates the rest at each change,
/// pause and resume, whenever it is running. It goes stale at the change and then shows the level
/// after, so one change with the app asleep still reads right.
struct ClockActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable, Sendable {
        /// "Level 6", "Level 10 · overtime", "Break 2".
        var title: String
        /// "Blinds 750 / 1,500, ante 1,500", or on a break "Back at Level 9: 5,000 / 10,000".
        var detail: String
        /// "Next 1,500 / 3,000", "Next: 10-min break", "Final level"; nil on a break.
        var next: String?
        /// The level or break, running: from its start to its end, on the wall clock.
        var startsAt: Date
        var endsAt: Date
        /// Paused: the time left in it, frozen.
        var paused: Bool
        var remainingSeconds: Int
        var onBreak: Bool
        var finished: Bool
        /// The level or break after this one, for the change iOS doesn't wake the app for: past
        /// `endsAt` the activity is stale, and shows this one counting down to `thenEndsAt` instead.
        var thenTitle: String?
        var thenDetail: String?
        var thenEndsAt: Date?
    }

    /// "Poker night".
    var name: String
}
