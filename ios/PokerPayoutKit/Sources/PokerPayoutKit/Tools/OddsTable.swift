// Ports tools-feature's presentation/OddsTable.kt, OddsTableSeats.kt and OddsKeypad.kt: the odds screen's
// table and its rank-then-suit keypad, as plain values.
import Foundation

/// What is in one card slot: nothing yet, a card left unknown on purpose, or a known card.
public enum SlotValue: Equatable, Hashable, Sendable {
    /// Still to fill; counts as unknown for the odds.
    case empty
    /// Deliberately unknown ("a random card"): the keypad skips it. Hole cards only.
    case random
    case known(Int)

    public var card: Int? { if case let .known(card) = self { card } else { nil } }
}

/// A place a card can go: a seat's first or second hole card, or one of the five board slots.
public enum SlotRef: Equatable, Hashable, Sendable {
    case hole(seat: Int, index: Int)
    case board(Int)
}

/// The streets, by how many board cards are out.
public enum Street: Int, CaseIterable, Comparable, Sendable {
    case preflop = 0, flop = 3, turn = 4, river = 5

    public var boardCards: Int { rawValue }

    /// The street a board of `cards` is on; a part-dealt flop (1 or 2 cards) is still preflop.
    public static func of(_ cards: Int) -> Street { allCases.last { $0.boardCards <= cards } ?? .preflop }

    public static func < (a: Street, b: Street) -> Bool { a.rawValue < b.rawValue }
}

/// One seat in the odds table (Android's OddsSeat): two hole-card slots, and whether the player folded (a folded hand's cards are dead).
public struct OddsSeat: Equatable, Hashable, Sendable {
    public static let holeCards = 2

    public var cards: [SlotValue]
    public var folded: Bool

    public init(cards: [SlotValue] = [.empty, .empty], folded: Bool = false) {
        self.cards = cards
        self.folded = folded
    }

    /// The known hole cards, in slot order.
    public var known: [Int] { cards.compactMap(\.card) }
    /// Both cards are known.
    public var isKnown: Bool { known.count == Self.holeCards }
    /// No card is known: the whole hand is unknown (random, or not typed yet).
    public var isUnknown: Bool { known.isEmpty }
}

/// Everything the odds screen knows about the hand: 2 to 10 seats and five board slots. Every edit returns
/// a new table. The keypad fills slots in `order()`: each seat still in, first card then second, then the
/// board left to right; the board fills in order (a turn can't go in before the flop).
public struct OddsTable: Equatable, Hashable, Sendable {
    public static let minSeats = 2
    public static let maxSeats = 10
    public static let boardSlots = 5

    public private(set) var seats: [OddsSeat]
    public private(set) var board: [SlotValue]

    /// Nil unless there are 2 to 10 seats and five board slots, none random.
    public init?(seats: [OddsSeat], board: [SlotValue]) {
        guard (Self.minSeats...Self.maxSeats).contains(seats.count), board.count == Self.boardSlots, !board.contains(.random) else { return nil }
        self.seats = seats
        self.board = board
    }

    /// Two empty seats and an empty board.
    public init() {
        seats = Array(repeating: OddsSeat(), count: Self.minSeats)
        board = Array(repeating: .empty, count: Self.boardSlots)
    }

    /// The known board cards, left to right.
    public var boardCards: [Int] { board.compactMap(\.card) }
    public var street: Street { Street.of(boardCards.count) }
    /// Seats still in the hand.
    public var contestants: [Int] { seats.indices.filter { !seats[$0].folded } }
    /// Every known card on the table (hole cards, folded or not, and the board).
    public var usedCards: Set<Int> { Set(seats.flatMap(\.known) + boardCards) }
    /// Nothing typed and nobody folded.
    public var isEmpty: Bool { seats.allSatisfy { $0.cards.allSatisfy { $0 == .empty } && !$0.folded } && boardCards.isEmpty }
    /// Every seat still in has both cards known.
    public var allHandsKnown: Bool { contestants.allSatisfy { seats[$0].isKnown } }

    public func slot(_ ref: SlotRef) -> SlotValue {
        switch ref {
        case let .hole(seat, index): seats[seat].cards[index]
        case let .board(index): board[index]
        }
    }

    /// Every slot the keypad visits, in order: live seats' hole cards, then the board.
    public func order() -> [SlotRef] {
        contestants.flatMap { s in (0..<OddsSeat.holeCards).map { SlotRef.hole(seat: s, index: $0) } } + (0..<Self.boardSlots).map { SlotRef.board($0) }
    }

