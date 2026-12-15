// Ports core/domain/history/Season.kt.
import Foundation

/// One player's line in the season's standings. `rank` is shared by players level on points.
public struct Standing: Equatable, Sendable {
    public var rank: Int
    public var name: String
    public var points: Int
    public var nights: Int
    public var wins: Int

    public init(rank: Int, name: String, points: Int, nights: Int, wins: Int) {
        self.rank = rank
        self.name = name
        self.points = points
        self.nights = nights
        self.wins = wins
    }
}

/// The season's points standings (PP-037), with one fixed rule: in a night of N players, 1st scores N
/// points, 2nd N - 1, and so on down to 1 point for the first player out. Everyone who plays scores, and
/// a bigger night is worth more.
///
/// A player is the same player on every night their name is, after trimming and ignoring case ("dana "
/// is Dana); the standings show the latest night's spelling. Names merged in History (`PlayerMerges`,
/// PP-110) count as the name kept, which the standings show. Players level on points share a rank; the
/// list puts more wins first, then the name.
public enum Season {
    /// Points for finishing `place` of `players`.
    public static func points(place: Int, players: Int) -> Int { max(players - place + 1, 1) }

    /// How a name matches across nights: trimmed, in lower case.
    public static func key(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// The years with a saved night, the latest first.
    public static func years(_ nights: [SavedNight]) -> [Int] {
        Array(Set(nights.map(\.date.year))).sorted(by: >)
    }

    private final class Tally {
        var name: String
        var spelled = false
        var points = 0
        var nights = 0
        var wins = 0
        var lastNight = -1
        init(_ name: String) { self.name = name }
    }

    /// The standings over the nights played in `year`, or over every night when it is nil, with the names
    /// `merges` counts as one person added up.
    public static func standings(_ nights: [SavedNight], year: Int? = nil, merges: PlayerMerges = .none) -> [Standing] {
        var order: [String] = []
        var tallies: [String: Tally] = [:]
        for (index, night) in latestFirst(nights.filter { year == nil || $0.date.year == year }).enumerated() {
            let people = people(night, merges: merges)
            for (at, player) in night.players.enumerated() {
                let person = people[at]
                let tally = tallies[person] ?? {
                    let fresh = Tally(merges.resolve(player.name))
                    tallies[person] = fresh
                    order.append(person)
                    return fresh
                }()
                // The latest night is read first, so its spelling of the name kept is the one shown
                if !tally.spelled && key(player.name) == person {
                    tally.name = player.name.trimmingCharacters(in: .whitespacesAndNewlines)
                    tally.spelled = true
                }
                tally.points += points(place: player.place, players: night.players.count)
                if player.place == 1 { tally.wins += 1 }
                if tally.lastNight != index { tally.nights += 1 }
                tally.lastNight = index
            }
        }
        let sorted = order.map { tallies[$0]! }.sortedStable { a, b in
            if a.points != b.points { return a.points > b.points }
            if a.wins != b.wins { return a.wins > b.wins }
            return key(a.name) < key(b.name)
        }
        var rank = 0
        return sorted.enumerated().map { index, tally in
            if index == 0 || tally.points != sorted[index - 1].points { rank = index + 1 }
            return Standing(rank: rank, name: tally.name, points: tally.points, nights: tally.nights, wins: tally.wins)
        }
    }

    /// `nights` the latest first: by day, then the latest saved.
    public static func latestFirst(_ nights: [SavedNight]) -> [SavedNight] {
        nights.sortedStable { a, b in a.date != b.date ? a.date > b.date : a.id > b.id }
    }

    /// Who each of `night`'s players is (a `key`), in finishing order, with `merges` applied. Two players
    /// of one night are never one person: where a merge would make them so, each counts under their own
    /// name that night, so nobody scores twice in a night.
    public static func people(_ night: SavedNight, merges: PlayerMerges = .none) -> [String] {
        let merged = night.players.map { merges.key($0.name) }
        var count: [String: Int] = [:]
        for person in merged { count[person, default: 0] += 1 }
        return night.players.enumerated().map { at, player in count[merged[at]]! > 1 ? key(player.name) : merged[at] }
    }

    /// The top of `standings`: the player of the year, or several when they are level on points.
    public static func leaders(_ standings: [Standing]) -> [Standing] {
        Array(standings.prefix { $0.rank == 1 })
    }
}

