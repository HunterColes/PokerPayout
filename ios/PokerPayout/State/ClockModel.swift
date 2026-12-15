import Observation
import PokerPayoutKit
import UIKit

/// The tournament clock (Android's TimerViewModel, its clock half). Play time never comes from counting
/// ticks: it is read from the saved `ClockAnchor` on the phone's monotonic clock, so sleep, a killed app
/// and a reboot can't make it drift. The ticks only decide when to look again (each whole second of
/// play), and each look plays the cues crossed since the last one (`ClockCues`).
@MainActor
@Observable
final class ClockModel {
    /// Play time at the last look, in milliseconds.
    private(set) var elapsedMillis: Int64 = 0
    /// The quiet cue's gold flash: set when one plays, for the screen to show.
    private(set) var flash: (cue: SilentCue, id: Int)?
    /// A big moment just reached (PP-111), shown on the clock until `until`.
    private(set) var moment: (moment: BigMoment, until: Date)?

    private let store: AppStore
    private let time: TimeSource
    @ObservationIgnored private var ticking: Task<Void, Never>?
    @ObservationIgnored private var lastSeenMillis: Int64 = 0
    @ObservationIgnored private lazy var cues = ClockCues(
        output: Output(model: self), switches: { CueSwitches(vibrate: PhoneSettings.vibrate, flash: PhoneSettings.flash) }, time: time,
        custom: CueSoundFiles.prefs
    )
    @ObservationIgnored private lazy var moments = MomentTracker(store: Marks(store: store))

    init(store: AppStore, time: TimeSource = SystemTimeSource()) {
        self.store = store
        self.time = time
        elapsedMillis = store.setup.clockAnchor.elapsedAt(time)
        lastSeenMillis = elapsedMillis
        if store.setup.clockRunning { startTicking() }
        keepAwake()
        // The first look marks what the field has reached already, as old news (MomentTracker)
        if store.setup.clockStarted { lookAtField() }
    }

    var setup: TournamentSetup { store.setup }
    var elapsedSeconds: Int { Int(elapsedMillis / 1_000) }

    /// The schedule the clock plays: the setup frozen at the first start.
    var timeline: ClockTimeline { SetupState(setup: store.setup, paidPlaces: 0, chipSet: store.chipSetChips).timeline }

    // MARK: - Controls

    /// Start, pause or resume. Refused while the blinds can't be built, and once finished.
    func toggle() {
        if setup.clockFinished { return }
        if setup.clockRunning {
            stop(at: .stopped(setup.clockAnchor.elapsedAt(time)))
        } else if SetupState(setup: store.setup, paidPlaces: 0, chipSet: store.chipSetChips).playable {
            markStarted()
            run(from: .runningFrom(setup.clockAnchor.elapsedAt(time), time))
        }
    }

    /// The start of the next level or break; past the schedule, the next overtime level.
    func next() { jump(to: timeline.segmentIndexAt(elapsedSeconds) + 1) }

    /// The start of the previous level or break.
    func previous() { jump(to: timeline.segmentIndexAt(elapsedSeconds) - 1) }

    /// On a break: back to the levels now ("everyone's back early").
    func endBreakNow() {
        let index = timeline.segmentIndexAt(elapsedSeconds)
        if timeline.segments.indices.contains(index), timeline.segments[index].isBreak, !setup.clockFinished {
            jump(to: index + 1)
        }
    }

    /// ± `minutes` of time left in the current level or break. Adding time can't go past the segment's
    /// full length; taking it off stops a second before its end, so the change (and its cue) still
    /// happens.
    func nudge(minutes: Int) {
        guard setup.clockStarted, !setup.clockFinished, minutes != 0,
              let segment = timeline.segmentAt(elapsedSeconds) else { return }
        let now = setup.clockAnchor.elapsedAt(time)
        let first = Int64(segment.startSeconds) * 1_000
        let last = max(Int64(segment.endSeconds) * 1_000 - 1_000, first)
        let target = min(max(now - Int64(minutes) * 60_000, first), last)
        if target == now { return }
        store.setup.clockAnchor = anchor(at: target, running: setup.clockRunning)
        // Time added: the level's end (and its cue) are ahead again. Time taken off: a cue the nudge
        // skipped is played by the next look, as when a tick runs late.
        if target < now { lastSeenMillis = target }
        look(playCues: setup.clockRunning)
    }

