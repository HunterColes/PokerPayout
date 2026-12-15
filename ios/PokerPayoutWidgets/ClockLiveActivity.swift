import ActivityKit
import SwiftUI
import WidgetKit

@main
struct PokerPayoutWidgets: WidgetBundle {
    var body: some Widget {
        ClockLiveActivity()
    }
}

private let gold = Color(red: 1, green: 0.843, blue: 0)
private let chalk = Color(red: 0.725, green: 0.784, blue: 0.761)
private let felt = Color(red: 0.039, green: 0.239, blue: 0.180)

/// The clock's Live Activity: the level, its time left and the blinds, as the live-clock notification
/// shows them on Android.
struct ClockLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ClockActivityAttributes.self) { context in
            LockScreenView(state: shown(context))
                .activityBackgroundTint(felt)
                .activitySystemActionForegroundColor(gold)
        } dynamicIsland: { context in
            let state = shown(context)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(state.title).font(.headline).foregroundStyle(gold).padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    TimeLeft(state: state).font(.title2.monospacedDigit().weight(.semibold)).foregroundStyle(gold)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(state.detail).font(.subheadline).foregroundStyle(.white)
                        if let next = state.next { Text(next).font(.caption).foregroundStyle(chalk) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
                }
            } compactLeading: {
                Image(systemName: state.onBreak ? "cup.and.saucer.fill" : "timer").foregroundStyle(gold)
            } compactTrailing: {
                TimeLeft(state: state).monospacedDigit().foregroundStyle(gold).frame(maxWidth: 52)
            } minimal: {
                Image(systemName: "timer").foregroundStyle(gold)
            }
            .keylineTint(gold)
        }
    }
}

/// What to show: the level or break the app last sent, or, once it has ended (stale), the one after it.
private func shown(_ context: ActivityViewContext<ClockActivityAttributes>) -> ClockActivityAttributes.ContentState {
    var state = context.state
    guard context.isStale, !state.paused, !state.finished, let title = state.thenTitle, let end = state.thenEndsAt else { return state }
    state.title = title
    state.detail = state.thenDetail ?? ""
    state.next = nil
    state.startsAt = state.endsAt
    state.endsAt = end
    state.onBreak = title.hasPrefix("Break")
    return state
}

/// The time left: counting down by itself while running, frozen while paused.
private struct TimeLeft: View {
    let state: ClockActivityAttributes.ContentState

    var body: some View {
        if state.finished {
            Text("Finished")
        } else if state.paused {
            Text(Self.clock(state.remainingSeconds))
        } else {
            Text(timerInterval: state.startsAt...state.endsAt, countsDown: true)
        }
    }

    static func clock(_ seconds: Int) -> String {
        let seconds = max(seconds, 0)
        let hours = seconds / 3_600, minutes = seconds % 3_600 / 60
        return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, seconds % 60) : String(format: "%d:%02d", minutes, seconds % 60)
    }
}

private struct LockScreenView: View {
    let state: ClockActivityAttributes.ContentState

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(state.paused ? "\(state.title) · paused" : state.title)
                    .font(.headline).foregroundStyle(gold)
                Text(state.detail).font(.subheadline).foregroundStyle(.white)
                if let next = state.next { Text(next).font(.caption).foregroundStyle(chalk) }
            }
            Spacer(minLength: 8)
            TimeLeft(state: state)
                .font(.system(size: 40, weight: .bold).monospacedDigit())
                .foregroundStyle(state.paused ? gold.opacity(0.7) : gold)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 140, alignment: .trailing)
        }
        .padding(16)
    }
}