    /// The next empty slot after `after` in `order()`, wrapping round; nil when every slot is filled (or
    /// random). With `after` nil the search starts at the first slot.
    public func nextOpen(after: SlotRef? = nil) -> SlotRef? {
        let order = order()
        let start = after.flatMap { order.firstIndex(of: $0) }.map { $0 + 1 } ?? 0
        return (Array(order.dropFirst(start)) + order.prefix(start)).first { slot($0) == .empty }
    }

    /// Where a tap on `ref` aims the keypad: the slot itself, except that an empty board slot beyond the first
    /// empty one aims at that one (the flop comes before the turn).
    public func aim(_ ref: SlotRef) -> SlotRef {
        guard case let .board(index) = ref, board[index] == .empty, let firstOpen = board.firstIndex(of: .empty) else { return ref }
        return .board(min(firstOpen, index))
    }

    /// True if `card` can go in `ref`: it isn't already somewhere else on the table.
    public func canPlace(_ ref: SlotRef, _ card: Int) -> Bool {
        (0..<Cards.count).contains(card) && (!usedCards.contains(card) || slot(ref) == .known(card))
    }

    public func with(_ ref: SlotRef, _ value: SlotValue) -> OddsTable {
        var copy = self
        switch ref {
        case let .hole(seat, index): copy.seats[seat].cards[index] = value
        case let .board(index): copy.board[index] = value == .random ? .empty : value
        }
        return copy
    }

    /// Puts `card` in `ref`, or returns this table unchanged if the card is already elsewhere.
    public func place(_ ref: SlotRef, _ card: Int) -> OddsTable { canPlace(ref, card) ? with(ref, .known(card)) : self }

    /// The engine request for this table, or nil when there's nothing to work out: fewer than two players in
    /// the hand, or no hole card known yet. Unknown cards (empty or random) are dealt at random.
    public func toRequest() -> OddsRequest? {
        if contestants.count < Self.minSeats || contestants.allSatisfy({ seats[$0].isUnknown }) { return nil }
        return OddsRequest(seats: seats.map { Seat(cards: $0.known, folded: $0.folded) }, board: boardCards)
    }

    // MARK: Seats (each returns a new table, or this one if the edit isn't allowed)

    /// Marks `seat`'s empty slots random (a random hand if both were empty).
    public func randomHand(_ seat: Int) -> OddsTable {
        var copy = self
        copy.seats[seat].cards = seats[seat].cards.map { $0 == .empty ? .random : $0 }
        return copy
    }

    /// Clears both of `seat`'s cards (it stays folded or not).
    public func clearHand(_ seat: Int) -> OddsTable {
        var copy = self
        copy.seats[seat] = OddsSeat(folded: seats[seat].folded)
        return copy
    }

    /// One more seat with an unknown hand, up to 10.
    public func addSeat() -> OddsTable {
        guard seats.count < Self.maxSeats else { return self }
        var copy = self
        copy.seats.append(OddsSeat())
        return copy
    }

    /// Removes `seat`, down to two, as long as two players stay in the hand.
    public func removeSeat(_ seat: Int) -> OddsTable {
        var after = seats
        after.remove(at: seat)
        guard after.count >= Self.minSeats, after.filter({ !$0.folded }).count >= Self.minSeats else { return self }
        var copy = self
        copy.seats = after
        return copy
    }

    /// Folds `seat` (or brings it back), as long as two players stay in the hand.
    public func fold(_ seat: Int, _ folded: Bool) -> OddsTable {
        var copy = self
        copy.seats[seat].folded = folded
        return copy.seats.filter({ !$0.folded }).count >= Self.minSeats ? copy : self
    }

    /// Swaps the hands (and fold state) of seats `a` and `b`.
    public func swap(_ a: Int, _ b: Int) -> OddsTable {
        guard a != b, seats.indices.contains(a), seats.indices.contains(b) else { return self }
        var copy = self
        copy.seats.swapAt(a, b)
        return copy
    }

    /// A new deal at the same table: every card cleared and everyone back in.
    public func newHand() -> OddsTable {
        var copy = OddsTable()
        copy.seats = Array(repeating: OddsSeat(), count: seats.count)
        return copy
    }
}

/// The docked keypad: the slot it is filling (nil: closed) and the rank picked so far, waiting for a suit.
public struct KeypadState: Equatable, Sendable {
    public var target: SlotRef?
    public var rank: Int?

    public init(target: SlotRef? = nil, rank: Int? = nil) {
        self.target = target
        self.rank = rank
    }

    public var isOpen: Bool { target != nil }
}

/// The table and the keypad together: what one keypad or seat action changes.
public struct TableEdit: Equatable, Sendable {
    public var table: OddsTable
    public var keypad: KeypadState

