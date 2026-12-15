// Ports core/domain/history/NightCsv.kt.

/// Every saved night as CSV for a spreadsheet (PP-037, RFC 4180): a header, then one row per player per
/// night, the oldest night first and its players in finishing order. Amounts are plain numbers with two
/// decimals and a '.', in every currency; the last column holds the money symbol. Text holding a comma, a
/// quote or a line break is quoted, its quotes doubled; text a spreadsheet would run as a formula gets a
/// leading apostrophe. Lines end in CRLF.
public enum NightCsv {
    public static let header = [
        "date", "structure", "prize_pool", "players", "place", "player", "points",
        "buy_in", "rebuys", "rebuy_total", "add_ons", "add_on_total", "paid_in",
        "prize", "knockouts", "bounties", "won", "net", "rake", "currency",
    ]

    public static func of(_ nights: [SavedNight], currency: AppCurrency = MoneyFormat.current) -> String {
        var text = header.joined(separator: ",") + "\r\n"
        for night in nights.sorted(by: { ($0.date, $0.id) < ($1.date, $1.id) }) {
            for player in night.players { text += row(night, player, currency).joined(separator: ",") + "\r\n" }
        }
        return text
    }

    private static func row(_ night: SavedNight, _ player: NightPlayer, _ currency: AppCurrency) -> [String] {
        [
            night.date.description, field(night.structureName ?? ""), amount(night.prizePoolCents), "\(night.players.count)",
            "\(player.place)", field(player.name), "\(Season.points(place: player.place, players: night.players.count))",
            amount(player.entryCents), "\(player.rebuys)", amount(player.rebuyCents), "\(player.addOns)", amount(player.addOnCents),
            amount(player.paidInCents), amount(player.prizeCents), "\(player.knockouts)", amount(player.bountyCents),
            amount(player.wonCents), amount(player.netCents), amount(night.rakeCents), field(currency.symbol),
        ]
    }

    /// `text` as one CSV field.
    public static func field(_ text: String) -> String {
        let safe = text.first.map { "=+-@\t\r".contains($0) } == true ? "'\(text)" : text
        return safe.contains(where: { ",\"\n\r".contains($0) }) ? "\"\(safe.replacingOccurrences(of: "\"", with: "\"\""))\"" : safe
    }

    /// Whole cents as a plain number with two decimals: 1250 is "12.50", -50 is "-0.50".
    public static func amount(_ cents: Int64) -> String {
        let magnitude = cents.magnitude
        let fraction = String(magnitude % 100)
        return "\(cents < 0 ? "-" : "")\(magnitude / 100).\(fraction.count < 2 ? "0" + fraction : fraction)"
    }
}
