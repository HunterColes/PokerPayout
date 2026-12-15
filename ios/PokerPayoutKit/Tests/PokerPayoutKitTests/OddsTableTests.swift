// Ports the keypad, seats and run-it-out parts of tools-feature's OddsCalculatorViewModelTest.kt, run on
// the Kit's OddsTable, OddsKeypad and RunItOutDealer (the iPhone's screen calls the same functions).
import Testing
@testable import PokerPayoutKit

private func card(_ text: String) -> Int { Cards.parse(text)! }
private func cards(_ text: String) -> [Int] { Cards.parseAll(text)! }

/// A table with these hands (a blank one is empty) and board, the keypad closed.
private func table(_ hands: String..., board: String = "") -> OddsTable {
    var t = OddsTable()
    for _ in 2..<hands.count { t = t.addSeat() }
    for (seat, hand) in hands.enumerated() {
        for (i, c) in cards(hand).enumerated() { t = t.place(.hole(seat: seat, index: i), c) }
    }
    for (i, c) in cards(board).enumerated() { t = t.place(.board(i), c) }
    return t
}

/// Types `text`'s cards on the keypad, rank then suit.
private func type(_ edit: TableEdit, _ text: String) -> TableEdit {
    cards(text).reduce(edit) { e, c in OddsKeypad.pickSuit(OddsKeypad.pickRank(e, Cards.rank(c)), Cards.suit(c)) }
}

private func fresh() -> TableEdit {
    let t = OddsTable()
    return TableEdit(table: t, keypad: KeypadState(target: t.nextOpen()))
}

@Suite struct OddsKeypadTests {
    @Test func aFreshTableOpensTheKeypadOnPlayer1sFirstCard() {
        #expect(fresh().keypad.target == .hole(seat: 0, index: 0))
    }

    @Test func typingFillsTheSeatsInOrderThenTheFlopTurnAndRiverThenCloses() {
        var e = type(fresh(), "As")
        #expect(e.keypad.target == .hole(seat: 0, index: 1))
        #expect(e.keypad.rank == nil)
        e = type(e, "Ks")
        #expect(e.keypad.target == .hole(seat: 1, index: 0))
        e = type(e, "Qh Qd")
        #expect(e.keypad.target == .board(0))
        e = type(e, "Js Ts 2c")
        #expect(e.keypad.target == .board(3))
        e = type(e, "7h")
        #expect(e.keypad.target == .board(4))
        e = type(e, "3d")
        #expect(e.keypad.target == nil, "every slot is full: the keypad closes")
        #expect(e.table.seats[0].known == cards("As Ks"))
        #expect(e.table.seats[1].known == cards("Qh Qd"))
        #expect(e.table.boardCards == cards("Js Ts 2c 7h 3d"))
        #expect(e.table.street == .river)
    }

    @Test func aCardOnTheTableCantBePickedAgain() {
        var e = type(fresh(), "As")
        e = OddsKeypad.pickSuit(OddsKeypad.pickRank(e, Cards.ace), 3)
        #expect(e.keypad.target == .hole(seat: 0, index: 1), "nothing placed, the keypad waits")
        #expect(e.table.seats[0].known == [card("As")])
        e = type(e, "Ah Ad Ac")
        e = OddsKeypad.pickRank(OddsKeypad.select(e, .board(0)), Cards.ace)
        #expect(e.keypad.rank == nil, "all four aces are out")
    }

    @Test func tappingACardRetypesItAndTheTurnSlotAimsAtTheFlopFirst() {
        let t = table("As Ks", "Qh Qd", board: "Js Ts 2c")
        var e = OddsKeypad.select(TableEdit(table: t, keypad: KeypadState()), .hole(seat: 0, index: 1))
        e = type(e, "Kh")
        #expect(e.table.seats[0].known == cards("As Kh"))
        let empty = OddsKeypad.select(TableEdit(table: table("As Ks", "Qh Qd"), keypad: KeypadState()), .board(3))
        #expect(empty.keypad.target == .board(0))
    }

