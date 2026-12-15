// Ports core/domain/settle/MinimumPayments.kt and SettleUp.kt. Kotlin keeps the balances in a
// LinkedHashMap, whose order breaks ties; here they are an ordered list of `Balance`s.

/// One payment of a settle-up: `fromId` pays `toId` `amountCents`.
public struct Transfer: Equatable, Hashable, Sendable, CustomStringConvertible {
    public var fromId: Int
    public var toId: Int
    public var amountCents: Int64

    public init(fromId: Int, toId: Int, amountCents: Int64) {
        self.fromId = fromId
        self.toId = toId
        self.amountCents = amountCents
    }

    public var description: String { "Transfer(\(fromId) pays \(toId) \(amountCents))" }
}

/// What one party is owed (positive) or owes (negative), in cents.
public struct Balance: Equatable, Hashable, Sendable {
    public var id: Int
    public var cents: Int64

    public init(_ id: Int, _ cents: Int64) {
        self.id = id
        self.cents = cents
    }
}

/// The payments that square a set of balances, in whole cents, and as few of them as possible.
///
/// A balance is what a party is owed (positive) or owes (negative); they add up to 0. Every payment goes
/// from a party who owes to a party who is owed, nobody pays more than they owe and nobody is paid more
/// than they are owed, so afterwards every balance is 0 to the cent.
///
/// **The fewest payments.** k parties with money to move need k − g payments, where g is the most groups
/// they can be split into that each add up to 0 on their own. `exact` finds the best split by a search
/// over every subset, which is instant while at most `exactMaxParties` parties have money to move: every
/// night of up to 10 players, with the Bank. Above that, `greedy` (largest debt to largest credit) needs
/// at most k − 1, the same bound, though not always the fewest (finding the fewest is NP-hard).
///
/// **Order.** The list reads payer by payer, the largest debt first, and each payer's payments largest
/// first; ties keep the balances' order. The same balances always give the same list.
public enum MinimumPayments {
    /// The exact search runs while at most this many balances are not 0 (2^11 subsets).
    public static let exactMaxParties = 11

    /// Balances that don't add up to 0 can't be squared.
    public struct Unbalanced: Error, Equatable {
        public let totalCents: Int64
    }

    /// The fewest payments that square `balances` (exact up to `exactMaxParties`, greedy above).
    public static func of(_ balances: [Balance]) throws -> [Transfer] {
        let parties = try parties(balances)
        let payments = parties.count <= exactMaxParties ? exactPayments(parties) : greedyPayments(parties)
        return ordered(parties, payments)
    }

    /// The exact minimum, whatever the size (2^k subsets: for tests and small k).
    public static func exact(_ balances: [Balance]) throws -> [Transfer] {
        let parties = try parties(balances)
        return ordered(parties, exactPayments(parties))
    }

    /// One greedy pass over all the balances: at most k − 1 payments for k parties with money to move.
    public static func greedy(_ balances: [Balance]) throws -> [Transfer] {
        let parties = try parties(balances)
        return ordered(parties, greedyPayments(parties))
    }

    private struct Party {
        let id: Int
        let cents: Int64
        let seat: Int
    }

    /// The parties with money to move, in the balances' order.
    private static func parties(_ balances: [Balance]) throws -> [Party] {
        let total = balances.reduce(0) { $0 + $1.cents }
        guard total == 0 else { throw Unbalanced(totalCents: total) }
        return balances.enumerated().compactMap { seat, balance in
            balance.cents != 0 ? Party(id: balance.id, cents: balance.cents, seat: seat) : nil
        }
    }

    /// The most zero-sum groups, then `greedyPayments` inside each. best[mask] is the most zero-sum groups
    /// along any order of adding the parties in mask one by one (a group closes each time the running sum
    /// is 0), which is the most groups mask splits into. Walking back from all of them along a best order
    /// recovers the groups.
    private static func exactPayments(_ parties: [Party]) -> [Transfer] {
        let count = parties.count
        if count == 0 { return [] }
        precondition(count < 31, "Too many parties for the exact search: \(count)")
        let all = (1 << count) - 1
        var sums = [Int64](repeating: 0, count: all + 1)
        var best = [Int](repeating: 0, count: all + 1)
        for mask in 1...all {
            let lowest = mask.trailingZeroBitCount
            sums[mask] = sums[mask & (mask - 1)] + parties[lowest].cents
            best[mask] = mostWithout(mask, best) + (sums[mask] == 0 ? 1 : 0)
        }
        var groups: [[Party]] = []
        var mask = all
        var groupEnd = all
        while mask != 0 {
            let previous = mask ^ bitToDrop(mask, best, sums)
            if sums[previous] == 0 {
                groups.append(members(groupEnd ^ previous, parties))
                groupEnd = previous
            }
            mask = previous
        }
        return groups.reversed().flatMap(greedyPayments)
    }

    /// The most groups in `mask` with one party left out.
    private static func mostWithout(_ mask: Int, _ best: [Int]) -> Int {
        var most = 0
        var bits = mask
        while bits != 0 {
            let bit = bits & -bits
            most = max(most, best[mask ^ bit])
            bits ^= bit
        }
        return most
    }

