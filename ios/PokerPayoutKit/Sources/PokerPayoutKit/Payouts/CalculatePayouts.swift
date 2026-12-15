// Ports core/domain/usecase/CalculatePayoutsUseCase.kt.

/// The one payout calculation, used by both the Tournament and the Bank tab.
///
/// 1. Pay `min(weights, players)` places, never more places than there are players.
/// 2. Each place below 1st gets its weighted share of the pool rounded to the nearest unit
///    (`PayoutRounding.unitCentsIn` the currency, halves up): $1, $5 or $10, or ¥100, ¥500, ¥1,000.
/// 3. 1st gets everything that is left, so the amounts add up to the prize pool exactly.
/// 4. If rounding up the lower places would leave 1st with less than 2nd, every lower place is rounded
///    down instead.
/// 5. A place that would round to nothing isn't paid: the last places that would get $0 are dropped and
///    the table is worked out again for fewer places.
///
/// Example: pool $230, weights 50/30/20, $5 units. 2nd: 69.00 -> 70, 3rd: 46.00 -> 45, 1st: 115.
///
/// The house rake comes off first: given a `PoolBreakdown`, the table pays the money taken in for
/// prizes less the rake, and carries the rake, so the places plus the rake add up to what was taken in.
public struct CalculatePayouts: Sendable {
    public init() {}

    /// What the places of `pool` pay: the buy-ins, rebuys and add-ons less the house rake, with the
    /// rake on the table.
    public func callAsFunction(
        pool: PoolBreakdown, weights: [Int], playerCount: Int,
        rounding: PayoutRounding = .default, currency: AppCurrency = MoneyFormat.current
    ) -> PayoutTable {
        let rake = pool.rakeCents.clamped(0, max(pool.prizeInCents, 0))
        var table = self(
            prizePoolCents: pool.prizeInCents - rake, weights: weights, playerCount: playerCount,
            rounding: rounding, currency: currency
        )
        table.rakeCents = rake
        return table
    }

    /// What the places of a prize pool of `prizePoolCents` pay, the house rake already off it (or none).
    public func callAsFunction(
        prizePoolCents: Int64, weights: [Int], playerCount: Int,
        rounding: PayoutRounding = .default, currency: AppCurrency = MoneyFormat.current
    ) -> PayoutTable {
        let pool = max(prizePoolCents, 0)
        var paying = Array(weights.filter { $0 > 0 }.prefix(PayoutPlaces.maxFor(playerCount)))
        if paying.isEmpty || playerCount < 1 {
            return PayoutTable(prizePoolCents: pool, places: [], rounding: rounding)
        }
        let unit = rounding.unitCentsIn(currency)
        var table = Self.table(pool, paying, rounding, unit)
        while pool > 0, table.places.count > 1, table.places[table.places.count - 1].amountCents == 0 {
            paying.removeLast()
            table = Self.table(pool, paying, rounding, unit)
        }
        return table
    }

    /// The most places, up to `PayoutPlaces.maxFor(playerCount)`, that each pay something with
    /// `settings` and this pool (rule 5): where the Payouts tab's stepper stops. At least 1.
    public func payablePlaces(prizePoolCents: Int64, settings: PayoutSettings, playerCount: Int) -> Int {
        stride(from: PayoutPlaces.maxFor(playerCount), through: 1, by: -1).first { count in
            self(
                prizePoolCents: prizePoolCents, weights: settings.withPlaces(count).weights,
                playerCount: playerCount, rounding: settings.rounding
            ).places.count == count
        } ?? 1
    }

    private static func table(_ pool: Int64, _ paying: [Int], _ rounding: PayoutRounding, _ unit: Int64) -> PayoutTable {
        let totalWeight = paying.reduce(Int64(0)) { $0 + Int64($1) }
        let lowerPlaces = roundLowerPlaces(pool, paying, totalWeight, unit)
        let amounts = [pool - lowerPlaces.reduce(0, +)] + lowerPlaces
        let places = paying.enumerated().map { index, weight in
            PayoutPlace(
                place: index + 1,
                amountCents: amounts[index],
                weight: weight,
                sharePercent: Double(weight) * 100.0 / Double(totalWeight)
            )
        }
        return PayoutTable(prizePoolCents: pool, places: places, rounding: rounding)
    }

    private static func roundLowerPlaces(_ pool: Int64, _ weights: [Int], _ totalWeight: Int64, _ unit: Int64) -> [Int64] {
        let lowerWeights = weights.dropFirst()
        let nearest = lowerWeights.map { roundToUnit(pool &* Int64($0), totalWeight, unit, halfUp: true) }
        let firstPlaceLeft = pool - nearest.reduce(0, +)
        if nearest.allSatisfy({ $0 <= firstPlaceLeft }) { return nearest }
        return lowerWeights.map { roundToUnit(pool &* Int64($0), totalWeight, unit, halfUp: false) }
    }

    /// `numerator / denominator` cents, rounded to a whole number of `unit`s, in exact integer maths.
    /// Wrapping arithmetic, as Kotlin's `Long` does, for pools no game reaches.
    private static func roundToUnit(_ numerator: Int64, _ denominator: Int64, _ unit: Int64, halfUp: Bool) -> Int64 {
        let step = denominator &* unit
        let units = halfUp ? (2 &* numerator &+ step) / (2 &* step) : numerator / step
        return units &* unit
    }
}
