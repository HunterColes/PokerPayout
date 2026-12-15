// Reads and writes the "game" section's settings files as Android keeps them (TournamentPreferences.kt,
// TimerPreferences.kt and BankPreferences.kt: their keys and formats, and the older keys their migrations
// bring up to date), so tonight's game moves between the two apps. iPhone only: Android saves its files
// whole and reads them back itself.
import Foundation

/// A player's line in Android's Bank (`bank_prefs`), keyed `player_..._<id>`.
public struct AndroidBankPlayer: Equatable, Sendable {
    public var id: Int
    /// nil when nobody named the seat ("Player 3").
    public var name: String?
    public var boughtIn = false
    public var paidOut = false
    public var rebuyPricesCents: [Int64] = []
    public var addOnPricesCents: [Int64] = []
    public var eliminatedBy: Int?
    public var bountyDrawCents: Int64?
    public var entryPrice: EntryPrice?
    public var reEntryOf: Int?
    public var outLevel: Int?

    public init(id: Int, name: String? = nil) {
        self.id = id
        self.name = name
    }
}

/// Tonight's game as Android's settings files hold it: the tournament setup, the clock and the Bank.
public struct AndroidGame: Equatable, Sendable {
    public var playerCount = TournamentDefaults.playerCount
    public var buyInCents = TournamentDefaults.buyInCents
    public var foodCents = TournamentDefaults.foodPerPlayerCents
    public var bountyCents = TournamentDefaults.bountyPerPlayerCents
    public var rebuyCents = TournamentDefaults.rebuyPerPlayerCents
    public var addOnCents = TournamentDefaults.addOnPerPlayerCents
    public var bountyMode = BountyMode.standard
    public var rakeBasisPoints = 0
    public var rebuyUntilLevel = 0
    public var lateEntryUntilLevel = 0
    /// nil when the file has none: the app's default for the players.
    public var payoutWeights: [Int]?
    public var payoutPreset: PayoutPreset?
    public var payoutRounding = PayoutRounding.default
    public var durationMinutes = TournamentDefaults.durationMinutes
    public var roundLengthMinutes = TournamentDefaults.roundLengthMinutes
    public var smallestChip = TournamentDefaults.smallestChip
    public var startingChips = TournamentDefaults.startingChips
    public var breakEveryLevels = TournamentDefaults.breakEveryLevels
    public var breakLengthMinutes = TournamentDefaults.breakLengthMinutes
    public var breakMessage = ""
    public var anteFromLevel = 0
    public var started = false
    public var finished = false
    /// Play time; a restored clock comes back paused here, since the anchor that keeps a running clock
    /// right is about one phone and isn't in backups.
    public var elapsedMillis: Int64 = 0
    public var roundLengthAtStart = TournamentDefaults.roundLengthMinutes
    public var smallestChipAtStart = TournamentDefaults.smallestChip
    public var startingChipsAtStart = TournamentDefaults.startingChips
    public var colorUpDoneAfterLevels: [Int] = []
    public var momentMarks: [String: Int]?
    public var momentOut = 0
    public var players: [AndroidBankPlayer] = []
    public var eliminationOrder: [Int] = []
    public var settlePaid: [Transfer] = []

    public init() {}

    // The files' names in the section, and their keys (never rename one).
    public static let tournamentFile = "tournament_prefs", timerFile = "timer_prefs", bankFile = "bank_prefs"
    /// Android's money keys before cents (v1.1.x): Float dollars, brought up to date once.
    static let legacyMoney = [
        "buy_in": "buy_in_cents", "food_per_player": "food_per_player_cents", "bounty_per_player": "bounty_per_player_cents",
        "rebuy_per_player": "rebuy_per_player_cents", "addon_per_player": "addon_per_player_cents",
    ]

    // MARK: - Reading