    @Test func backspaceClearsTheSlotOrStepsBackToTheCardBefore() {
        var e = type(fresh(), "As Ks Qh")
        #expect(e.keypad.target == .hole(seat: 1, index: 1))
        e = OddsKeypad.backspace(e)
        #expect(e.keypad.target == .hole(seat: 1, index: 0))
        #expect(e.table.seats[1].isUnknown)
        e = OddsKeypad.backspace(OddsKeypad.select(e, .hole(seat: 0, index: 0)))
        #expect(e.table.seats[0].known == [card("Ks")])
        #expect(e.keypad.target == .hole(seat: 0, index: 0))
    }

    @Test func randomFillsTheSeatsMissingCardsAndMovesToTheNextSeat() {
        var e = OddsKeypad.randomHand(type(fresh(), "As Ks"))
        #expect(e.table.seats[1].cards == [.random, .random])
        #expect(e.keypad.target == .board(0))
        #expect(!e.table.allHandsKnown, "a random hand can't be run out")
        e = OddsKeypad.randomHand(e)
        #expect(e.table.board[0] == .empty, "the board can't be random")
    }

    @Test func aClosedKeypadTakesNoKeys() {
        var e = fresh()
        e.keypad = KeypadState()
        #expect(OddsKeypad.pickRank(e, 3).keypad.rank == nil)
    }
}

@Suite struct OddsTableSeatTests {
    @Test func addPlayerUpToTen() {
        var t = table("As Ks", "Qh Qd").addSeat()
        #expect(t.seats.count == 3)
        for _ in 0..<10 { t = t.addSeat() }
        #expect(t.seats.count == OddsTable.maxSeats)
    }

    @Test func removePlayerDownToTwo() {
        var t = table("As Ks", "Qh Qd", "8c 9c").removeSeat(1)
        #expect(t.seats.map(\.known) == [cards("As Ks"), cards("8c 9c")])
        t = t.removeSeat(0)
        #expect(t.seats.count == 2, "two players is the minimum")
    }

    @Test func foldMakesASeatsCardsDeadAndTheKeypadSkipsIt() async throws {
        var t = table("As Ks", "Qh Qd", "Jd Jc", board: "Js Ts 2c").fold(2, true)
        let r = try await OddsEngine.finalResult(t.toRequest()!)
        #expect(r.players[2].folded && r.players[2].equityPct == 0)
        #expect(abs(r.players[0].equityPct + r.players[1].equityPct - 100) <= 1e-9)
        #expect(r.deals == 903, "the folded jacks are dead: C(43, 2) runouts")
        #expect(!t.order().contains { if case let .hole(seat, _) = $0 { seat == 2 } else { false } })
        #expect(!t.fold(0, true).seats[0].folded, "two players must stay in the hand")
        t = t.fold(2, false)
        #expect(!t.seats[2].folded)
    }

    @Test func swapExchangesTwoSeatsHands() {
        let t = table("As Ks", "Qh Qd", board: "Js Ts 2c").swap(0, 1)
        #expect(t.seats[0].known == cards("Qh Qd") && t.seats[1].known == cards("As Ks"))
    }

    @Test func newHandClearsEveryCardButKeepsTheSeats() {
        let t = table("As Ks", "Qh Qd", "8c 9c", board: "Js Ts 2c").fold(2, true).newHand()
        #expect(t.seats.count == 3 && t.isEmpty)
    }

    @Test func anEmptyTableWorksNothingOut() {
        #expect(OddsTable().toRequest() == nil)
        #expect(table("As Ks", "").toRequest() != nil)
    }

    @Test func slotsSaveAndComeBack() {
        let slots: [SlotValue] = [.known(card("As")), .random, .empty]
        #expect(SlotCodec.encode(slots) == "As,?,-")
        #expect(SlotCodec.decode("As,?,-", size: 3, allowRandom: true) == slots)
        #expect(SlotCodec.decode("As,?", size: 3, allowRandom: false) == [.known(card("As")), .empty, .empty])
        #expect(SlotCodec.decode("As,Kd", size: 2, allowRandom: true) == [.known(card("As")), .known(card("Kd"))])
        #expect(SlotCodec.decode("Zz", size: 1, allowRandom: true) == [.empty])
    }
}

