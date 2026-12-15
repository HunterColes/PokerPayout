import PokerPayoutKit

/// The app's saved state as the Kit's `CurrentSetup` reads and writes it, so presets and starters load
/// with Android's rules (nothing loads once the clock has started, purchases and drawn envelopes keep
/// their amounts).
@MainActor
final class AppSetupStore: @MainActor SetupStore {
    private let app: AppStore

    init(app: AppStore) { self.app = app }

    var clockStarted: Bool { app.setup.clockStarted }
    var playerCount: Int { app.setup.playerCount }
    var money: MoneySettings {
        get { app.setup.money }
        set { app.setup.money = newValue }
    }
    var rebuyUntilLevel: Int {
        get { app.setup.rebuyUntilLevel }
        set { app.setup.rebuyUntilLevel = newValue }
    }
    var lateEntryUntilLevel: Int {
        get { app.setup.lateEntryUntilLevel }
        set { app.setup.lateEntryUntilLevel = newValue }
    }
    var payoutSettings: PayoutSettings {
        get { app.setup.payoutSettings }
        set { app.setup.payoutSettings = newValue }
    }
    /// Android keeps whole hours apart from the minutes; here the minutes are the one saved value.
    var gameDurationHours: Int {
        get { app.setup.gameDurationMinutes / 60 }
        set { _ = newValue }
    }
    var gameDurationMinutes: Int {
        get { app.setup.gameDurationMinutes }
        set { app.setup.gameDurationMinutes = newValue }
    }
    var roundLengthMinutes: Int {
        get { app.setup.roundLengthMinutes }
        set { app.setup.roundLengthMinutes = newValue }
    }
    var smallestChip: Int {
        get { app.setup.smallestChip }
        set { app.setup.smallestChip = newValue }
    }
    var startingChips: Int {
        get { app.setup.startingChips }
        set { app.setup.startingChips = newValue }
    }
    var breakEveryLevels: Int {
        get { app.setup.breakEveryLevels }
        set { app.setup.breakEveryLevels = newValue }
    }
    var breakLengthMinutes: Int {
        get { app.setup.breakLengthMinutes }
        set { app.setup.breakLengthMinutes = newValue }
    }
    var breakMessage: String {
        get { app.setup.breakMessage }
        set { app.setup.breakMessage = newValue }
    }
    var bigBlindAnteFromLevel: Int {
        get { app.setup.anteFromLevel }
        set { app.setup.anteFromLevel = newValue }
    }
    /// The blinds frozen at the first start.
    var roundLengthAtStart: Int { app.setup.roundLengthAtStart }
    var smallestChipAtStart: Int { app.setup.smallestChipAtStart }
    var startingChipsAtStart: Int { app.setup.startingChipsAtStart }
    /// The chip set in Tools: a preset can hold one, and loading it replaces yours.
    var chipSet: ChipSetSettings {
        get { app.chipSet }
        set { app.chipSet = newValue }
    }
    var totalRebuyCount: Int { app.bank.entries.reduce(0) { $0 + $1.rebuyPricesCents.count } }
    var totalAddOnCount: Int { app.bank.entries.reduce(0) { $0 + $1.addOnPricesCents.count } }

    func hasBountyDraws(players: Int) -> Bool {
        app.bank.entries.contains { $0.bountyDrawCents != nil }
    }

    /// The screens read the store directly, so there is nothing to tell them.
    func setupReplaced() {}
}
