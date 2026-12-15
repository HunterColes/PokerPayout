// Ports tools-feature's poker/OddsModels.kt and poker/OddsEngine.kt. Kotlin's coroutines become Swift
// tasks: the work is split into independent chunks whose integer tallies are summed, so results don't
// depend on how many run at once, and cancelling the task stops the work within a chunk. Monte Carlo
// draws come from a seeded SplitMix64 per batch rather than Kotlin's Random, so a seed replays the same
// snapshots on the iPhone, though not Android's.
import Foundation

/// One seat in an odds request: 0, 1 or 2 known hole cards (missing ones are dealt at random from the
/// live deck, so no cards is a random hand). A folded seat doesn't contest the pot; its cards are dead.
public struct Seat: Equatable, Hashable, Sendable {
    public var cards: [Int]
    public var folded: Bool

    public init(cards: [Int] = [], folded: Bool = false) {
        self.cards = cards
        self.folded = folded
    }

    /// The seat with `cards` ("As Kd").
    public static func of(_ cards: String, folded: Bool = false) -> Seat { Seat(cards: Cards.parseAll(cards) ?? [], folded: folded) }

    public static let random = Seat()
}

/// What to work out: who is in the hand, the board so far (0 to 5 cards), and cards known to be out of
/// play (burned, mucked, seen), which are never dealt.
public struct OddsRequest: Equatable, Hashable, Sendable {
    public var seats: [Seat]
    public var board: [Int]
    public var dead: [Int]

    public init(seats: [Seat], board: [Int] = [], dead: [Int] = []) {
        self.seats = seats
        self.board = board
        self.dead = dead
    }
}

/// `maxSamples`: Monte Carlo stops after this many deals. `targetStdErr`: it also stops once every
/// contestant's equity standard error is at most this many points (0 never). `exactBudget`: enumerate
/// exactly when that takes at most this many hand evaluations (0 always samples). `seed`: the same request,
/// seed and `maxSamples` give the same snapshots; nil picks a random seed.
public struct OddsSettings: Equatable, Sendable {
    public static let defaultMaxSamples = 100_000
    /// 20M evaluations: every all-known spot (heads-up preflop is the largest, 1.7M boards × 2) and e.g. one
    /// random hand on the flop (1,081 × 990 × 2).
    public static let defaultExactBudget = 20_000_000

    public var maxSamples: Int
    public var targetStdErr: Double
    public var exactBudget: Int
    public var seed: UInt64?

    public init(maxSamples: Int = defaultMaxSamples, targetStdErr: Double = 0, exactBudget: Int = defaultExactBudget, seed: UInt64? = nil) {
        precondition(maxSamples > 0 && targetStdErr >= 0 && exactBudget >= 0)
        self.maxSamples = maxSamples
        self.targetStdErr = targetStdErr
        self.exactBudget = exactBudget
        self.seed = seed
    }
}

/// One seat's odds, as a share of all deals considered: `wins` outright, `ties` split, `potShares` pots won
/// in 1/`OddsResult.shareUnit` units, `equityPct` its average share of the pot (contestants add up to 100),
/// `equityStdErr` one standard error of that (0 when exact), and `handCategoryPct` how often its river
/// hand is each `HandCategory` (by raw value; empty for a folded seat).
public struct PlayerOdds: Equatable, Sendable {
    public var folded: Bool
    public var wins: Int
    public var ties: Int
    public var potShares: Int
    public var winPct: Double
    public var tiePct: Double
    public var equityPct: Double
    public var equityStdErr: Double
    public var handCategoryPct: [Double]

    static let foldedSeat = PlayerOdds(folded: true, wins: 0, ties: 0, potShares: 0, winPct: 0, tiePct: 0, equityPct: 0, equityStdErr: 0, handCategoryPct: [])
}

/// One snapshot of a calculation: one entry per seat in seat order (folded ones too), the deals so far
/// (every possible one when `exact`), and the Monte Carlo seed used (nil when exact). Monte Carlo gives
/// several, the last `complete`; exact enumeration one.
public struct OddsResult: Equatable, Sendable {
    /// lcm(1...10): any split of a pot among up to 10 is a whole number of units.
    public static let shareUnit = 2520

    public var players: [PlayerOdds]
    public var deals: Int
    public var exact: Bool
    public var complete: Bool
    public var seed: UInt64?