    /// The host ticks off (or un-ticks) the current break's colour-up.
    func markColorUpDone(afterLevel: Int, done: Bool) {
        var marks = Set(setup.colorUpDoneAfterLevels)
        if done { marks.insert(afterLevel) } else { marks.remove(afterLevel) }
        store.setup.colorUpDoneAfterLevels = marks.sorted()
    }

    /// New tournament: the clock back to setup, ready to start again.
    func reset() {
        ticking?.cancel()
        store.setup.clockAnchor = ClockAnchor()
        store.setup.clockStarted = false
        store.setup.clockFinished = false
        store.setup.colorUpDoneAfterLevels = []
        store.setup.momentMarks = nil
        store.setup.momentOut = 0
        moment = nil
        elapsedMillis = 0
        lastSeenMillis = 0
        keepAwake()
    }

    /// A blind setup change made mid-game (Android's KeepingLevel, through "Unlock to edit…"): the
    /// schedule is rebuilt and the clock stays on the same level (or break) with the same time played.
    /// Before the start it is a plain change.
    func keepingLevel(_ change: (inout TournamentSetup) -> Void) {
        guard setup.clockStarted else {
            change(&store.setup)
            return
        }
        let before = timeline
        let now = setup.clockAnchor.elapsedAt(time)
        let index = before.segmentIndexAt(Int(now / 1_000))
        let segment = before.segments.indices.contains(index) ? before.segments[index] : nil
        let played = now - Int64(segment?.startSeconds ?? 0) * 1_000
        change(&store.setup)
        store.setup.roundLengthAtStart = setup.roundLengthMinutes
        store.setup.smallestChipAtStart = setup.smallestChip
        store.setup.startingChipsAtStart = setup.startingChips
        let after = timeline
        let match: ClockSegment? = switch segment {
        case let .level(item)?: after.segments.first { $0.asLevel?.level.level == item.level.level }
        case let .breakTime(item)?: after.segments.first { $0.asBreak?.number == item.number }
        case nil: nil
        }
        guard let match else { return }
        let length = Int64(match.durationSeconds) * 1_000
        let target = Int64(match.startSeconds) * 1_000 + min(max(played, 0), max(length - 1_000, 0))
        store.setup.clockAnchor = anchor(at: target, running: setup.clockRunning)
        store.setup.clockFinished = false
        lastSeenMillis = target
        elapsedMillis = target
    }

    /// The app came back to the screen: show where the clock is now, from the anchor.
    func resume() {
        look(playCues: false)
        if setup.clockRunning && ticking == nil { startTicking() }
    }

    // MARK: - Big moments (PP-111)

    /// Seats at a table, for the final table: the Seat draw's setting (9 until changed).
    static var seatsPerTable: Int { SeatDrawStore.seatsPerTable }

    /// Looks at the field after the Bank records a knockout (or takes one back): a moment reached for the
    /// first time shows on the clock for half a minute and plays its sound.
    func lookAtField() {
        let settlement = store.settlement()
        let players = settlement.players.count
        let field = Field(players: players, left: players - settlement.standings.eliminated.count,
                          paid: settlement.payoutTable.places.count, seatsPerTable: Self.seatsPerTable)
        let look = moments.look(field)
        if let headline = look.headline, headline != .champion {
            moment = (headline, Date().addingTimeInterval(30))
            cues.playMoment(headline.cue)
        } else if look.fresh.contains(.champion) {
            cues.playMoment(.champion)
        }
    }

    func dismissMoment() { moment = nil }

    /// MomentTracker's marks, saved with the setup.
    @MainActor
    private final class Marks: @MainActor MomentMarksStore {
        let store: AppStore
        init(store: AppStore) { self.store = store }
        func bigMomentsMarked() -> [String: Int]? { store.setup.momentMarks }
        func bigMomentsOut() -> Int { store.setup.momentOut }
        func setBigMoments(_ marked: [String: Int], out: Int) {
            store.setup.momentMarks = marked
            store.setup.momentOut = out
        }
    }

    // MARK: - Running

    private func markStarted() {
        guard !setup.clockStarted else { return }
        store.setup.roundLengthAtStart = setup.roundLengthMinutes
        store.setup.smallestChipAtStart = setup.smallestChip
        store.setup.startingChipsAtStart = setup.startingChips
        store.setup.clockStarted = true
        store.setup.clockFinished = false
    }

