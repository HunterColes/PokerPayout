import Foundation
import Observation
import PokerPayoutKit

/// The Bank's actions (Android's BankViewModel): each one changes the saved `BankRecord` at once and can
/// be undone, up to the last 20. Renaming is not an action Undo takes back, as on Android.
@MainActor
@Observable
final class BankModel {
    enum Purchase { case rebuy, addOn }

    /// What each undo puts back, newest last, with what it was.
    private(set) var undoStack: [(record: BankRecord, what: String)] = []
    /// The Bank as the latest action (or rename, or undo) left it. Once it has changed elsewhere since (a
    /// backup restored, seats removed, purchases cleared) Undo no longer fits, as on Android.
    private var lastLeft: BankRecord?
    /// The note saying what was just done, with Undo (Android's snackbar, PP-035): shown for 8 s.
    private(set) var note: UndoNote?
    /// A mystery envelope just drawn, to open (S5d).
    var envelope: EnvelopeReveal?

    private let store: AppStore
    private let clock: ClockModel
    private static let maxUndo = 20
    private static let maxPurchases = 20

    init(store: AppStore, clock: ClockModel) {
        self.store = store
        self.clock = clock
    }

    var canUndo: Bool { !undoStack.isEmpty && store.bank == lastLeft }
    var lastAction: String? { canUndo ? undoStack.last?.what : nil }

    /// The clock as the purchase windows see it.
    var clockStatus: ClockStatus {
        ClockState(setup: store.setup, timeline: clock.timeline, elapsedSeconds: clock.elapsedSeconds, settlement: store.settlement()).status
    }

    /// Whether `kind` can be bought now (PP-030), and what it costs.
    func window(_ kind: Purchase) -> PurchaseWindow {
        switch kind {
        case .rebuy: PurchaseWindow.rebuys(cutoffLevel: store.setup.rebuyUntilLevel, clock: clockStatus)
        case .addOn: PurchaseWindow.addOns(cutoffLevel: store.setup.rebuyUntilLevel, clock: clockStatus)
        }
    }

    func price(_ kind: Purchase) -> Int64 {
        kind == .rebuy ? store.setup.rebuyCents : store.setup.addOnCents
    }

    // MARK: - Actions

    func toggleBuyIn(_ id: Int) {
        var entry = store.bank.entry(id)
        entry.boughtIn.toggle()
        let cents = store.setup.money.entryCents
        record(entry.boughtIn ? "\(name(id)) paid the buy-in · \(SetupText.money(cents))" : "\(name(id))'s buy-in cleared") { $0.save(entry) }
    }

    /// One more `kind` at today's price, while its window is open.
    func addPurchase(_ id: Int, _ kind: Purchase) {
        let price = price(kind)
        var entry = store.bank.entry(id)
        guard price > 0, window(kind).isOpen, prices(entry, kind).count < Self.maxPurchases else { return }
        setPrices(&entry, kind, prices(entry, kind) + [price])
        record("\(kind == .rebuy ? "Rebuy" : "Add-on") for \(name(id)) · \(SetupText.money(price))") { $0.save(entry) }
    }

    /// The count sheet's answer: removes the newest first, adds at today's price (adding only while open).
    func setCount(_ id: Int, _ kind: Purchase, _ count: Int) {
        var entry = store.bank.entry(id)
        var list = prices(entry, kind)
        let target = min(max(count, 0), Self.maxPurchases)
        if target == list.count { return }
        if target < list.count {
            list.removeLast(list.count - target)
        } else {
            guard window(kind).isOpen, price(kind) > 0 else { return }
            list += Array(repeating: price(kind), count: target - list.count)
        }
        setPrices(&entry, kind, list)
        let noun = kind == .rebuy ? (target == 1 ? "rebuy" : "rebuys") : (target == 1 ? "add-on" : "add-ons")
        record("\(name(id)): \(target) \(noun)") { $0.save(entry) }
    }