    /// The largest equity standard error among contestants, in points.
    public var maxStdErr: Double { players.filter { !$0.folded }.map(\.equityStdErr).max() ?? 0 }
}

/// The request can't be worked out: a card used twice, too few players, a bad board and so on.
public struct OddsInputError: Error, Equatable, Sendable, CustomStringConvertible {
    public let message: String
    public var description: String { message }
}

/// Hold'em equity. `calculate` enumerates every deal exactly when that takes at most
/// `OddsSettings.exactBudget` hand evaluations (every all-known spot, heads-up preflop included, and small
/// spots with random hands); otherwise it samples (Monte Carlo), with snapshots and a standard error.
public enum OddsEngine {
    public static let maxSeats = 10
    /// Deals per Monte Carlo chunk: the unit of parallelism and of cancellation checks.
    public static let batchSize = 1024
    private static let firstRoundBatches = 2
    private static let maxRoundBatches = 32
    private static let boardCards = 5
    private static let flopCards = 3
    private static let categories = HandCategory.allCases.count
    /// Exact enumeration checks for cancellation every 16,384 showdowns.
    private static let cancelCheckMask = 0x3FFF

    /// The odds for `request` as they come: exact, one complete snapshot; Monte Carlo, snapshots after
    /// about 2k, 6k, 14k, 30k, 62k… deals, the last complete. Finishes with an `OddsInputError` for a bad
    /// request; stops when the consumer stops listening.
    public static func calculate(_ request: OddsRequest, settings: OddsSettings = OddsSettings()) -> AsyncThrowingStream<OddsResult, Error> {
        AsyncThrowingStream { continuation in
            let task = Task.detached(priority: .userInitiated) {
                do {
                    let plan = try Plan.of(request)
                    if plan.exactEvaluations() <= settings.exactBudget {
                        continuation.yield(try await enumerate(plan))
                    } else {
                        try await monteCarlo(plan, settings) { continuation.yield($0) }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// `calculate` run to the end: the last snapshot.
    public static func finalResult(_ request: OddsRequest, settings: OddsSettings = OddsSettings()) async throws -> OddsResult {
        var last: OddsResult?
        for try await snapshot in calculate(request, settings: settings) { last = snapshot }
        guard let last else { throw CancellationError() }
        return last
    }

    /// For every card that can come next (the turn on a flop, the river on a turn): each seat's exact
    /// equity once it is out, and who leads then; also who is ahead right now. Throws an `OddsInputError`
    /// unless the board is a flop or a turn and the work fits in `budget` hand evaluations.
    public static func nextCardBreakdown(_ request: OddsRequest, budget: Int = OddsSettings.defaultExactBudget) async throws -> NextCardBreakdown {
        let plan = try Plan.of(request)
        try requireInput(request.board.count == flopCards || request.board.count == flopCards + 1, "Next-card odds need a flop or a turn.")
        var withFirst = request
        withFirst.board.append(plan.deck[0])
        let perCard = try Plan.of(withFirst).exactEvaluations()
        try requireInput(saturatingMultiply(perCard, plan.deck.count) <= budget, "Too many unknown cards to work out every next card.")
        let cards = try await withThrowingTaskGroup(of: (Int, NextCard).self) { group in
            for (index, card) in plan.deck.enumerated() {
                group.addTask {
                    var next = request
                    next.board.append(card)
                    return (index, try nextCard(try Plan.of(next), card))
                }
            }
            var found: [(Int, NextCard)] = []
            for try await item in group { found.append(item) }
            return found.sorted { $0.0 < $1.0 }.map(\.1)
        }
        return NextCardBreakdown(cards: cards, currentLeader: OddsInsights.madeLeader(request))
    }

    /// The cards that would put `seat` in the lead next (see `nextCardBreakdown`).
    public static func outs(_ request: OddsRequest, seat: Int) async throws -> [Int] {
        try await nextCardBreakdown(request).outs(seat)
    }

    private static func nextCard(_ plan: Plan, _ card: Int) throws -> NextCard {
        let groups = plan.groups()
        var tally = Tally(plan.contestants.count, plan.seatCount, squares: false)
        if groups.isEmpty {
            tally.showdown(plan.knownMasks, plan.boardMask)
        } else {
            for first in 0...(plan.deck.count - groups[0].size) {
                let enumerator = Enumerator(plan, groups)
                enumerator.run(from: first)
                if enumerator.stopped { throw CancellationError() }
                tally.add(enumerator.tally)
            }
        }
        let best = tally.shares.max() ?? 0
        let leaders = tally.shares.indices.filter { tally.shares[$0] == best }
        var equity = Array(repeating: 0.0, count: plan.seatCount)
        for (p, seat) in plan.contestants.enumerated() {
            equity[seat] = 100 * Double(tally.shares[p]) / (Double(tally.deals) * Double(OddsResult.shareUnit))
        }
        return NextCard(card: card, equityPct: equity, leader: leaders.count == 1 ? plan.contestants[leaders[0]] : nil)
    }

    // MARK: - Exact enumeration

    private static func enumerate(_ plan: Plan) async throws -> OddsResult {
        let groups = plan.groups()
        var tally = Tally(plan.contestants.count, plan.seatCount, squares: false)
        if groups.isEmpty {
            tally.showdown(plan.knownMasks, plan.boardMask)
        } else {
            // One task per choice of the first dealt card
            try await withThrowingTaskGroup(of: Tally.self) { group in
                for first in 0...(plan.deck.count - groups[0].size) {
                    group.addTask {
                        let enumerator = Enumerator(plan, groups)
                        enumerator.run(from: first)
                        if enumerator.stopped { throw CancellationError() }
                        return enumerator.tally
                    }
                }
                for try await part in group { tally.add(part) }
            }
        }
        return tally.result(plan, exact: true, complete: true, seed: nil)
    }

    /// A group of cards dealt together: a contestant's missing hole cards, or the rest of the board.
    fileprivate struct Group: Sendable {
        static let board = -1
        let target: Int
        let size: Int
    }

    private final class Enumerator {
        private let plan: Plan
        private let groups: [Group]
        private var hands: [UInt64]
        private var board: UInt64
        private var leaves = 0
        var tally: Tally
        private(set) var stopped = false

        init(_ plan: Plan, _ groups: [Group]) {
            self.plan = plan
            self.groups = groups
            hands = plan.knownMasks
            board = plan.boardMask
            tally = Tally(plan.contestants.count, plan.seatCount, squares: false)
        }

        func run(from firstIndex: Int) {
            let group = groups[0]
            let bit = Cards.bit(plan.deck[firstIndex])
            assign(group.target, bit)
            deal(0, firstIndex + 1, group.size - 1, bit)
            assign(group.target, bit)
        }

        private func assign(_ target: Int, _ bit: UInt64) {
            if target == Group.board { board ^= bit } else { hands[target] ^= bit }
        }

        /// Deals `left` more cards of group `g` from deck index `start` on, avoiding `used`.
        private func deal(_ g: Int, _ start: Int, _ left: Int, _ used: UInt64) {
            if stopped { return }
            if left == 0 {
                if g + 1 == groups.count { leaf() } else { deal(g + 1, 0, groups[g + 1].size, used) }
                return
            }
            let deck = plan.deck
            let target = groups[g].target
            var i = start
            while i <= deck.count - left {
                let bit = Cards.bit(deck[i])
                if used & bit == 0 {
                    assign(target, bit)
                    deal(g, i + 1, left - 1, used | bit)
                    assign(target, bit)
                    if stopped { return }
                }
                i += 1
            }
        }

        private func leaf() {
            leaves += 1
            if leaves & OddsEngine.cancelCheckMask == 0 && Task.isCancelled {
                stopped = true
                return
            }
            tally.showdown(hands, board)
        }
    }

    // MARK: - Monte Carlo

    private static func monteCarlo(_ plan: Plan, _ settings: OddsSettings, _ emit: (OddsResult) -> Void) async throws {
        let seed = settings.seed ?? UInt64.random(in: .min ... .max)
        let total = settings.maxSamples
        var tally = Tally(plan.contestants.count, plan.seatCount, squares: true)
        var nextBatch = 0
        var roundBatches = firstRoundBatches
        var done = 0
        while true {
            var sizes: [Int] = []
            var planned = done
            while sizes.count < roundBatches && planned < total {
                let size = min(batchSize, total - planned)
                sizes.append(size)
                planned += size
            }
            let firstIndex = nextBatch
            try await withThrowingTaskGroup(of: Tally.self) { group in
                for (i, size) in sizes.enumerated() {
                    group.addTask {
                        try Task.checkCancellation()
                        return sample(plan, seed: seed, batch: firstIndex + i, samples: size)
                    }
                }
                for try await part in group { tally.add(part) }
            }
            try Task.checkCancellation()
            nextBatch += sizes.count
            done = planned
            let reachedTarget = settings.targetStdErr > 0 && tally.maxStdErrPct() <= settings.targetStdErr
            let complete = done >= total || reachedTarget
            emit(tally.result(plan, exact: false, complete: complete, seed: seed))
            if complete { return }
            roundBatches = min(roundBatches * 2, maxRoundBatches)
            await Task.yield()
        }
    }

    /// Deals `samples` random runouts; the same (seed, batch) always deals the same.
    private static func sample(_ plan: Plan, seed: UInt64, batch: Int, samples: Int) -> Tally {
        var tally = Tally(plan.contestants.count, plan.seatCount, squares: true)
        var rng = SplitMix64(seed: mix(seed, batch))
        var deck = plan.deck
        let n = deck.count
        let need = plan.cardsToDeal
        var hands = Array(repeating: UInt64(0), count: plan.knownMasks.count)
        for _ in 0..<samples {
            // Partial Fisher-Yates: deck[0..<need] becomes a uniform random draw
            for j in 0..<need {
                let r = j + Int.random(in: 0..<(n - j), using: &rng)
                deck.swapAt(j, r)
            }
            var pos = 0
            for p in hands.indices {
                var m = plan.knownMasks[p]
                for _ in 0..<plan.missing[p] {
                    m |= Cards.bit(deck[pos])
                    pos += 1
                }
                hands[p] = m
            }
            var board = plan.boardMask
            while pos < need {
                board |= Cards.bit(deck[pos])
                pos += 1
            }
            tally.showdown(hands, board)
        }
        return tally
    }

    // MARK: - Shared pieces

    /// A checked request in card-mask form. Contestants are the seats that haven't folded.
    fileprivate struct Plan: Sendable {
        let seatCount: Int
        let contestants: [Int]
        let knownMasks: [UInt64]
        let missing: [Int]
        let boardMask: UInt64
        let deck: [Int]

        var boardMissing: Int { OddsEngine.boardCards - Cards.count(boardMask) }
        var cardsToDeal: Int { missing.reduce(0, +) + boardMissing }

        func groups() -> [Group] {
            var groups = missing.enumerated().filter { $0.element > 0 }.map { Group(target: $0.offset, size: $0.element) }
            if boardMissing > 0 { groups.append(Group(target: Group.board, size: boardMissing)) }
            return groups
        }

        /// Deals × contestants for a full enumeration, saturating at Int.max.
        func exactEvaluations() -> Int {
            var left = deck.count
            var deals = 1
            for g in groups() {
                deals = saturatingMultiply(deals, choose(left, g.size))
                left -= g.size
            }
            return saturatingMultiply(deals, contestants.count)
        }

        static func of(_ request: OddsRequest) throws -> Plan {
            let seats = request.seats
            try requireInput(seats.count >= 2, "Add at least two players.")
            try requireInput(seats.count <= OddsEngine.maxSeats, "At most \(OddsEngine.maxSeats) players.")
            try requireInput(request.board.count <= OddsEngine.boardCards, "The board has at most five cards.")
            for (i, seat) in seats.enumerated() {
                try requireInput(seat.cards.count <= 2, "Player \(i + 1) has more than two hole cards.")
            }
            var used: UInt64 = 0
            for card in seats.flatMap(\.cards) + request.board + request.dead {
                try requireInput((0..<Cards.count).contains(card), "Unknown card index \(card).")
                let bit = Cards.bit(card)
                try requireInput(used & bit == 0, "\(Cards.format(card)) is used twice.")
                used |= bit
            }
            let contestants = seats.indices.filter { !seats[$0].folded }
            try requireInput(contestants.count >= 2, "At least two players must stay in the hand.")
            let known = contestants.map { Cards.mask(seats[$0].cards) }
            let missing = contestants.map { 2 - seats[$0].cards.count }
            let deck = (0..<Cards.count).filter { used & Cards.bit($0) == 0 }
            try requireInput(missing.reduce(0, +) + OddsEngine.boardCards - request.board.count <= deck.count, "Not enough cards left to deal.")
            return Plan(seatCount: seats.count, contestants: contestants, knownMasks: known, missing: missing,
                        boardMask: Cards.mask(request.board), deck: deck)
        }
    }

    /// Integer tallies for one chunk of deals; index p is a contestant, not a seat. Pot shares are in
    /// 1/`OddsResult.shareUnit` units, so every number here is exact.
    fileprivate struct Tally: Sendable {
        private let n: Int
        private let seats: Int
        private let squares: Bool
        var deals = 0
        var wins: [Int]
        var ties: [Int]
        var shares: [Int]
        var sharesSq: [Int]
        var categories: [Int]
        private var strengths: [Int]

        init(_ n: Int, _ seats: Int, squares: Bool) {
            self.n = n
            self.seats = seats
            self.squares = squares
            wins = Array(repeating: 0, count: n)
            ties = wins
            shares = wins
            sharesSq = squares ? wins : []
            categories = Array(repeating: 0, count: n * OddsEngine.categories)
            strengths = wins
        }

        mutating func showdown(_ hands: [UInt64], _ board: UInt64) {
            var best = -1
            var winners = 0
            for p in 0..<n {
                let s = HandEvaluator.evaluate(hands[p] | board)
                strengths[p] = s
                categories[p * OddsEngine.categories + (s >> HandEvaluator.categoryShift)] += 1
                if s > best {
                    best = s
                    winners = 1
                } else if s == best {
                    winners += 1
                }
            }
            deals += 1
            let share = OddsResult.shareUnit / winners
            for p in 0..<n where strengths[p] == best {
                if winners == 1 { wins[p] += 1 } else { ties[p] += 1 }
                shares[p] += share
                if squares { sharesSq[p] += share * share }
            }
        }

        mutating func add(_ other: Tally) {
            deals += other.deals
            for p in 0..<n {
                wins[p] += other.wins[p]
                ties[p] += other.ties[p]
                shares[p] += other.shares[p]
                if squares { sharesSq[p] += other.sharesSq[p] }
            }
            for i in categories.indices { categories[i] += other.categories[i] }
        }

        /// The standard error of contestant p's equity, in points.
        func stdErrPct(_ p: Int) -> Double {
            if !squares || deals < 2 { return 0 }
            let unit = Double(OddsResult.shareUnit)
            let d = Double(deals)
            let mean = Double(shares[p]) / unit / d
            let meanSq = Double(sharesSq[p]) / (unit * unit) / d
            let variance = max(meanSq - mean * mean, 0) * d / (d - 1)
            return 100 * (variance / d).squareRoot()
        }

        func maxStdErrPct() -> Double { (0..<n).map(stdErrPct).max() ?? 0 }

        func result(_ plan: Plan, exact: Bool, complete: Bool, seed: UInt64?) -> OddsResult {
            var players = Array(repeating: PlayerOdds.foldedSeat, count: seats)
            let d = Double(deals)
            for (p, seat) in plan.contestants.enumerated() {
                players[seat] = PlayerOdds(
                    folded: false, wins: wins[p], ties: ties[p], potShares: shares[p],
                    winPct: 100 * Double(wins[p]) / d, tiePct: 100 * Double(ties[p]) / d,
                    equityPct: 100 * Double(shares[p]) / (d * Double(OddsResult.shareUnit)),
                    equityStdErr: exact ? 0 : stdErrPct(p),
                    handCategoryPct: (0..<OddsEngine.categories).map { 100 * Double(categories[p * OddsEngine.categories + $0]) / d }
                )
            }
            return OddsResult(players: players, deals: deals, exact: exact, complete: complete, seed: exact ? nil : seed)
        }
    }

    /// The number of ways to choose k of n.
    static func choose(_ n: Int, _ k: Int) -> Int {
        if k < 0 || k > n { return 0 }
        var r = 1
        for i in 0..<k { r = r * (n - i) / (i + 1) }
        return r
    }

    private static func saturatingMultiply(_ a: Int, _ b: Int) -> Int {
        let (product, overflow) = a.multipliedReportingOverflow(by: b)
        return overflow ? Int.max : product
    }

    fileprivate static func requireInput(_ valid: Bool, _ message: @autoclosure () -> String) throws {
        if !valid { throw OddsInputError(message: message()) }
    }

    /// The SplitMix64 finalizer: well-spread, independent seeds per batch (Android's mix).
    public static func mix(_ seed: UInt64, _ batch: Int) -> UInt64 {
        var z = seed &+ UInt64(batch + 1) &* 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// A seeded random number generator (SplitMix64): the same seed deals the same cards on every iPhone.
public struct SplitMix64: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(seed: UInt64) { state = seed }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
