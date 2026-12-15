#if DEBUG
import Foundation
import PokerPayoutKit

/// A night to look at the screens with before the Bank tab can record one: launch with `-demo setup`,
/// `-demo payouts`, `-demo endgame` (three left, the clock running), `-demo mystery` ($5 mystery bounties), `-demo history` (finished, all paid, with saved nights)
/// (Xcode's scheme arguments, or `simctl launch … -demo payouts`). It replaces the saved state, so it is
/// only in debug builds. The night matches Android's S6 golden screenshots: 9 players at $40, one $40
/// rebuy and five $10 add-ons ($450), Standard over 3 places rounded to $5, and with `-demo finished`,
/// Dana, Marcus and Priya in the top three.
@MainActor
enum DemoNight {
    static func seedIfAsked(_ store: AppStore) {
        guard let demo = UserDefaults.standard.string(forKey: "demo") else { return }
        var setup = TournamentSetup()
        setup.playerCount = 9
        setup.money = MoneySettings(buyInCents: 4_000, foodCents: 500, bountyCents: 500, rebuyCents: 4_000, addOnCents: 1_000)
        setup.payoutSettings = PayoutSettings(weights: PayoutPreset.standard.weightsFor(3), preset: .standard, rounding: .fiveDollars)
        setup.smallestChip = 25
        setup.breakEveryLevels = 4
        if demo == "setup" {
            // Android's S1 setup: $40 buy-in, $5 bounty and $5 food, 9 players, nothing recorded yet
            store.setup = setup
            store.bank = BankRecord()
            return
        }
        // Android's S6 night has no bounty or food in the pool shown; keep the screenshot's numbers
        setup.bountyCents = demo == "mystery" ? 500 : 0
        if demo == "mystery" { setup.bountyMode = BountyMode.mystery.rawValue }
        setup.foodCents = 0
        var bank = BankRecord()
        let names = ["Dana", "Marcus", "Priya", "Theo", "Sam", "Jo", "Alex", "Riley", "Kim"]
        bank.entries = names.enumerated().map { index, name in
            var entry = BankEntry(id: index + 1, name: name, boughtIn: true)
            if index == 3 { entry.rebuyPricesCents = [4_000] }
            if index < 5 { entry.addOnPricesCents = [1_000] }
            return entry
        }
        if demo == "finished" || demo == "history" {
            // Out in order: Kim, Riley, … Marcus; Dana wins
            bank.eliminationOrder = [9, 8, 7, 6, 5, 4, 3, 2]
            for id in 2...9 { bank.entries[id - 1].eliminatedBy = 1 }
        }
        if demo == "endgame" {
            // Six out, Dana, Marcus and Priya left, the clock running in level 6 with late entry open
            bank.eliminationOrder = [9, 8, 7, 6, 5, 4]
            for id in 4...9 { bank.entries[id - 1].eliminatedBy = 1 }
            setup.lateEntryUntilLevel = 0
            setup.clockStarted = true
            setup.roundLengthAtStart = setup.roundLengthMinutes
            setup.smallestChipAtStart = setup.smallestChip
            setup.startingChipsAtStart = setup.startingChips
            // `-demoSecondsLeft 45` starts level 6 that close to its end, to watch a change come
            let left = UserDefaults.standard.integer(forKey: "demoSecondsLeft")
            // Level 6 starts after five 20-min levels and the 10-min break, and ends 20 min later
            let levelSix = 5 * 20 * 60 + 70 * 60 / 7
            let played = left > 0 ? levelSix + 20 * 60 - left : levelSix
            setup.clockAnchor = .runningFrom(Int64(played) * 1_000, SystemTimeSource())
        }
        if demo == "history" {
            // Everyone paid, so the night can be saved; and History's sample nights (Android's HistoryFixtures)
            for index in bank.entries.indices { bank.entries[index].paidOut = true }
            store.nights = Self.sampleNights
            store.merges = .none
        }
        store.setup = setup
        store.bank = bank
    }

    private static func player(_ name: String, _ place: Int, prize: Int64 = 0) -> NightPlayer {
        NightPlayer(name: name, place: place, entryCents: 5_000, rebuys: 0, rebuyCents: 0, addOns: 0, addOnCents: 0, prizeCents: prize, knockouts: 0, bountyCents: 0)
    }

    /// Android's HistoryFixtures nights, and the night Dana R. won (HistoryViewModelTest), latest first.
    static let sampleNights: [SavedNight] = [
        SavedNight(id: 4, date: CalendarDay("2026-10-09")!, structureName: nil, prizePoolCents: 10_000, players: [
            NightPlayer(name: "Dana R.", place: 1, entryCents: 5_000, rebuys: 0, rebuyCents: 0, addOns: 0, addOnCents: 0, prizeCents: 10_000, knockouts: 1, bountyCents: 0),
            player("Marcus", 2),
        ]),
        SavedNight(id: 3, date: CalendarDay("2026-10-02")!, structureName: "Friday", prizePoolCents: 30_000, players: [
            NightPlayer(name: "Dana", place: 1, entryCents: 5_000, rebuys: 1, rebuyCents: 4_000, addOns: 1, addOnCents: 1_000, prizeCents: 18_000, knockouts: 4, bountyCents: 2_500),
            NightPlayer(name: "Marcus", place: 2, entryCents: 5_000, rebuys: 0, rebuyCents: 0, addOns: 1, addOnCents: 1_000, prizeCents: 12_000, knockouts: 1, bountyCents: 500),
            player("Priya", 3), player("Theo", 4), player("Jo", 5), player("Sam", 6),
        ]),
        SavedNight(id: 2, date: CalendarDay("2026-09-12")!, structureName: nil, prizePoolCents: 20_000, players: [
            player("Marcus", 1, prize: 14_000), player("Priya", 2, prize: 6_000), player("Dana", 3), player("Theo", 4), player("Alex", 5),
        ]),
        SavedNight(id: 1, date: CalendarDay("2025-12-19")!, structureName: "Holiday deep stack", prizePoolCents: 20_000, players: [
            player("Priya", 1, prize: 14_000), player("Dana", 2, prize: 6_000), player("Sam", 3), player("Jo", 4), player("Marcus", 5),
        ]),
    ]
}
#endif