    /// `id` is out, credited to `eliminator` (nil: nobody). In a mystery game, a credited knockout draws
    /// one of the envelopes left; the drawn amount is returned for the reveal.
    @discardableResult
    func knockOut(_ id: Int, by eliminator: Int?) -> Int64? {
        let settlement = store.settlement()
        let stillIn = settlement.players.count - settlement.standings.eliminated.count
        guard !store.bank.eliminationOrder.contains(id), stillIn > 1 else { return nil }
        let credit = eliminator.flatMap { $0 != id ? $0 : nil }
        var draw: Int64?
        if credit != nil, store.setup.money.bountyMode == .mystery {
            var random = SystemRandomNumberGenerator()
            draw = MysteryBounty.draw(settlement.envelopesLeft, using: &random)
        }
        var entry = store.bank.entry(id)
        entry.eliminatedBy = credit
        entry.bountyDrawCents = draw
        entry.outLevel = store.setup.clockStarted ? clockStatus.level : nil
        let place = stillIn
        let victim = name(id)
        record("\(victim) is out in \(ordinalOf(place))") { record in
            record.save(entry)
            record.eliminationOrder.removeAll { $0 == id }
            record.eliminationOrder.append(id)
        }
        let after = store.settlement()
        // What the knockout paid, as Android's BankFeedback says it
        if store.setup.bountyCents > 0 {
            var text = "\(victim) is out in \(ordinalOf(place))"
            if let credit {
                let who = name(credit)
                switch store.setup.money.bountyMode {
                case .standard: text += " · bounty to \(who)"
                case .mystery: text += draw.map { " · \(who) draws \(SetupText.money($0))" } ?? " · bounty to \(who)"
                case .progressive:
                    let cash = (after.forPlayer(credit)?.knockoutBountyCents ?? 0) - (settlement.forPlayer(credit)?.knockoutBountyCents ?? 0)
                    if store.bank.eliminationOrder.contains(credit) {
                        text += " · \(who) takes all \(SetupText.money(cash))"
                    } else {
                        text += " · \(who) takes \(SetupText.money(cash)), bounty now \(SetupText.money(after.forPlayer(credit)?.headBountyCents ?? 0))"
                    }
                }
            } else {
                text += " · bounty to the champion"
            }
            renameNote(text)
        }
        if let draw, let credit {
            let champion = after.championId
            envelope = EnvelopeReveal(
                eliminator: name(credit), victim: victim, cents: draw, envelopesLeft: after.envelopesLeft.count,
                champion: champion.map(name), championCents: champion.flatMap { after.forPlayer($0)?.kingsBountyCents } ?? 0
            )
        }
        clock.lookAtField()
        return draw
    }

    /// Back in the game: the knockout, its credit and any envelope drawn for it are taken back.
    func bringBack(_ id: Int) {
        guard store.bank.eliminationOrder.contains(id) else { return }
        var entry = store.bank.entry(id)
        entry.eliminatedBy = nil
        entry.bountyDrawCents = nil
        entry.outLevel = nil
        record("\(name(id)) is back in the game") { record in
            record.save(entry)
            record.eliminationOrder.removeAll { $0 == id }
        }
        clock.lookAtField()
    }

    func setPaid(_ id: Int, _ paid: Bool) {
        let winnings = store.settlement().forPlayer(id)?.winningsCents ?? 0
        var entry = store.bank.entry(id)
        guard entry.paidOut != paid, !paid || winnings > 0 else { return }
        entry.paidOut = paid
        record(paid ? "Paid \(name(id)) \(SetupText.money(winnings))" : "\(name(id)) marked not paid") { $0.save(entry) }
    }

    /// Ticks one settle-up payment. Ticking the last one records everyone square: every buy-in and every
    /// payout marked paid, in one action Undo takes back.
    func setSettlePaid(_ transfer: Transfer, _ paid: Bool, all transfers: [Transfer]) {
        let tick = SettleTick(transfer)
        var ticks = Set(store.bank.settlePaid)
        if paid { ticks.insert(tick) } else { ticks.remove(tick) }
        if transfers.allSatisfy({ ticks.contains(SettleTick($0)) }) {
            let settlement = store.settlement()
            record("Everyone is square: buy-ins and payouts marked paid") { record in
                for player in self.store.bank.entries(playerCount: self.store.setup.playerCount) {
                    var entry = record.entry(player.id)
                    entry.boughtIn = true
                    if (settlement.forPlayer(player.id)?.winningsCents ?? 0) > 0 { entry.paidOut = true }
                    record.save(entry)
                }
                record.settlePaid = []
            }
        } else {
            let payer = transfer.fromId == SettleUp.bankId ? "The bank" : name(transfer.fromId)
            let payee = transfer.toId == SettleUp.bankId ? "the bank" : name(transfer.toId)
            record(paid ? "\(payer) paid \(payee) \(SetupText.money(transfer.amountCents))" : "\(payer) hasn't paid \(payee) yet") { $0.settlePaid = ticks.sorted { ($0.fromId, $0.toId) < ($1.fromId, $1.toId) } }
        }
    }

    // MARK: - Late entries and re-entries (PP-116)

    /// A player who is out, by their latest entry, who can buy back in.
    struct ReEntryCandidate: Identifiable {
        var id: Int
        var name: String
        var place: Int?
    }

