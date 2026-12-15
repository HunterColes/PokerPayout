// Ports tools-feature's presentation/RunItOutState.kt and RunItOutDealer.kt.

/// Each seat's equity, in percent, once a street was out (folded seats 0).
public struct StreetEquity: Equatable, Sendable {
    public var street: Street
    public var equityPct: [Double]
}

/// One board of "run it twice": the full five cards and each seat's share of that half of the pot.
public struct TwiceBoard: Equatable, Sendable {
    public var board: [Int]
    public var equityPct: [Double]
}

/// Run it out (S10): the hand from the odds screen dealt one street at a time from a seeded, pre-shuffled
/// runout, with each seat's exact equity after every street. Deal next shows the next street until the
/// river; Run again deals a fresh runout from the board you started on; Run it twice deals two complete
/// boards from one deck.
///
/// `request` is the hand as it was when run it out started (its board the starting board); `seed` and
/// `run` fix the cards; `runout` is this run's cards to come, dealt face down; `dealt` how many are face
/// up; `history` the equity after each street shown so far, preflop first; `outs` who leads after each
/// possible next card while one is to come on the flop or turn.
public struct RunOutState: Equatable, Sendable {
    public var request: OddsRequest
    public var seed: UInt64
    public var run = 0
    public var runout: [Int] = []
    public var dealt = 0
    public var history: [StreetEquity] = []
    public var twice: [TwiceBoard]?
    public var outs: NextCardBreakdown?
    public var isDealing = false

    /// The board face up now.
    public var board: [Int] { request.board + runout.prefix(dealt) }
    public var street: Street { Street.of(board.count) }
    /// The river is out (or the hand was run twice): nothing left to deal.
    public var isComplete: Bool { twice != nil || board.count == OddsTable.boardSlots }
    /// The street the next deal shows, or nil once the river is out.
    public var nextStreet: Street? { isComplete ? nil : Street.allCases.first { $0.boardCards > board.count } }
    /// The street run it out started on (the board it re-deals from).
    public var startStreet: Street { Street.of(request.board.count) }
    /// Seats still in the hand.
    public var contestants: [Int] { request.seats.indices.filter { !request.seats[$0].folded } }
    /// Equity now, per seat (empty until the first street is worked out).
    public var equity: [Double] { history.last?.equityPct ?? [] }

    /// How each seat's equity moved with the last street, in points; empty before the first deal.
    public var delta: [Double] {
        guard history.count >= 2 else { return [] }
        return zip(history[history.count - 1].equityPct, history[history.count - 2].equityPct).map { $0 - $1 }
    }

    /// The seats that won (or split) on the river; empty before it.
    public var winners: [Int] {
        guard board.count == OddsTable.boardSlots else { return [] }
        return contestants.filter { $0 < equity.count && equity[$0] > 0 }
    }

    /// The seat ahead before the river came (the one that could "hold"), or nil.
    public var leaderBeforeRiver: Int? {
        guard history.count >= 2 else { return nil }
        let before = history[history.count - 2].equityPct
        guard let best = contestants.map({ before[$0] }).max() else { return nil }
        let top = contestants.filter { before[$0] == best }
        return top.count == 1 ? top[0] : nil
    }
}

/// Run it out's transitions, each worked out exactly with the engine: every hand is known, so even preflop
/// is an exact enumeration.
public enum RunItOutDealer {
    /// Starts on `request` (every contestant's hand known; a board of 0, 3 or 4 cards). The runout is dealt
    /// face down from `seed`; the history holds every street up to the starting board.
    public static func start(_ request: OddsRequest, seed: UInt64) async throws -> RunOutState {
        var history: [StreetEquity] = []
        for street in Street.allCases where street.boardCards <= request.board.count {
            var upTo = request
            upTo.board = Array(request.board.prefix(street.boardCards))
            history.append(StreetEquity(street: street, equityPct: try await equity(upTo)))
        }
        return RunOutState(
            request: request, seed: seed, run: 0, runout: try RunOuts.deal(request, seed: seed, run: 0)[0],
            history: history, outs: try await outs(request, request.board)
        )
    }

    /// Turns the next street face up and works out the new equity; unchanged once the river is out.
    public static func dealNext(_ state: RunOutState) async throws -> RunOutState {
        guard let next = state.nextStreet else { return state }
        let dealt = next.boardCards - state.request.board.count
        var withBoard = state.request
        withBoard.board = state.request.board + state.runout.prefix(dealt)
        var after = state
        after.dealt = dealt
        after.history.append(StreetEquity(street: next, equityPct: try await equity(withBoard)))
        after.outs = try await outs(state.request, withBoard.board)
        return after
    }

    /// A fresh runout (the next run of the seed) from the starting board.
    public static func runAgain(_ state: RunOutState) async throws -> RunOutState {
        var after = state
        after.run = state.run + (state.twice != nil ? 2 : 1)
        after.runout = try RunOuts.deal(state.request, seed: state.seed, run: after.run)[0]
        after.dealt = 0
        after.history = Array(state.history.prefix(startStreets(state)))
        after.twice = nil
        after.outs = try await outs(state.request, state.request.board)
        return after
    }

    /// The rest of the board twice from one deck (the next run of the seed); each board is half the pot.
    public static func runTwice(_ state: RunOutState) async throws -> RunOutState {
        var after = state
        after.run = state.run + (state.twice != nil ? 2 : 1)
        let boards = try RunOuts.deal(state.request, seed: state.seed, run: after.run, count: 2).map { state.request.board + $0 }
        var twice: [TwiceBoard] = []
        for board in boards {
            var withBoard = state.request
            withBoard.board = board
            twice.append(TwiceBoard(board: board, equityPct: try await equity(withBoard)))
        }
        after.runout = Array(boards[0].dropFirst(state.request.board.count))
        after.dealt = 0
        after.history = Array(state.history.prefix(startStreets(state)))
        after.twice = twice
        after.outs = nil
        return after
    }

    private static func startStreets(_ state: RunOutState) -> Int { Street.allCases.filter { $0.boardCards <= state.request.board.count }.count }

    private static func equity(_ request: OddsRequest) async throws -> [Double] {
        try await OddsEngine.finalResult(request).players.map(\.equityPct)
    }

    private static func outs(_ request: OddsRequest, _ board: [Int]) async throws -> NextCardBreakdown? {
        guard board.count == Street.flop.boardCards || board.count == Street.turn.boardCards else { return nil }
        var withBoard = request
        withBoard.board = board
        return try await OddsEngine.nextCardBreakdown(withBoard)
    }
}
