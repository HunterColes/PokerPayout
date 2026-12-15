// Ports core/domain/players/Roster.kt (PlayerNames, KnownPlayer, Regular, Roster) and the rules of
// Regulars.kt (the roster from what it is made of, and today on the phone's clock). Regulars' live
// streams of the saved nights and names belong to the app.
import Foundation

/// Players' names as the app keeps them (PP-110).
public enum PlayerNames {
    /// Longer than any name at a home game.
    public static let maxLength = 40

    /// "Player 3", or nothing at all: a seat nobody named, never anyone's name.
    public static func isPlaceholder(_ name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty || trimmed.wholeMatch(of: /Player \d+/) != nil
    }

    /// `name` as saved: trimmed, single spaces, at most `maxLength` characters.
    public static func clean(_ name: String) -> String {
        let single = name.trimmingCharacters(in: .whitespacesAndNewlines).replacing(/\s+/, with: " ")
        return String(single.prefix(maxLength)).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// A name the Bank has used (typed, or picked for tonight), and the last day it did.
public struct KnownPlayer: Equatable, Sendable {
    public var name: String
    public var lastSeen: CalendarDay

    public init(name: String, lastSeen: CalendarDay) {
        self.name = name
        self.lastSeen = lastSeen
    }
}

/// Someone the host has played with (PP-110): from the saved nights in History and the names used in the
/// Bank, with the names merged in History as one person.
public struct Regular: Equatable, Sendable {
    /// The name shown: the latest spelling of the name kept.
    public var name: String
    /// Who they are (`PlayerMerges.key`): a name with this key is them.
    public var key: String
    /// The saved nights they played, all time.
    public var nights: Int
    /// How many of the latest `Roster.recentNights` saved nights they played.
    public var recentNights: Int
    /// The day of the latest saved night they played; nil when none.
    public var lastPlayed: CalendarDay?
    /// The latest day they played or the Bank used their name; nil when neither.
    public var lastSeen: CalendarDay?

    public init(name: String, key: String, nights: Int, recentNights: Int, lastPlayed: CalendarDay?, lastSeen: CalendarDay?) {
        self.name = name
        self.key = key
        self.nights = nights
        self.recentNights = recentNights
        self.lastPlayed = lastPlayed
        self.lastSeen = lastSeen
    }
}

/// The roster of regulars (PP-110): everyone in saved nights and known players, as one person per merged
/// name, regulars first. Seats nobody named ("Player 3") are nobody.
///
/// The order: who played most of the latest `recentNights` saved nights, then who was seen last (played,
/// or named in the Bank), then who played most nights of all, then by name.
public enum Roster {
    public static let recentNights = 10
    private static let minCloseLength = 3
    private static let maxTypos = 2

    public static func of(_ nights: [SavedNight], known: [KnownPlayer], merges: PlayerMerges = .none) -> [Regular] {
        var order: [String] = []
        var tallies: [String: Tally] = [:]
        func tally(_ person: String, _ name: String) -> Tally {
            if let existing = tallies[person] { return existing }
            let fresh = Tally(key: person, name: merges.resolve(name))
            tallies[person] = fresh
            order.append(person)
            return fresh
        }
        for (index, night) in Season.latestFirst(nights).enumerated() {
            let people = Season.people(night, merges: merges)
            for (at, player) in night.players.enumerated() where !PlayerNames.isPlaceholder(player.name) {
                tally(people[at], player.name).played(player.name, night.date, index)
            }
        }
        for player in known.sortedStable(by: { $0.lastSeen > $1.lastSeen }) where !PlayerNames.isPlaceholder(player.name) {
            tally(merges.key(player.name), player.name).seen(player.name, player.lastSeen)
        }
        return order.map { tallies[$0]! }
            .filter { !PlayerNames.isPlaceholder($0.name) }
            .map { $0.regular() }
            .sortedStable(by: ranksBefore)
    }

    /// Kotlin's order: descending with nil last for the day, ascending by key at the end.
    private static func ranksBefore(_ a: Regular, _ b: Regular) -> Bool {
        if a.recentNights != b.recentNights { return a.recentNights > b.recentNights }
        if a.lastSeen != b.lastSeen {
            guard let first = a.lastSeen else { return false }
            guard let second = b.lastSeen else { return true }
            return first > second
        }
        if a.nights != b.nights { return a.nights > b.nights }
        return a.key < b.key
    }

    /// The latest saved night `a` and `b` both played, as `merges` has them; nil when they never played
    /// the same night, and so could be one person.
    public static func sharedNight(_ nights: [SavedNight], _ a: String, _ b: String, merges: PlayerMerges = .none) -> SavedNight? {
        let first = merges.key(a)
        let second = merges.key(b)
        if first == second { return nil }
        return Season.latestFirst(nights).first { night in
            let people = night.players.map { merges.key($0.name) }
            return people.contains(first) && people.contains(second)
        }
    }

    /// True when `a` and `b` look like two spellings of one name: one starts the other ("Mike",
    /// "Mike R."), they share a first word, or they are a letter or two apart ("Danny", "Dany").
    public static func looksAlike(_ a: String, _ b: String) -> Bool {
        let first = Season.key(a)
        let second = Season.key(b)
        if first.isEmpty || second.isEmpty || first == second { return false }
        let sameStart = first.hasPrefix(second) || second.hasPrefix(first)
        let sameFirstWord = first.prefix { $0 != " " } == second.prefix { $0 != " " }
        let close = min(first.utf16.count, second.utf16.count) >= minCloseLength && distance(first, second) <= maxTypos
        return sameStart || sameFirstWord || close
    }

    /// Letters added, removed or changed to turn `a` into `b` (Levenshtein), counted in UTF-16 units like
    /// Kotlin's strings.
    static func distance(_ a: String, _ b: String) -> Int {
        let a = Array(a.utf16)
        let b = Array(b.utf16)
        var previous = Array(0...b.count)
        for (i, x) in a.enumerated() {
            var current = [Int](repeating: 0, count: b.count + 1)
            current[0] = i + 1
            for (j, y) in b.enumerated() {
                current[j + 1] = min(previous[j + 1] + 1, current[j] + 1, previous[j] + (x == y ? 0 : 1))
            }
            previous = current
        }
        return previous[b.count]
    }

    private final class Tally {
        let key: String
        var name: String
        private var spelled = false
        private var lastNight = -1
        var nights = 0
        var recent = 0
        var lastPlayed: CalendarDay?
        var lastSeen: CalendarDay?

        init(key: String, name: String) {
            self.key = key
            self.name = name
        }

        /// They played the `night`th night, the latest first (0), so the first spelling of the name kept
        /// is the latest. A name twice in one night is one night.
        func played(_ spelling: String, _ day: CalendarDay, _ night: Int) {
            if night != lastNight {
                nights += 1
                if night < Roster.recentNights { recent += 1 }
                lastNight = night
            }
            lastPlayed = lastPlayed.map { max($0, day) } ?? day
            seenOn(day)
            spell(spelling)
        }

        func seen(_ spelling: String, _ day: CalendarDay) {
            seenOn(day)
            spell(spelling)
        }

        private func seenOn(_ day: CalendarDay) {
            lastSeen = lastSeen.map { max($0, day) } ?? day
        }

        private func spell(_ spelling: String) {
            if !spelled && Season.key(spelling) == key {
                name = spelling.trimmingCharacters(in: .whitespacesAndNewlines)
                spelled = true
            }
        }

        func regular() -> Regular {
            Regular(name: name, key: key, nights: nights, recentNights: recent, lastPlayed: lastPlayed, lastSeen: lastSeen)
        }
    }
}

/// The regulars as the screens use them (PP-110): today on the phone's clock, for the names the Bank
/// remembers. The roster itself is `Roster.of` over the saved nights, the Bank's names and the merges.
public enum Regulars {
    /// Today on the phone's clock and in its time zone.
    public static func today(_ time: TimeSource, timeZone: TimeZone = .current) -> CalendarDay {
        CalendarDay(wallClockMillis: time.wallClockMillis(), timeZone: timeZone)
    }
}