    private func run(from running: ClockAnchor) {
        store.setup.clockAnchor = running
        lastSeenMillis = running.elapsedMillis
        startTicking()
        keepAwake()
    }

    private func stop(at stopped: ClockAnchor) {
        ticking?.cancel()
        ticking = nil
        store.setup.clockAnchor = stopped
        look(playCues: false)
        keepAwake()
    }

    private func jump(to index: Int) {
        let timeline = timeline
        guard timeline.segments.indices.contains(index) else { return }
        markStarted()
        let target = Int64(timeline.segments[index].startSeconds) * 1_000
        store.setup.clockAnchor = anchor(at: target, running: setup.clockRunning)
        store.setup.clockFinished = false
        lastSeenMillis = target
        elapsedMillis = target
    }

    private func startTicking() {
        ticking?.cancel()
        ticking = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                self.look(playCues: true)
                guard self.setup.clockRunning else { break }
                // Wake at the next whole second of play; the time shown is read, not counted.
                let wait = 1_000 - self.elapsedMillis % 1_000
                try? await Task.sleep(for: .milliseconds(wait))
            }
            self?.ticking = nil
        }
    }

    /// Shows play time now, plays any cue crossed since the last look, and finishes at the end.
    private func look(playCues: Bool) {
        let now = setup.clockAnchor.elapsedAt(time)
        let timeline = timeline
        if playCues { cues.look(timeline, fromMillis: lastSeenMillis, toMillis: now) }
        lastSeenMillis = now
        let end = Int64(timeline.endSeconds) * 1_000
        if setup.clockRunning, !timeline.isEmpty, now >= end {
            finish(at: end)
            return
        }
        elapsedMillis = now
        syncLive()
    }

    /// The notifications and the Live Activity follow the clock (phase 5); a no-op unless something
    /// they show has changed.
    func syncLive() {
        let state = ClockState(setup: store.setup, timeline: timeline, elapsedSeconds: Int(setup.clockAnchor.elapsedAt(time) / 1_000),
                               settlement: store.settlement())
        // "Play with the clock" (Tools > Music): the music hears every look, and acts on changes only. It goes
        // first: music stopped for a break may let the app sleep, and the notifications need their sound then
        let saved = setup.clockStarted ? SavedClockState(anchor: setup.clockAnchor, timeline: timeline, finished: setup.clockFinished) : nil
        MusicPlayer.shared.followClock(ClockPhases.of(saved, elapsedMillis: setup.clockAnchor.elapsedAt(time)))
        LiveClock.shared.sync(state, elapsedMillis: setup.clockAnchor.elapsedAt(time))
    }

    private func finish(at end: Int64) {
        ticking?.cancel()
        ticking = nil
        store.setup.clockAnchor = .stopped(end)
        store.setup.clockFinished = true
        lastSeenMillis = end
        elapsedMillis = end
        keepAwake()
        syncLive()
    }

    private func anchor(at millis: Int64, running: Bool) -> ClockAnchor {
        running ? .runningFrom(millis, time) : .stopped(millis)
    }

    /// The screen stays on while the clock runs, unless Sound and screen turns that off.
    func keepAwake() {
        UIApplication.shared.isIdleTimerDisabled = setup.clockRunning && PhoneSettings.keepAwake
    }

    fileprivate func showFlash(_ cue: SilentCue) {
        flash = (cue, (flash?.id ?? 0) + 1)
    }

    /// The cues' way out: the picked pack's sound (unless muted), a buzz and a flash.
    @MainActor
    private final class Output: @MainActor CueOutput {
        weak var model: ClockModel?
        init(model: ClockModel) { self.model = model }

        func playSound(_ event: CueEvent) {
            // The bell: muted, no sound (the vibration and the flash still come)
            CuePlayer.shared.play(event)
        }

        func vibrate(_ cue: SilentCue) {
            UINotificationFeedbackGenerator().notificationOccurred(cue == .levelChange ? .warning : .success)
        }

        func flash(_ cue: SilentCue) {
            model?.showFlash(cue)
        }

        func playFile(_ uri: String, offsetMillis: Int64, endMillis: Int64) -> Bool {
            CuePlayer.shared.playFile(uri, offsetMillis: offsetMillis, endMillis: endMillis)
        }
    }
}