    /// The game in a backup's files (file name to its values). Keys it doesn't know are passed over; a
    /// value of the wrong type is as good as missing, as Android's typed getters fall back to the default.
    public static func read(_ files: [String: [String: PrefValue]]) -> AndroidGame {
        let tournament = files[tournamentFile] ?? [:]
        let timer = files[timerFile] ?? [:]
        let bank = files[bankFile] ?? [:]
        var game = AndroidGame()
        func int(_ values: [String: PrefValue], _ key: String) -> Int? { values[key]?.integer.map { Int($0) } }
        func cents(_ key: String, _ fallback: Int64) -> Int64 {
            if let value = tournament[key]?.integer { return max(value, 0) }
            if let legacy = legacyMoney.first(where: { $0.value == key })?.key, let dollars = tournament[legacy]?.float {
                return max(Int64((Double(dollars) * 100).rounded()), 0)
            }
            return fallback
        }
        game.playerCount = int(tournament, "player_count") ?? game.playerCount
        game.buyInCents = cents("buy_in_cents", game.buyInCents)
        game.foodCents = cents("food_per_player_cents", game.foodCents)
        game.bountyCents = cents("bounty_per_player_cents", game.bountyCents)
        game.rebuyCents = cents("rebuy_per_player_cents", game.rebuyCents)
        game.addOnCents = cents("addon_per_player_cents", game.addOnCents)
        game.bountyMode = tournament["bounty_mode"]?.string.flatMap(BountyMode.init(rawValue:)) ?? .standard
        game.rakeBasisPoints = HouseRake.of(int(tournament, "rake_basis_points") ?? 0).basisPoints
        game.rebuyUntilLevel = max(int(tournament, "rebuy_until_level") ?? 0, 0)
        game.lateEntryUntilLevel = max(int(tournament, "late_entry_until_level") ?? 0, 0)
        let weights = tournament["payout_weights"]?.string?.split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }.filter { $0 > 0 }
        game.payoutWeights = weights?.isEmpty == false ? weights : nil
        if let name = tournament["payout_preset"]?.string, let preset = PayoutPreset(rawValue: name),
           let weights = game.payoutWeights, preset.weightsFor(weights.count) == weights {
            game.payoutPreset = preset
        } else {
            game.payoutPreset = game.payoutWeights.flatMap { weights in PayoutPreset.allCases.first { $0.weightsFor(weights.count) == weights } }
        }
        if let unit = tournament["payout_rounding_cents"]?.integer, let rounding = PayoutRounding.allCases.first(where: { $0.unitCents == unit }) {
            game.payoutRounding = rounding
        }
        game.durationMinutes = int(timer, "game_duration_minutes") ?? int(tournament, "game_duration_hours").map { $0 * 60 } ?? game.durationMinutes
        game.roundLengthMinutes = int(tournament, "round_length_minutes") ?? game.roundLengthMinutes
        game.smallestChip = int(tournament, "smallest_chip") ?? game.smallestChip
        game.startingChips = int(tournament, "starting_chips") ?? game.startingChips
        game.breakEveryLevels = int(timer, "break_every_levels") ?? game.breakEveryLevels
        game.breakLengthMinutes = int(timer, "break_length_minutes") ?? game.breakLengthMinutes
        game.breakMessage = timer["break_message"]?.string ?? ""
        game.anteFromLevel = int(timer, "big_blind_ante_from_level") ?? 0
        game.started = timer["has_timer_started"]?.boolean ?? tournament["tournament_locked"]?.boolean ?? false
        game.finished = timer["is_finished"]?.boolean ?? false
        game.elapsedMillis = max(timer["clock_elapsed_ms"]?.integer ?? 0, 0)
        game.roundLengthAtStart = int(timer, "round_length_at_start") ?? game.roundLengthMinutes
        game.smallestChipAtStart = int(timer, "smallest_chip_at_start") ?? game.smallestChip
        game.startingChipsAtStart = int(timer, "starting_chips_at_start") ?? game.startingChips
        game.colorUpDoneAfterLevels = (timer["color_up_done_after_levels"]?.string ?? "").split(separator: ",")
            .compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }.sorted()
        game.momentMarks = timer["big_moments_marked"]?.string.map { saved in
            var marks: [String: Int] = [:]
            for item in saved.split(separator: ",") {
                let parts = item.split(separator: "@", maxSplits: 1)
                if parts.count == 2, !parts[0].trimmingCharacters(in: .whitespaces).isEmpty, let at = Int(parts[1]) { marks[String(parts[0])] = at }
            }
            return marks
        }
        game.momentOut = int(timer, "big_moments_out") ?? 0
        game.readBank(bank)
        return game
    }

    private mutating func readBank(_ bank: [String: PrefValue]) {
        // Every player the file mentions, and every seat
        var ids = Set(1...max(playerCount, 1))
        for key in bank.keys where key.hasPrefix("player_") {
            if let id = key.split(separator: "_").last.flatMap({ Int($0) }), id > 0 { ids.insert(id) }
        }
        func prices(_ pricesKey: String, _ countKey: String, _ id: Int, _ price: Int64) -> [Int64] {
            let count = max(Int(bank["\(countKey)\(id)"]?.integer ?? 0), 0)
            let stored = bank["\(pricesKey)\(id)"]?.string?.split(separator: ",").compactMap { Int64($0.trimmingCharacters(in: .whitespaces)) }.map { max($0, 0) }
            // Purchases recorded before prices were (PP-085): priced once at today's amount
            if let stored, stored.count == count || count == 0 && !stored.isEmpty { return stored }
            return Array(repeating: price, count: count)
        }
        players = ids.sorted().map { id in
            var player = AndroidBankPlayer(id: id, name: bank["player_name_\(id)"]?.string.flatMap { PlayerNames.isPlaceholder($0) ? nil : $0 })
            player.boughtIn = bank["player_buyin_\(id)"]?.boolean ?? false
            player.paidOut = bank["player_payedout_\(id)"]?.boolean ?? false
            player.rebuyPricesCents = prices("player_rebuy_prices_", "player_rebuys_", id, rebuyCents)
            player.addOnPricesCents = prices("player_addon_prices_", "player_addons_", id, addOnCents)
            player.eliminatedBy = bank["player_eliminated_by_\(id)"]?.integer.map { Int($0) }
            player.bountyDrawCents = bank["player_bounty_draw_\(id)"]?.integer.map { max($0, 0) }
            let entry = (bank["player_entry_price_\(id)"]?.string ?? "").split(separator: ",").compactMap { Int64($0.trimmingCharacters(in: .whitespaces)) }
            if entry.count == 3 { player.entryPrice = EntryPrice(buyInCents: max(entry[0], 0), foodCents: max(entry[1], 0), bountyCents: max(entry[2], 0)) }
            player.reEntryOf = bank["player_reentry_of_\(id)"]?.integer.map { Int($0) }.flatMap { (1..<id).contains($0) ? $0 : nil }
            player.outLevel = bank["player_out_level_\(id)"]?.integer.map { Int($0) }.flatMap { $0 > 0 ? $0 : nil }
            return player
        }
        // A seat with nothing recorded and no name beyond the player count is no player at all
        players.removeAll { $0.id > playerCount && $0.entryPrice == nil && $0.name == nil && !$0.boughtIn }
        let known = Set(players.map(\.id))
        var order: [Int] = []
        for id in (bank["elimination_order"]?.string ?? "").split(separator: ",").compactMap({ Int($0.trimmingCharacters(in: .whitespaces)) })
        where known.contains(id) && !order.contains(id) { order.append(id) }
        eliminationOrder = order
        settlePaid = (bank["settle_paid"]?.string ?? "").split(separator: ",").compactMap { item in
            let parts = item.split(separator: ">")
            guard parts.count == 2, let from = Int(parts[0]) else { return nil }
            let rest = parts[1].split(separator: ":")
            guard rest.count == 2, let to = Int(rest[0]), let cents = Int64(rest[1]) else { return nil }
            return Transfer(fromId: from, toId: to, amountCents: cents)
        }
    }

    // MARK: - Writing

    /// The game as Android's three files, with the keys Android reads today.
    public func files() -> [String: [String: PrefValue]] {
        var tournament: [String: PrefValue] = [
            "player_count": .int(Int32(playerCount)),
            "buy_in_cents": .long(buyInCents), "food_per_player_cents": .long(foodCents), "bounty_per_player_cents": .long(bountyCents),
            "rebuy_per_player_cents": .long(rebuyCents), "addon_per_player_cents": .long(addOnCents),
            "bounty_mode": .string(bountyMode.rawValue), "rake_basis_points": .int(Int32(rakeBasisPoints)),
            "rebuy_until_level": .int(Int32(rebuyUntilLevel)), "late_entry_until_level": .int(Int32(lateEntryUntilLevel)),
            "payout_rounding_cents": .long(payoutRounding.unitCents),
            "game_duration_hours": .int(Int32(max(durationMinutes / 60, 1))), "round_length_minutes": .int(Int32(roundLengthMinutes)),
            "smallest_chip": .int(Int32(smallestChip)), "starting_chips": .int(Int32(startingChips)),
            "tournament_locked": .boolean(started),
        ]
        if let weights = payoutWeights { tournament["payout_weights"] = .string(weights.map(String.init).joined(separator: ",")) }
        if let preset = payoutPreset { tournament["payout_preset"] = .string(preset.rawValue) }
        var timer: [String: PrefValue] = [
            "timer_running": .boolean(false), "game_duration_minutes": .int(Int32(durationMinutes)),
            "is_finished": .boolean(finished), "has_timer_started": .boolean(started), "clock_elapsed_ms": .long(elapsedMillis),
            "round_length_at_start": .int(Int32(roundLengthAtStart)), "smallest_chip_at_start": .int(Int32(smallestChipAtStart)),
            "starting_chips_at_start": .int(Int32(startingChipsAtStart)), "break_every_levels": .int(Int32(breakEveryLevels)),
            "break_length_minutes": .int(Int32(breakLengthMinutes)), "break_message": .string(breakMessage),
            "big_blind_ante_from_level": .int(Int32(anteFromLevel)), "big_moments_out": .int(Int32(momentOut)),
        ]
        if !colorUpDoneAfterLevels.isEmpty { timer["color_up_done_after_levels"] = .string(colorUpDoneAfterLevels.sorted().map(String.init).joined(separator: ",")) }
        if let marks = momentMarks { timer["big_moments_marked"] = .string(marks.keys.sorted().map { "\($0)@\(marks[$0]!)" }.joined(separator: ",")) }
        var bank: [String: PrefValue] = [:]
        for player in players {
            let id = player.id
            if let name = player.name { bank["player_name_\(id)"] = .string(name) }
            bank["player_buyin_\(id)"] = .boolean(player.boughtIn)
            if player.paidOut { bank["player_payedout_\(id)"] = .boolean(true) }
            if !player.rebuyPricesCents.isEmpty {
                bank["player_rebuys_\(id)"] = .int(Int32(player.rebuyPricesCents.count))
                bank["player_rebuy_prices_\(id)"] = .string(player.rebuyPricesCents.map(String.init).joined(separator: ","))
            }
            if !player.addOnPricesCents.isEmpty {
                bank["player_addons_\(id)"] = .int(Int32(player.addOnPricesCents.count))
                bank["player_addon_prices_\(id)"] = .string(player.addOnPricesCents.map(String.init).joined(separator: ","))
            }
            if let by = player.eliminatedBy { bank["player_eliminated_by_\(id)"] = .int(Int32(by)) }
            if eliminationOrder.contains(id) { bank["player_out_\(id)"] = .boolean(true) }
            if let draw = player.bountyDrawCents { bank["player_bounty_draw_\(id)"] = .long(draw) }
            if let price = player.entryPrice { bank["player_entry_price_\(id)"] = .string("\(price.buyInCents),\(price.foodCents),\(price.bountyCents)") }
            if let first = player.reEntryOf { bank["player_reentry_of_\(id)"] = .int(Int32(first)) }
            if let level = player.outLevel { bank["player_out_level_\(id)"] = .int(Int32(level)) }
        }
        if !eliminationOrder.isEmpty { bank["elimination_order"] = .string(eliminationOrder.map(String.init).joined(separator: ",")) }
        if !settlePaid.isEmpty { bank["settle_paid"] = .string(settlePaid.map { "\($0.fromId)>\($0.toId):\($0.amountCents)" }.joined(separator: ",")) }
        return [Self.tournamentFile: tournament, Self.timerFile: timer, Self.bankFile: bank]
    }
}
