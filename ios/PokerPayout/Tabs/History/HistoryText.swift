import Foundation
import PokerPayoutKit

/// History's words (Android's HistoryText.kt).
enum HistoryText {
    static let separator = " · "

    /// "Oct 2, 2026".
    static func date(_ day: CalendarDay) -> String {
        var parts = DateComponents()
        parts.year = day.year
        parts.month = day.month
        parts.day = day.day
        let date = Calendar(identifier: .gregorian).date(from: parts) ?? .now
        return date.formatted(.dateTime.month(.abbreviated).day().year())
    }

    static func count(_ n: Int, _ one: String, _ many: String) -> String { "\(n) \(n == 1 ? one : many)" }

    /// "9 players".
    static func players(_ count: Int) -> String { self.count(count, "player", "players") }

    /// "9 players · Dana won".
    static func nightLine(_ night: SavedNight) -> String { "\(players(night.players.count))\(separator)\(night.winner.name) won" }

    /// "3 nights · 2 wins", or "3 nights" without a win.
    static func record(_ standing: Standing) -> String {
        var parts = [count(standing.nights, "night", "nights")]
        if standing.wins > 0 { parts.append(count(standing.wins, "win", "wins")) }
        return parts.joined(separator: separator)
    }

    /// "Player of 2026: Dana", "Players of 2026, tied: Dana, Sam", "Most points all time: Dana".
    static func leaders(year: Int?, _ leaders: [Standing]) -> String? {
        guard !leaders.isEmpty else { return nil }
        let names = leaders.map(\.name).joined(separator: ", ")
        let tied = leaders.count > 1
        if let year { return tied ? "Players of \(year), tied: \(names)" : "Player of \(year): \(names)" }
        return tied ? "Most points all time, tied: \(names)" : "Most points all time: \(names)"
    }

    /// "Paid in $50 · 1 rebuy · 2 knockouts · bounties $10".
    static func details(_ player: NightPlayer) -> String {
        var parts = ["Paid in \(SetupText.money(player.paidInCents))"]
        if player.rebuys > 0 { parts.append(count(player.rebuys, "rebuy", "rebuys")) }
        if player.addOns > 0 { parts.append(count(player.addOns, "add-on", "add-ons")) }
        if player.knockouts > 0 { parts.append(count(player.knockouts, "knockout", "knockouts")) }
        if player.bountyCents > 0 { parts.append("bounties \(SetupText.money(player.bountyCents))") }
        return parts.joined(separator: separator)
    }

    /// The night as plain text to share: the day (and the setup's name), the pool, then every player in
    /// finishing order with what they won and their knockouts.
    static func share(_ night: SavedNight) -> String {
        let day = date(night.date)
        var text = night.structureName.map { "Poker night, \(day) (\($0))" } ?? "Poker night, \(day)"
        text += "\nPrize pool \(SetupText.money(night.prizePoolCents))\(separator)\(players(night.players.count))"
        if night.rakeCents > 0 { text += "\(separator)House rake \(SetupText.money(night.rakeCents))" }
        text += "\n"
        for player in night.players {
            text += player.wonCents > 0
                ? "\n\(ordinalOf(player.place)) \(player.name): \(SetupText.money(player.wonCents))"
                : "\n\(ordinalOf(player.place)) \(player.name)"
            if player.knockouts > 0 { text += "\(separator)\(count(player.knockouts, "knockout", "knockouts"))" }
        }
        return text
    }
}