    public init(table: OddsTable, keypad: KeypadState) {
        self.table = table
        self.keypad = keypad
    }
}

/// The rank-then-suit keypad (S8). After each card it moves to the next empty slot (the seats in order,
/// then the board) and closes when every slot is filled. A card already on the table can't be picked twice.
public enum OddsKeypad {
    /// Aims the keypad at `ref` (an empty board slot past the first empty one aims at that one).
    public static func select(_ edit: TableEdit, _ ref: SlotRef) -> TableEdit {
        TableEdit(table: edit.table, keypad: KeypadState(target: edit.table.aim(ref)))
    }

    /// Picks a rank; ignored with the keypad closed or when all four cards of that rank are out.
    public static func pickRank(_ edit: TableEdit, _ rank: Int) -> TableEdit {
        guard let target = edit.keypad.target, (0..<Cards.suits).contains(where: { edit.table.canPlace(target, Cards.of(rank: rank, suit: $0)) }) else { return edit }
        var next = edit
        next.keypad.rank = rank
        return next
    }

    /// Completes the picked rank with `suit`: the card goes in, the keypad moves on.
    public static func pickSuit(_ edit: TableEdit, _ suit: Int) -> TableEdit {
        guard let rank = edit.keypad.rank else { return edit }
        return place(edit, Cards.of(rank: rank, suit: suit))
    }

    /// Puts `card` in the keypad's slot and moves on; ignored if the card is already elsewhere.
    public static func place(_ edit: TableEdit, _ card: Int) -> TableEdit {
        guard let target = edit.keypad.target, edit.table.canPlace(target, card) else { return edit }
        let table = edit.table.place(target, card)
        return TableEdit(table: table, keypad: KeypadState(target: table.nextOpen(after: target)))
    }

    /// Clears the keypad's slot if it holds a card (or "random"); if it's empty, steps back to the card before
    /// it and clears that, like a text backspace.
    public static func backspace(_ edit: TableEdit) -> TableEdit {
        guard let target = edit.keypad.target else { return edit }
        let table = edit.table
        let order = table.order()
        let clear: SlotRef? = table.slot(target) != .empty ? target
            : order.prefix(max(order.firstIndex(of: target) ?? 0, 0)).last { table.slot($0) != .empty }
        guard let clear else {
            var next = edit
            next.keypad.rank = nil
            return next
        }
        return TableEdit(table: table.with(clear, .empty), keypad: KeypadState(target: clear))
    }

    /// Leaves the keypad seat's missing cards unknown ("a random hand") and moves to the next seat.
    public static func randomHand(_ edit: TableEdit) -> TableEdit {
        guard case let .hole(seat, _) = edit.keypad.target else { return edit }
        let table = edit.table.randomHand(seat)
        return TableEdit(table: table, keypad: KeypadState(target: table.nextOpen(after: .hole(seat: seat, index: 1))))
    }

    /// Keeps the keypad on a real, live slot after a seat change: a removed or folded seat's slot moves to the
    /// next empty one, and seats after a removed one shift down.
    public static func retarget(_ keypad: KeypadState, _ table: OddsTable, removedSeat: Int? = nil) -> KeypadState {
        guard case let .hole(targetSeat, index) = keypad.target else { return keypad }
        let seat: Int? = if let removedSeat {
            targetSeat < removedSeat ? targetSeat : targetSeat > removedSeat ? targetSeat - 1 : nil
        } else {
            targetSeat
        }
        if let seat, table.seats.indices.contains(seat), !table.seats[seat].folded {
            var next = keypad
            next.target = .hole(seat: seat, index: index)
            return next
        }
        return KeypadState(target: table.nextOpen())
    }
}

/// Reads and writes table slots as short strings: "As", "?" (random), "-" (empty).
public enum SlotCodec {
    public static func encode(_ slots: [SlotValue]) -> String {
        slots.map { slot in
            switch slot {
            case .empty: "-"
            case .random: "?"
            case let .known(card): Cards.format(card)
            }
        }.joined(separator: ",")
    }

    /// Exactly `size` slots from `text`; unreadable tokens become empty, and older saves ("As,Kd") still read.
    public static func decode(_ text: String, size: Int, allowRandom: Bool) -> [SlotValue] {
        let tokens = text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let slots: [SlotValue] = tokens.map { token in
            switch token {
            case "?": allowRandom ? .random : .empty
            case "-": .empty
            default: Cards.parse(token).map { .known($0) } ?? .empty
            }
        }
        return Array((slots + Array(repeating: .empty, count: size)).prefix(size))
    }
}