    /// The lowest party whose leaving keeps `mask` on a best order.
    private static func bitToDrop(_ mask: Int, _ best: [Int], _ sums: [Int64]) -> Int {
        let wanted = best[mask] - (sums[mask] == 0 ? 1 : 0)
        var bits = mask
        while bits != 0 {
            let bit = bits & -bits
            if best[mask ^ bit] == wanted { return bit }
            bits ^= bit
        }
        preconditionFailure("No best order through \(mask)")
    }

    private static func members(_ mask: Int, _ parties: [Party]) -> [Party] {
        parties.enumerated().filter { mask & (1 << $0.offset) != 0 }.map(\.element)
    }

    /// Debts and credits each sorted largest first (ties in the balances' order); the current debtor pays
    /// the current creditor the smaller of what the one still owes and the other is still owed, and
    /// whichever is done gives way to the next. m parties need at most m − 1 payments.
    private static func greedyPayments(_ parties: [Party]) -> [Transfer] {
        func largestFirst(_ a: (party: Party, cents: Int64), _ b: (party: Party, cents: Int64)) -> Bool {
            a.cents != b.cents ? a.cents > b.cents : a.party.seat < b.party.seat
        }
        var debtors = parties.filter { $0.cents < 0 }.map { (party: $0, cents: -$0.cents) }.sorted(by: largestFirst)
        var creditors = parties.filter { $0.cents > 0 }.map { (party: $0, cents: $0.cents) }.sorted(by: largestFirst)
        var payments: [Transfer] = []
        var d = 0
        var c = 0
        // The credits left always equal the debts left, so both lists run out together.
        while d < debtors.count && c < creditors.count {
            let amount = min(debtors[d].cents, creditors[c].cents)
            payments.append(Transfer(fromId: debtors[d].party.id, toId: creditors[c].party.id, amountCents: amount))
            debtors[d].cents -= amount
            creditors[c].cents -= amount
            if debtors[d].cents == 0 { d += 1 }
            if creditors[c].cents == 0 { c += 1 }
        }
        return payments
    }

    /// Payer by payer, the largest debt first (ties by seat); each payer's largest payment first (ties by seat).
    private static func ordered(_ parties: [Party], _ payments: [Transfer]) -> [Transfer] {
        var byId: [Int: Party] = [:]
        for party in parties { byId[party.id] = party }
        return payments.sortedStable { a, b in
            let from = (byId[a.fromId]!, byId[b.fromId]!)
            if from.0.cents != from.1.cents { return from.0.cents < from.1.cents }
            if from.0.seat != from.1.seat { return from.0.seat < from.1.seat }
            if a.amountCents != b.amountCents { return a.amountCents > b.amountCents }
            return byId[a.toId]!.seat < byId[b.toId]!.seat
        }
    }
}

/// Who pays whom at the end of the night, so that everyone is square.
///
/// - `balancesCents`: what each party is still owed (positive) or still owes (negative), the players in
///   seat order and then the Bank, under `bankId`. They add up to 0.
/// - `transfers`: the fewest payments that square them (`MinimumPayments`).
public struct SettleUp: Equatable, Sendable {
    public var balancesCents: [Balance]
    public var transfers: [Transfer]

    public init(balancesCents: [Balance], transfers: [Transfer]) {
        self.balancesCents = balancesCents
        self.transfers = transfers
    }

    /// Nobody owes anybody.
    public var isSquare: Bool { transfers.isEmpty }

    /// What `id` is owed (or owes, negative); nil if they aren't a party.
    public func balance(_ id: Int) -> Int64? { balancesCents.first { $0.id == id }?.cents }

    /// The Bank itself, as a party: it holds what was paid in and pays the winners. Players start at 1.
    public static let bankId = 0

    /// The settle-up from what the Bank recorded, once the night is over (there is a champion, so every
    /// prize and bounty has an owner); nil until then.
    ///
    /// Each player is owed their winnings until marked paid, and owes their entry (buy-in, food and bounty)
    /// until it is marked paid; rebuys and add-ons are paid when they are recorded. The Bank is the party
    /// in the middle: it holds what came in, pays what went out, and keeps the food money and the house
    /// rake (PP-145: the host's), so its balance is whatever squares the rest.
    ///
    /// A player who re-entered (PP-116) settles once, for all their entries together, under their first
    /// entry's id (`BankPlayer.people`); each entry owes what it cost to sit down then.
    public static func of(_ settlement: Settlement, players: [BankPlayer], money: MoneySettings) -> SettleUp? {
        guard settlement.isComplete else { return nil }
        var order: [Int] = []
        var balances: [Int: Int64] = [:]
        let person = BankPlayer.people(players)
        for player in players {
            let owed = settlement.forPlayer(player.id)?.winningsCents ?? 0
            let toReceive = player.paidOut ? 0 : owed
            let toPay = player.boughtIn ? 0 : player.entry(money).totalCents
            let party = person[player.id]!
            if balances[party] == nil { order.append(party) }
            balances[party, default: 0] += toReceive - toPay
        }
        let total = balances.values.reduce(0, +)
        if balances[bankId] == nil { order.append(bankId) }
        balances[bankId] = -total
        let list = order.map { Balance($0, balances[$0]!) }
        // The Bank's balance squares the rest, so the balances always add up to 0
        return SettleUp(balancesCents: list, transfers: try! MinimumPayments.of(list))
    }
}
