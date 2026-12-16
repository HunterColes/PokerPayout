import ActivityKit
import Foundation
import PokerPayoutKit
import UIKit
import UserNotifications

/// The clock out of sight (phase 5), standing in for Android's live-clock notification and foreground
/// service, which iOS doesn't have:
///
/// - **Notifications**, one at each cue sound while the clock runs (a level, a break, the end, and a
///   minute left where the pack has a sound for it), with that sound, so the room hears the change with
///   the app in the background or the phone locked. They are scheduled ahead (iOS keeps at most 64) and
///   rescheduled on every change: pause, resume, a jump, a nudge, an edit, the pack or the bell. In the
///   app itself they don't show; the app plays the sounds. With the app's own music playing the app stays
///   awake in the background and plays them there too, so the next notification comes without its sound.
/// - **A Live Activity** on the Lock Screen and in the Dynamic Island: the level, the blinds, what's next
///   and the time left, which counts down by itself. iOS lets the app change it only while the app runs,
///   so at a change in the background the notification calls it, and the activity catches up as soon as
///   the app wakes.
@MainActor
final class LiveClock {
    static let shared = LiveClock()

    private var lastKey: String?
    private var asked = false
    private static let maxNotifications = 60
    private static let prefix = "clock-cue-"
    /// The sounds a custom cue sound replaces (the Kit's `ClockCues.changeEvents`).
    private static let changeEvents: Set<CueEvent> = [.levelUp, .breakStart, .breakEnd, .gameOver]

    /// Brings the notifications and the Live Activity up to date with the clock, if anything changed.
    func sync(_ state: ClockState, elapsedMillis: Int64, now: Date = .now) {
        let setup = state.setup
        let index = state.segmentIndex
        let key = [
            "\(setup.clockStarted)", "\(setup.clockRunning)", "\(setup.clockFinished)", "\(index)",
            "\(setup.clockAnchor.elapsedMillis)", "\(setup.clockAnchor.realtimeMillis)", "\(state.timeline.endSeconds)",
            "\(state.timeline.segments.count)", PhoneSettings.soundPack.id, "\(PhoneSettings.muted)", "\(state.playersLeft)",
            CueSoundFiles.prefs.playing.map { "\($0.uri)/\($0.peakMillis)/\($0.playedMillis)" } ?? "pack",
            appPlaysNext(state, elapsedMillis: elapsedMillis),
        ].joined(separator: "|")
        // A Live Activity can only start with the app on screen: one refused at launch is asked again
        let activityMissing = setup.clockStarted && !setup.clockFinished && UIApplication.shared.applicationState == .active
            && Activity<ClockActivityAttributes>.activities.isEmpty
        guard key != lastKey || activityMissing else { return }
        if key == lastKey {
            activity(state, elapsedMillis: elapsedMillis, now: now)
            return
        }
        lastKey = key
        if setup.clockStarted && !asked {
            asked = true
            Task {
                // iOS refuses notifications added before the host allows them: schedule them again once they do
                if (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) == true { lastKey = nil }
            }
        }
        schedule(state, elapsedMillis: elapsedMillis, now: now)
        activity(state, elapsedMillis: elapsedMillis, now: now)
    }

    // MARK: - Notifications

    /// While the music plays: the cue the app will play itself, so each one is scheduled in its turn. It moves
    /// on 2 s after a cue, so its notification has arrived before they are all scheduled again.
    private func appPlaysNext(_ state: ClockState, elapsedMillis: Int64) -> String {
        guard MusicPlayer.shared.playing, state.setup.clockRunning else { return "asleep" }
        let lead = CueSoundFiles.prefs.playing?.peakMillis ?? ClockCueTimes.defaultLeadMillis
        let next = ClockCueTimes.upcoming(state.timeline, afterMillis: max(elapsedMillis - 2_000, 0), leadMillis: lead).first
        return "awake \(next?.atMillis ?? -1)"
    }

