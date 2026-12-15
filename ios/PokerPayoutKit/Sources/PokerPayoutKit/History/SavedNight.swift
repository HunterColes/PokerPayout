// Ports core/domain/history/SavedNight.kt (SavedNight, NightPlayer, NightResults). `CalendarDay` stands in
// for java.time.LocalDate. Nights are saved as text by NightCodec; the CSV comes with backups.
import Foundation

/// A day on the calendar, without a time or a time zone (Java's `LocalDate`).
public struct CalendarDay: Hashable, Comparable, Sendable, CustomStringConvertible {
    public var year: Int
    public var month: Int
    public var day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    /// "2026-10-05", as `LocalDate.parse` reads it; nil for anything else.
    public init?(_ text: String) {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
              (1...12).contains(month), (1...31).contains(day) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let components = DateComponents(year: year, month: month, day: day)
        guard components.isValidDate(in: calendar) else { return nil }
        self.init(year: year, month: month, day: day)
    }

    /// The day `millis` (wall clock) falls on in `timeZone`.
    public init(wallClockMillis millis: Int64, timeZone: TimeZone = .current) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: Double(millis) / 1_000))
        self.init(year: parts.year!, month: parts.month!, day: parts.day!)
    }

    public static func < (a: CalendarDay, b: CalendarDay) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }

    /// "2026-10-05".
    public var description: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }
}

/// A finished tournament night as History keeps it (PP-037): the day it was played, the name of the setup
/// it was played with, the prize pool, and every player in finishing order with what they paid and what
/// they took home. Amounts are whole cents. A saved night is never edited.
public struct SavedNight: Equatable, Sendable {
    /// Stable while the night is kept; 0 until the store gives it one.
    public var id: Int64
    public var date: CalendarDay
    /// The preset the setup came from, or nil when it matched none.
    public var structureName: String?
    /// What the places shared: after the house rake, if there was one.
    public var prizePoolCents: Int64
    /// 1st first; never empty.
    public var players: [NightPlayer]
    /// The house rake kept off the prize money (PP-145); 0 for a night without one.
    public var rakeCents: Int64

    public init(id: Int64, date: CalendarDay, structureName: String?, prizePoolCents: Int64, players: [NightPlayer], rakeCents: Int64 = 0) {
        precondition(!players.isEmpty, "A night has players")
        self.id = id
        self.date = date
        self.structureName = structureName
        self.prizePoolCents = prizePoolCents
        self.players = players
        self.rakeCents = rakeCents
    }

    public var winner: NightPlayer { players[0] }
}

/// One player's night. `entryCents` is the buy-in, food and bounty; `rebuyCents` their rebuys at the
/// prices paid, `addOnCents` the same for add-ons; `prizeCents` what their place paid; `bountyCents` the
/// bounties they won (their knockouts' and, for the champion, their own and the unclaimed ones).
public struct NightPlayer: Equatable, Sendable {
    public var name: String
    public var place: Int
    public var entryCents: Int64
    public var rebuys: Int
    public var rebuyCents: Int64
    public var addOns: Int
    public var addOnCents: Int64
    public var prizeCents: Int64
    public var knockouts: Int
    public var bountyCents: Int64

    public init(
        name: String, place: Int, entryCents: Int64, rebuys: Int, rebuyCents: Int64, addOns: Int, addOnCents: Int64,
        prizeCents: Int64, knockouts: Int, bountyCents: Int64
    ) {
        self.name = name
        self.place = place
        self.entryCents = entryCents
        self.rebuys = rebuys
        self.rebuyCents = rebuyCents
        self.addOns = addOns
        self.addOnCents = addOnCents
        self.prizeCents = prizeCents
        self.knockouts = knockouts
        self.bountyCents = bountyCents
    }

    public var paidInCents: Int64 { entryCents + rebuyCents + addOnCents }
    public var wonCents: Int64 { prizeCents + bountyCents }
    public var netCents: Int64 { wonCents - paidInCents }
}

/// Tonight's results from the Bank, for History.
public enum NightResults {
    /// Every player in finishing order, or nil until the night is over: the Bank has a champion and
    /// everyone owed money (a prize or bounties) has been marked paid. `names` are the Bank's; a blank one
    /// is "Player N", as everywhere else.
    ///
    /// A player who re-entered (PP-116) is one line, under their first entry's name: their best place, and
    /// everything their entries paid and won added together.
    public static func of(_ settlement: Settlement, bank: [BankPlayer], names: [Int: String]) -> [NightPlayer]? {
        let settled = settlement.players.allSatisfy { $0.paidOut || $0.winningsCents == 0 }
        if !settlement.isComplete || !settled { return nil }
        var recorded: [Int: BankPlayer] = [:]
        for player in bank { recorded[player.id] = player }
        let person = BankPlayer.people(bank)
        // Grouped in the order each person first appears, like Kotlin's groupBy
        var order: [Int] = []
        var groups: [Int: [PlayerSettlement]] = [:]
        for entry in settlement.players where entry.place != nil {
            let id = person[entry.playerId] ?? entry.playerId
            if groups[id] == nil { order.append(id) }
            groups[id, default: []].append(entry)
        }
        let lines = order.map { line($0, groups[$0]!, recorded, names) }.sortedStable { $0.place < $1.place }
        return lines.isEmpty ? nil : lines
    }

    /// One player's entries (one, unless they re-entered) as their line of the night.
    private static func line(_ personId: Int, _ entries: [PlayerSettlement], _ recorded: [Int: BankPlayer], _ names: [Int: String]) -> NightPlayer {
        func sum<T: AdditiveArithmetic>(_ value: (PlayerSettlement) -> T) -> T { entries.reduce(.zero) { $0 + value($1) } }
        let name = names[personId]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return NightPlayer(
            name: name.isEmpty ? "Player \(personId)" : name,
            place: entries.map { $0.place ?? .max }.min() ?? .max,
            entryCents: sum { $0.costCents - $0.rebuyCostCents - $0.addOnCostCents },
            rebuys: sum { entry in recorded[entry.playerId].map { $0.rebuyPricesCents?.count ?? $0.rebuys } ?? 0 },
            rebuyCents: sum(\.rebuyCostCents),
            addOns: sum { entry in recorded[entry.playerId].map { $0.addOnPricesCents?.count ?? $0.addOns } ?? 0 },
            addOnCents: sum(\.addOnCostCents),
            prizeCents: sum(\.prizeCents),
            knockouts: sum(\.knockouts),
            bountyCents: sum { $0.knockoutBountyCents + $0.kingsBountyCents + $0.unclaimedBountyCents }
        )
    }
}