@Suite struct RunItOutTests {
    private func started(_ seed: UInt64 = 42) async throws -> RunOutState {
        try await RunItOutDealer.start(table("As Ks", "Qh Qd", board: "Js Ts 2c").toRequest()!, seed: seed)
    }

    @Test func startingShowsTheFlopWithThePreflopAndFlopEquity() async throws {
        let run = try await started()
        #expect(run.street == .flop)
        #expect(run.history.map(\.street) == [.preflop, .flop])
        #expect(abs(run.history[0].equityPct[0] - 46.21) <= 0.005)
        #expect(abs(run.history[1].equityPct[0] - 56.06) <= 0.005)
        #expect(run.runout == cards("6c Ad"), "seed 42, run 0 (pinned in OddsInsightsTests)")
        #expect(run.outs?.leadCount(0) == 16)
        #expect(run.nextStreet == .turn)
    }

    @Test func dealNextTurnsUpTheTurnThenTheRiverThenNothing() async throws {
        var run = try await RunItOutDealer.dealNext(try await started())
        #expect(run.board == cards("Js Ts 2c 6c"))
        #expect(run.street == .turn)
        // The 6♣ is a blank: 16 of 44 rivers, as for any blank
        #expect(abs(run.equity[0] - 36.36) <= 0.005)
        #expect(abs(run.delta[0] - -19.70) <= 0.005 && abs(run.delta[1] - 19.70) <= 0.005)
        #expect(run.outs?.leadCount(0) == 16)

        run = try await RunItOutDealer.dealNext(run)
        #expect(run.board == cards("Js Ts 2c 6c Ad"))
        #expect(run.isComplete)
        #expect(run.equity == [100, 0], "the A♦ pairs Player 1's ace")
        #expect(run.winners == [0])
        #expect(run.leaderBeforeRiver == 1)
        #expect(run.outs == nil)
        #expect(try await RunItOutDealer.dealNext(run) == run, "nothing left to deal")
    }

    @Test func runAgainDealsAFreshRunoutFromTheFlop() async throws {
        let run = try await RunItOutDealer.runAgain(try await RunItOutDealer.dealNext(try await started()))
        #expect(run.run == 1 && run.dealt == 0)
        #expect(run.street == .flop)
        #expect(run.history.count == 2, "back to preflop and flop")
        #expect(run.runout != cards("6c Ad"))
    }

    @Test func runItTwiceDealsTwoBoardsFromOneDeck() async throws {
        let run = try await RunItOutDealer.runTwice(try await started())
        let twice = try #require(run.twice)
        #expect(twice.count == 2)
        for board in twice {
            #expect(board.board.count == 5)
            #expect(Array(board.board.prefix(3)) == cards("Js Ts 2c"))
            #expect(abs(board.equityPct.reduce(0, +) - 100) <= 1e-9)
        }
        #expect(Set(twice[0].board.dropFirst(3)).isDisjoint(with: twice[1].board.dropFirst(3)))
        #expect(run.isComplete)
        let again = try await RunItOutDealer.runAgain(run)
        #expect(again.twice == nil)
        #expect(again.run == 3, "run it twice used runs 1 and 2")
    }

    @Test func theSameSeedReplaysTheSameCards() async throws {
        func river(_ seed: UInt64) async throws -> [Int] {
            try await RunItOutDealer.dealNext(try await RunItOutDealer.dealNext(try await started(seed))).board
        }
        #expect(try await river(7) == (try await river(7)))
        #expect(try await river(7) != (try await river(8)))
    }

    @Test func runItOutNeedsEveryHandKnown() async {
        await #expect(throws: OddsInputError.self) {
            _ = try await RunItOutDealer.start(table("As Ks", "Qh", board: "Js Ts 2c").toRequest()!, seed: 1)
        }
    }

    @Test func runItOutFromPreflopDealsTheFlopInOneGo() async throws {
        var run = try await RunItOutDealer.start(table("As Ks", "Qh Qd").toRequest()!, seed: 42)
        #expect(run.nextStreet == .flop)
        run = try await RunItOutDealer.dealNext(run)
        #expect(run.board.count == 3)
        #expect(run.history.map(\.street) == [.preflop, .flop])
    }
}