    static let maxEntries = 60

    /// Late entry is open: the clock is running (started, not finished), the late entry window is
    /// open, there's no champion yet, and there's room.
    var canTakeLateEntry: Bool {
        let entries = store.bank.entries(playerCount: store.setup.playerCount)
        return store.setup.clockStarted && !store.setup.clockFinished
            && PurchaseWindow.lateEntries(cutoffLevel: store.setup.lateEntryUntilLevel, clock: clockStatus).isOpen
            && store.settlement().championId == nil && entries.count < Self.maxEntries
    }

    /// The players whose every entry is out, by their latest entry, the latest out first.
    var reEntryCandidates: [ReEntryCandidate] {
        let entries = store.bank.entries(playerCount: store.setup.playerCount)
        let person = BankPlayer.people(entries.map(\.player))
        let order = store.bank.eliminationOrder
        let settlement = store.settlement()
        let byPerson = Dictionary(grouping: entries) { person[$0.id] ?? $0.id }
        return byPerson.values
            .filter { $0.allSatisfy { order.contains($0.id) } }
            .compactMap { $0.max { $0.id < $1.id } }
            .sorted { (order.firstIndex(of: $0.id) ?? -1) > (order.firstIndex(of: $1.id) ?? -1) }
            .map { ReEntryCandidate(id: $0.id, name: name($0.id), place: settlement.standings.placeOf($0.id)) }
    }

    /// A player who arrived late joins as the newest entry, bought in at today's price.
    func addLateEntry(_ name: String) {
        guard canTakeLateEntry else { return }
        let id = nextId
        var entry = BankEntry(id: id, name: PlayerNames.clean(name), boughtIn: true)
        setEntryPrice(&entry)
        record("\(PlayerNames.isPlaceholder(entry.name) ? "Player \(id)" : entry.name) joins late · \(SetupText.money(store.setup.money.entryCents)) paid") { $0.save(entry) }
    }

    /// `id`, who is out, buys back in as a new entry: a new stack and buy-in at today's price. Their
    /// knockout stays where it was.
    func reEnter(_ id: Int) {
        guard canTakeLateEntry, reEntryCandidates.contains(where: { $0.id == id }) else { return }
        let entries = store.bank.entries(playerCount: store.setup.playerCount)
        let person = BankPlayer.people(entries.map(\.player))
        let newId = nextId
        var entry = BankEntry(id: newId, name: name(id), boughtIn: true)
        entry.reEntryOf = person[id] ?? id
        setEntryPrice(&entry)
        record("\(name(id)) re-enters · \(SetupText.money(store.setup.money.entryCents)) paid") { $0.save(entry) }
    }

    /// The id after every seat's and entry's, so a new one never writes over another.
    private var nextId: Int {
        (store.bank.entries(playerCount: store.setup.playerCount).map(\.id).max() ?? 0) + 1
    }

    private func setEntryPrice(_ entry: inout BankEntry) {
        let money = store.setup.money
        entry.entryBuyInCents = money.buyInCents
        entry.entryFoodCents = money.foodCents
        entry.entryBountyCents = money.bountyCents
    }

    /// Blank goes back to "Player N". A real name joins the regulars, dated today.
    func rename(_ id: Int, _ name: String) {
        var entry = store.bank.entry(id)
        entry.name = PlayerNames.clean(name)
        let undoable = canUndo
        store.bank.save(entry)
        if undoable { lastLeft = store.bank }
        remember(entry.name)
    }

    // MARK: - Tonight's players (PP-110)

    /// Everyone the host has played with, regulars first (`Roster`), over the saved nights too.
    var roster: [Regular] {
        Roster.of(store.nights, known: store.regulars.knownPlayers, merges: store.regulars.playerMerges)
    }

    /// The seat `person` (a merge key) holds tonight, if any.
    func seat(of name: String) -> Int? {
        let merges = store.regulars.playerMerges
        let person = merges.key(name)
        return store.bank.entries(playerCount: store.setup.playerCount)
            .last { !PlayerNames.isPlaceholder($0.name) && merges.key($0.name) == person }?.id
    }

    var namedSeats: Int {
        store.bank.entries(playerCount: store.setup.playerCount).filter { !PlayerNames.isPlaceholder($0.name) }.count
    }

    /// Not at the table, they take the first seat nobody named (a new seat when every seat has a name);
    /// at the table, their seat is nobody's again ("Player 3").
    func toggleRegular(_ name: String) {
        if let held = seat(of: name) { rename(held, "") } else { take(name) }
    }