    private func schedule(_ state: ClockState, elapsedMillis: Int64, now: Date) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        guard state.running, !state.finished else { return }
        let timeline = state.timeline
        let pack = PhoneSettings.soundPack
        let muted = PhoneSettings.muted
        // The custom cue sound: the change notifications come its peak early with its cut copy, so the peak
        // lands on the change; without a copy (it couldn't be written) they keep the pack, at its lead
        CueSoundFiles.prepareNotificationSound()
        let custom = CueSoundFiles.notificationSound.flatMap { name in CueSoundFiles.prefs.playing.map { (name, $0.peakMillis) } }
        let cues = ClockCueTimes.upcoming(timeline, afterMillis: elapsedMillis, leadMillis: custom?.1 ?? ClockCueTimes.defaultLeadMillis)
            .filter { $0.kind == .sound || ($0.kind == .oneMinute && pack.file(for: .oneMinute) != nil) }
            .prefix(Self.maxNotifications)
        #if DEBUG
        NSLog("LiveClock: %d notifications, first in %.0f s", cues.count, Double((cues.first?.atMillis ?? elapsedMillis) - elapsedMillis) / 1_000)
        #endif
        // Only the next one: if the app is closed with the music on, the rest still sound
        let playedByApp = MusicPlayer.shared.playing ? cues.first : nil
        for cue in cues {
            let content = UNMutableNotificationContent()
            let (title, body) = Self.words(cue, timeline)
            content.title = title
            content.body = body
            if !muted, !SimulatorSound.silent, cue != playedByApp, let file = cue.kind == .sound && Self.changeEvents.contains(cue.event) ? custom?.0 ?? pack.file(for: cue.event) : pack.file(for: cue.event) {
                content.sound = UNNotificationSound(named: UNNotificationSoundName(file))
            }
            content.interruptionLevel = .active
            let seconds = Double(cue.atMillis - elapsedMillis) / 1_000
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(seconds, 1), repeats: false)
            center.add(UNNotificationRequest(identifier: "\(Self.prefix)\(cue.atMillis)-\(cue.event.rawValue)", content: content, trigger: trigger)) { error in
                if let error { NSLog("LiveClock: notification refused: %@", error.localizedDescription) }
            }
        }
    }

    /// What a cue's notification says: the level, break or end it brings in, or a minute left.
    static func words(_ cue: ClockCue, _ timeline: ClockTimeline) -> (String, String) {
        let index = timeline.segmentIndexAt(Int(cue.atMillis / 1_000))
        if cue.kind == .oneMinute {
            let now = timeline.segments.indices.contains(index) ? title(timeline.segments[index]) : "Level"
            return ("1 minute left", now)
        }
        let next = index + 1
        guard timeline.segments.indices.contains(next) else { return ("Game over", "The last level is over.") }
        let segment = timeline.segments[next]
        if let item = segment.asBreak {
            return ("Break \(item.number)", "\(item.durationSeconds / 60) min\(item.message.isEmpty ? "" : " · \(item.message)")")
        }
        return (title(segment), blinds(segment.asLevel?.level))
    }

    private static func title(_ segment: ClockSegment) -> String {
        if let item = segment.asBreak { return "Break \(item.number)" }
        guard let level = segment.asLevel else { return "Level" }
        return level.isOvertime ? "Level \(level.level.level) · overtime" : "Level \(level.level.level)"
    }

    private static func blinds(_ level: BlindLevel?) -> String {
        guard let level else { return "" }
        let blinds = SetupText.blinds(level)
        return level.ante > 0 ? "Blinds \(blinds), ante \(SetupText.chips(level.ante))" : "Blinds \(blinds)"
    }

    // MARK: - Live Activity

    private func activity(_ state: ClockState, elapsedMillis: Int64, now: Date) {
        let started = state.started && ActivityAuthorizationInfo().areActivitiesEnabled
        let finished = state.finished
        let contentState = contentState(state, elapsedMillis: elapsedMillis, now: now)
        // Running: stale at the change, when the activity shows the level after by itself
        let content = ActivityContent(state: contentState, staleDate: state.running ? contentState.endsAt : nil)
        let dismissAt = now.addingTimeInterval(15 * 60)
        Task {
            let current = Activity<ClockActivityAttributes>.activities
            if !started {
                for item in current { await item.end(nil, dismissalPolicy: .immediate) }
            } else if finished {
                for item in current { await item.end(content, dismissalPolicy: .after(dismissAt)) }
            } else if let first = current.first {
                await first.update(content)
                for extra in current.dropFirst() { await extra.end(nil, dismissalPolicy: .immediate) }
            } else {
                do {
                    _ = try Activity.request(attributes: ClockActivityAttributes(name: "Poker night"), content: content)
                } catch {
                    NSLog("Live Activity not started: %@", error.localizedDescription)
                }
            }
        }
    }

    private func contentState(_ state: ClockState, elapsedMillis: Int64, now: Date) -> ClockActivityAttributes.ContentState {
        let segment = state.segment
        let start = Int64(segment?.startSeconds ?? 0) * 1_000
        let end = Int64(segment?.endSeconds ?? 0) * 1_000
        let startsAt = now.addingTimeInterval(Double(start - elapsedMillis) / 1_000)
        let endsAt = now.addingTimeInterval(Double(end - elapsedMillis) / 1_000)
        var detail = ""
        var next: String?
        if let item = segment?.asBreak {
            let back = state.nextLevel
            detail = back.map { "Back at Level \($0.level.level): \(SetupText.blinds($0.level))" } ?? "\(item.durationSeconds / 60)-min break"
        } else {
            detail = Self.blinds(state.level?.level)
            if let upcoming = state.upcomingBreak {
                next = "Next: \(upcoming.durationSeconds / 60)-min break"
            } else if let level = state.nextLevel {
                next = "Next \(SetupText.blinds(level.level))"
            } else {
                next = "Final level"
            }
        }
        // The one after, for when this one ends with the app asleep
        let following = state.timeline.segments.indices.contains(state.segmentIndex + 1) ? state.timeline.segments[state.segmentIndex + 1] : nil
        var thenDetail: String?
        if let item = following?.asBreak {
            thenDetail = state.nextLevel.map { "Back at Level \($0.level.level): \(SetupText.blinds($0.level))" } ?? "\(item.durationSeconds / 60)-min break"
        } else if let level = following?.asLevel {
            thenDetail = Self.blinds(level.level)
        }
        return ClockActivityAttributes.ContentState(
            title: segment.map(Self.title) ?? "Level 1", detail: detail, next: next,
            startsAt: min(startsAt, now), endsAt: max(endsAt, now), paused: !state.running,
            remainingSeconds: state.segmentRemaining, onBreak: state.onBreak, finished: state.finished,
            thenTitle: following.map(Self.title), thenDetail: thenDetail,
            thenEndsAt: following.map { now.addingTimeInterval(Double(Int64($0.endSeconds) * 1_000 - elapsedMillis) / 1_000) }
        )
    }
}

/// In the app, the clock's notifications don't show: the app plays the sounds itself.
final class ClockNotificationDelegate: NSObject, UNUserNotificationCenterDelegate, Sendable {
    static let shared = ClockNotificationDelegate()

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        []
    }
}
