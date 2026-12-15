// Ports core/domain/model/Pools.kt (MoneySettings, PoolBreakdown) and EntryPrice from Settlement.kt.

/// What one entry paid: buy-in, food and bounty, in cents.
public struct EntryPrice: Equatable, Sendable {
    public var buyInCents: Int64
    public var foodCents: Int64
    public var bountyCents: Int64

    public init(buyInCents: Int64, foodCents: Int64, bountyCents: Int64) {
        self.buyInCents = buyInCents
        self.foodCents = foodCents
        self.bountyCents = bountyCents
    }

    public var totalCents: Int64 { buyInCents + foodCents + bountyCents }

    /// An entry at `money`'s amounts now.
    public static func of(_ money: MoneySettings) -> EntryPrice {
        EntryPrice(buyInCents: money.buyInCents, foodCents: money.foodCents, bountyCents: money.bountyCents)
    }
}

/// What each player pays, in cents, how the bounties pay out, and the house rake on the prize pool.
public struct MoneySettings: Equatable, Sendable {
    public var buyInCents: Int64
    public var foodCents: Int64
    public var bountyCents: Int64
    public var rebuyCents: Int64
    public var addOnCents: Int64
    public var bountyMode: BountyMode
    public var rake: HouseRake

    public init(
        buyInCents: Int64, foodCents: Int64, bountyCents: Int64, rebuyCents: Int64, addOnCents: Int64,
        bountyMode: BountyMode = .standard, rake: HouseRake = .none
    ) {
        self.buyInCents = buyInCents
        self.foodCents = foodCents
        self.bountyCents = bountyCents
        self.rebuyCents = rebuyCents
        self.addOnCents = addOnCents
        self.bountyMode = bountyMode
        self.rake = rake
    }

    /// What every player pays to sit down: buy-in, food and bounty. Rebuys and add-ons come on top.
    public var entryCents: Int64 { buyInCents + foodCents + bountyCents }

    public static let `default` = MoneySettings(
        buyInCents: TournamentDefaults.buyInCents,
        foodCents: TournamentDefaults.foodPerPlayerCents,
        bountyCents: TournamentDefaults.bountyPerPlayerCents,
        rebuyCents: TournamentDefaults.rebuyPerPlayerCents,
        addOnCents: TournamentDefaults.addOnPerPlayerCents
    )
}

/// Where the money in the box comes from, in cents, and the house's cut of it. The rake is worked out
/// here, once, so every screen shows the same one: `prizeInCents` = `prizePoolCents` + `rakeCents`, and
/// `totalCents` = the prize pool + the rake + the bounties + the food.
public struct PoolBreakdown: Equatable, Sendable {
    public var buyInCents: Int64
    public var foodCents: Int64
    public var bountyCents: Int64
    public var rebuyCents: Int64
    public var addOnCents: Int64
    /// The house rake, off `prizeInCents`; 0 without one.
    public var rakeCents: Int64
    /// The rate `rakeCents` was worked out at.
    public var rake: HouseRake

    public init(
        buyInCents: Int64, foodCents: Int64, bountyCents: Int64, rebuyCents: Int64, addOnCents: Int64,
        rakeCents: Int64 = 0, rake: HouseRake = .none
    ) {
        self.buyInCents = buyInCents
        self.foodCents = foodCents
        self.bountyCents = bountyCents
        self.rebuyCents = rebuyCents
        self.addOnCents = addOnCents
        self.rakeCents = rakeCents
        self.rake = rake
    }

    /// Taken in for prizes: the buy-ins, rebuys and add-ons, before the house rake.
    public var prizeInCents: Int64 { buyInCents + rebuyCents + addOnCents }
    /// Paid out by place: the buy-ins, rebuys and add-ons, less the house rake.
    public var prizePoolCents: Int64 { prizeInCents - rakeCents }
    /// Paid out by knockout: one bounty per player. Never raked.
    public var bountyPoolCents: Int64 { bountyCents }
    /// Everything the bank pays back out (the food is spent and the rake is the house's).
    public var payableCents: Int64 { prizePoolCents + bountyPoolCents }
    /// Everything taken in: the prize pool, the rake, the bounties and the food.
    public var totalCents: Int64 { prizeInCents + foodCents + bountyCents }

    /// This pool with `rake` taken off its prize money, in `currency` (whole yen have no cents).
    public func withRake(_ rake: HouseRake, currency: AppCurrency = MoneyFormat.current) -> PoolBreakdown {
        var copy = self
        copy.rakeCents = rake.centsOf(prizeInCents, currency: currency)
        copy.rake = rake
        return copy
    }

    public static let empty = PoolBreakdown(buyInCents: 0, foodCents: 0, bountyCents: 0, rebuyCents: 0, addOnCents: 0)

    /// The pool with the rebuys and add-ons the Bank recorded, at the prices they were bought at
    /// (`rebuyCents` and `addOnCents` are totals). `playerCount` counts entries: `recordedEntries` are
    /// the late entries and re-entries among them, at the prices they paid; the others pay today's.
    public static func withRecordedPurchases(
        money: MoneySettings, playerCount: Int, rebuyCents: Int64, addOnCents: Int64,
        recordedEntries: [EntryPrice] = []
    ) -> PoolBreakdown {
        let players = max(playerCount, 0)
        let recorded = recordedEntries.prefix(players)
        let atToday = Int64(players - recorded.count)
        return PoolBreakdown(
            buyInCents: atToday * money.buyInCents + recorded.reduce(0) { $0 + max($1.buyInCents, 0) },
            foodCents: atToday * money.foodCents + recorded.reduce(0) { $0 + max($1.foodCents, 0) },
            bountyCents: atToday * money.bountyCents + recorded.reduce(0) { $0 + max($1.bountyCents, 0) },
            rebuyCents: max(rebuyCents, 0),
            addOnCents: max(addOnCents, 0)
        ).withRake(money.rake)
    }

    /// The pool with `rebuyCount` rebuys and `addOnCount` add-ons, all at today's prices, raked as `money` says.
    public static func of(
        money: MoneySettings, playerCount: Int, rebuyCount: Int, addOnCount: Int,
        currency: AppCurrency = MoneyFormat.current
    ) -> PoolBreakdown {
        let players = Int64(max(playerCount, 0))
        return PoolBreakdown(
            buyInCents: players * money.buyInCents,
            foodCents: players * money.foodCents,
            bountyCents: players * money.bountyCents,
            rebuyCents: Int64(max(rebuyCount, 0)) * money.rebuyCents,
            addOnCents: Int64(max(addOnCount, 0)) * money.addOnCents
        ).withRake(money.rake, currency: currency)
    }
}