    /// Quick add: `typed` takes a seat as a regular tapped would, and joins the regulars if new.
    func addRegular(_ typed: String) {
        let name = PlayerNames.clean(typed)
        guard !PlayerNames.isPlaceholder(name), seat(of: name) == nil else { return }
        let person = store.regulars.playerMerges.key(name)
        take(roster.first { $0.key == person }?.name ?? name)
    }

    private func take(_ name: String) {
        let seats = store.bank.entries(playerCount: store.setup.playerCount).filter { $0.entryBuyInCents == nil }
        if let open = seats.first(where: { PlayerNames.isPlaceholder($0.name) }) {
            rename(open.id, name)
        } else if nextId <= TournamentSetup.playerRange.upperBound {
            // After any late entries: the seat next to the last one may be a late entry's
            let id = nextId
            store.setPlayerCount(id)
            rename(id, name)
        }
    }

    private func remember(_ name: String) {
        store.regulars.remember(name, on: Regulars.today(SystemTimeSource()))
    }

    /// How many `kind` are recorded tonight, every player's.
    func purchaseCount(_ kind: Purchase) -> Int {
        store.bank.entries.reduce(0) { $0 + prices($1, kind).count }
    }

    /// PP-014: a $0 rebuy or add-on turns them off, clearing every one recorded. As on Android it is
    /// asked first and not undone (Undo would bring back purchases the $0 amount no longer offers).
    func clearPurchases(_ kind: Purchase) {
        var record = store.bank
        for var entry in record.entries {
            setPrices(&entry, kind, [])
            record.save(entry)
        }
        store.bank = record
    }

    /// Clears tonight's records (buy-ins, purchases, knockouts, payouts); the names stay.
    func reset() {
        record("Bank reset") { record in
            record.entries = record.entries.filter { $0.entryBuyInCents == nil }.map { BankEntry(id: $0.id, name: $0.name) }
            record.eliminationOrder = []
            record.settlePaid = []
        }
    }

    func undo() {
        guard canUndo, let last = undoStack.popLast() else { return }
        // Names may have changed since; keep today's
        var restored = last.record
        for entry in store.bank.entries {
            if let index = restored.entries.firstIndex(where: { $0.id == entry.id }) {
                restored.entries[index].name = entry.name
            } else if entry.entryBuyInCents == nil, !entry.name.isEmpty {
                restored.save(BankEntry(id: entry.id, name: entry.name))
            }
        }
        store.bank = restored
        lastLeft = restored
        note = nil
        envelope = nil
        clock.lookAtField()
    }

    /// The note's Undo: takes back the action it describes, if it is still the latest.
    func undoNote(_ shown: UndoNote) {
        guard note?.id == shown.id, undoStack.count == shown.depth else { return }
        undo()
    }

    /// The note goes away (its time is up).
    func dismissNote(_ shown: UndoNote) {
        if note?.id == shown.id { note = nil }
    }

    /// A fuller message for the action just recorded.
    private func renameNote(_ text: String) {
        guard let note else { return }
        self.note = UndoNote(text: text, depth: note.depth)
    }

    // MARK: - Helpers

    func name(_ id: Int) -> String { store.bank.name(id) }

    private func record(_ what: String, _ change: (inout BankRecord) -> Void) {
        let before = store.bank
        var after = before
        change(&after)
        guard after != before else { return }
        if before != lastLeft { undoStack = [] }
        undoStack.append((before, what))
        if undoStack.count > Self.maxUndo { undoStack.removeFirst() }
        store.bank = after
        lastLeft = after
        note = UndoNote(text: what, depth: undoStack.count)
    }

    private func prices(_ entry: BankEntry, _ kind: Purchase) -> [Int64] {
        kind == .rebuy ? entry.rebuyPricesCents : entry.addOnPricesCents
    }

    private func setPrices(_ entry: inout BankEntry, _ kind: Purchase, _ prices: [Int64]) {
        if kind == .rebuy { entry.rebuyPricesCents = prices } else { entry.addOnPricesCents = prices }
    }
}

/// "Rita is out in 8th · bounty to Marcus", with Undo: what the Bank just did. `depth` is the undo
/// stack's size when it was done, so Undo only takes back that action.
struct UndoNote: Equatable, Identifiable {
    let id = UUID()
    let text: String
    let depth: Int
}

/// The envelope a knockout drew (S5d): who drew it, for whom, how much, and what is left.
struct EnvelopeReveal: Equatable, Identifiable {
    let id = UUID()
    let eliminator: String
    let victim: String
    let cents: Int64
    let envelopesLeft: Int
    let champion: String?
    let championCents: Int64
}
