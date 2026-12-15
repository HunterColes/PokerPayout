import Foundation
import Observation
import PokerPayoutKit

/// The odds screen's state and work (S8, S9, S10; Android's OddsCalculatorViewModel). Odds are live:
/// every change to the table cancels the run in flight, clears its numbers at once, and starts a new run
/// after a short pause, so typing a hand doesn't start a calculation per key. The table is saved as it
/// changes and comes back next time.
@MainActor
@Observable
final class OddsModel {
    private(set) var table: OddsTable
    private(set) var keypad: KeypadState
    /// The latest odds for `table`; cleared the moment the table changes, refined by Monte Carlo snapshots.
    private(set) var result: OddsResult?
    private(set) var isCalculating = false
    /// Why the last calculation failed.
    private(set) var error: String?
    /// Who leads after each possible next card (flop or turn, every hand known).
    private(set) var breakdown: NextCardBreakdown?
    var fourColourDeck: Bool { didSet { defaults.set(fourColourDeck, forKey: Self.fourColourKey) } }
    /// Run it out, full screen, when set.
    private(set) var runOut: RunOutState?

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var calculation: Task<Void, Never>?
    @ObservationIgnored private var runOutTask: Task<Void, Never>?
    /// Bumped on every table change; late snapshots from an older run are dropped.
    @ObservationIgnored private var generation = 0
    /// Typing pause before a calculation starts.
    static let debounce = Duration.milliseconds(150)

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let count = min(max(defaults.integer(forKey: Self.countKey), OddsTable.minSeats), OddsTable.maxSeats)
        let seats = (1...count).map { id in
            OddsSeat(cards: SlotCodec.decode(defaults.string(forKey: Self.cardsKey(id)) ?? "", size: OddsSeat.holeCards, allowRandom: true),
                      folded: defaults.bool(forKey: Self.foldedKey(id)))
        }
        let board = SlotCodec.decode(defaults.string(forKey: Self.boardKey) ?? "", size: OddsTable.boardSlots, allowRandom: false)
        let table = OddsTable(seats: seats, board: board) ?? OddsTable(seats: seats.map { OddsSeat(cards: $0.cards) }, board: board) ?? OddsTable()
        self.table = table
        keypad = table.seats.allSatisfy(\.isUnknown) ? KeypadState(target: table.nextOpen()) : KeypadState()
        fourColourDeck = defaults.bool(forKey: Self.fourColourKey)
        recalculate()
    }

    /// Run it out needs every hand known, two players in, and a board of 0, 3 or 4 cards dealt in order.
    var canRunItOut: Bool {
        let dealt = table.boardCards.count
        return error == nil && table.contestants.count >= OddsTable.minSeats && table.allHandsKnown && [0, 3, 4].contains(dealt)
            && table.board.prefix(dealt).allSatisfy { $0.card != nil }
    }

    // MARK: - Keypad and seats

    func select(_ slot: SlotRef) { edit { OddsKeypad.select($0, slot) } }
    func pickRank(_ rank: Int) { edit { OddsKeypad.pickRank($0, rank) } }
    func pickSuit(_ suit: Int) { edit { OddsKeypad.pickSuit($0, suit) } }
    func backspace() { edit(OddsKeypad.backspace) }
    func randomHand() { edit(OddsKeypad.randomHand) }
    func closeKeypad() { edit { TableEdit(table: $0.table, keypad: KeypadState()) } }

    func addPlayer() {
        edit { e in
            let t = e.table.addSeat()
            return TableEdit(table: t, keypad: t == e.table ? e.keypad : KeypadState(target: .hole(seat: t.seats.count - 1, index: 0)))
        }
    }

    func removePlayer(_ seat: Int) {
        edit { e in
            let t = e.table.removeSeat(seat)
            return TableEdit(table: t, keypad: t == e.table ? e.keypad : OddsKeypad.retarget(e.keypad, t, removedSeat: seat))
        }
    }

    func fold(_ seat: Int, _ folded: Bool) {
        edit { e in
            let t = e.table.fold(seat, folded)
            return TableEdit(table: t, keypad: OddsKeypad.retarget(e.keypad, t))
        }
    }

    func swap(_ a: Int = 0, _ b: Int = 1) { edit { TableEdit(table: $0.table.swap(a, b), keypad: $0.keypad) } }
    func clearHand(_ seat: Int) { edit { TableEdit(table: $0.table.clearHand(seat), keypad: $0.keypad) } }

    /// The seat's missing cards random, the keypad put away.
    func randomHand(seat: Int) {
        guard let open = table.seats[seat].cards.firstIndex(of: .empty) else { return }
        select(.hole(seat: seat, index: open))
        randomHand()
        closeKeypad()
    }

    /// Every card cleared and everyone back in, same seats; Undo brings the hand back.
    func newHand(onNote: (HistoryNote) -> Void) { replaceTable("New hand", onNote: onNote) { $0.newHand() } }

    /// Back to two empty seats; Undo brings the table back.
    func clearTable(onNote: (HistoryNote) -> Void) { replaceTable("Table cleared to two players", onNote: onNote) { _ in OddsTable() } }

    /// Applies a keypad or seat edit. A changed table is saved and its odds start over.
    private func edit(_ transform: (TableEdit) -> TableEdit) {
        let after = transform(TableEdit(table: table, keypad: keypad))
        keypad = after.keypad
        guard after.table != table else { return }
        table = after.table
        save()
        recalculate()
    }

    private func replaceTable(_ message: String, onNote: (HistoryNote) -> Void, _ transform: (OddsTable) -> OddsTable) {
        let previous = table
        let next = transform(previous)
        guard next != previous else { return }
        edit { _ in TableEdit(table: next, keypad: KeypadState()) }
        onNote(HistoryNote(text: message) { [weak self] in self?.edit { _ in TableEdit(table: previous, keypad: KeypadState()) } })
    }

    // MARK: - Calculation

    private func recalculate() {
        generation += 1
        calculation?.cancel()
        let request = table.toRequest()
        result = nil
        breakdown = nil
        error = nil
        isCalculating = request != nil
        guard let request else { return }
        let runId = generation
        calculation = Task { [weak self] in
            try? await Task.sleep(for: Self.debounce)
            if Task.isCancelled { return }
            do {
                var final: OddsResult?
                for try await snapshot in OddsEngine.calculate(request) {
                    guard let self, self.generation == runId else { return }
                    self.result = snapshot
                    self.isCalculating = !snapshot.complete
                    final = snapshot
                }
                let wantsGrid = request.board.count == Street.flop.boardCards || request.board.count == Street.turn.boardCards
                let contestants = request.seats.filter { !$0.folded }
                if final?.exact == true, wantsGrid, contestants.allSatisfy({ $0.cards.count == OddsSeat.holeCards }) {
                    let grid = try await OddsEngine.nextCardBreakdown(request)
                    guard let self, self.generation == runId else { return }
                    self.breakdown = grid
                }
            } catch is CancellationError {
            } catch let problem as OddsInputError {
                self?.failed(problem.message, runId)
            } catch {
                self?.failed("Couldn't work out the odds: \(error)", runId)
            }
        }
    }

    private func failed(_ message: String, _ runId: Int) {
        guard generation == runId else { return }
        isCalculating = false
        result = nil
        breakdown = nil
        error = message
    }

    // MARK: - Run it out

    func startRunOut() {
        guard canRunItOut, runOut == nil, let request = table.toRequest() else { return }
        runOutTask?.cancel()
        runOutTask = Task { [weak self] in
            guard let started = try? await RunItOutDealer.start(request, seed: UInt64.random(in: .min ... .max)), !Task.isCancelled else { return }
            self?.runOut = started
        }
    }

    func dealNext() { runOutStep(RunItOutDealer.dealNext) }
    func runAgain() { runOutStep(RunItOutDealer.runAgain) }
    func runTwice() { runOutStep(RunItOutDealer.runTwice) }

    func exitRunOut() {
        runOutTask?.cancel()
        runOut = nil
    }

    /// One run-it-out step; taps while one is being worked out are ignored.
    private func runOutStep(_ step: @escaping @Sendable (RunOutState) async throws -> RunOutState) {
        guard var current = runOut, !current.isDealing else { return }
        current.isDealing = true
        runOut = current
        let from = current
        runOutTask = Task { [weak self] in
            let next = try? await step(from)
            // Exiting mid-deal cancels this task, so a closed run it out never comes back
            guard let self, !Task.isCancelled, self.runOut != nil else { return }
            var shown = next ?? from
            shown.isDealing = false
            self.runOut = shown
        }
    }

    // MARK: - Saving (Android's odds_calculator_prefs, as one player count, one line per seat, and the board)

    private static let countKey = "odds.playerCount"
    private static let boardKey = "odds.board"
    private static let fourColourKey = "odds.fourColourDeck"
    private static func cardsKey(_ id: Int) -> String { "odds.player\(id).cards" }
    private static func foldedKey(_ id: Int) -> String { "odds.player\(id).folded" }

    private func save() {
        let previous = defaults.integer(forKey: Self.countKey)
        defaults.set(table.seats.count, forKey: Self.countKey)
        for (i, seat) in table.seats.enumerated() {
            defaults.set(SlotCodec.encode(seat.cards), forKey: Self.cardsKey(i + 1))
            defaults.set(seat.folded, forKey: Self.foldedKey(i + 1))
        }
        if previous > table.seats.count {
            for id in (table.seats.count + 1)...previous {
                defaults.removeObject(forKey: Self.cardsKey(id))
                defaults.removeObject(forKey: Self.foldedKey(id))
            }
        }
        defaults.set(SlotCodec.encode(table.board), forKey: Self.boardKey)
    }
}
