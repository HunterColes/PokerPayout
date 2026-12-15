// Ports core/domain/model/PayoutStructure.kt.

/// What the prize pool is rounded to. Every place below 1st gets a multiple of the unit, and 1st gets
/// whatever is left, so the table always adds up to the pool to the cent. `unitCents` is what is saved:
/// 1, 5 or 10 of the currency; in yen the steps are ¥100, ¥500 and ¥1,000. The raw values are the
/// Android names, which are saved data: never rename one.
public enum PayoutRounding: String, CaseIterable, Sendable {
    case oneDollar = "ONE_DOLLAR", fiveDollars = "FIVE_DOLLARS", tenDollars = "TEN_DOLLARS"

    public var unitCents: Int64 {
        switch self {
        case .oneDollar: 100
        case .fiveDollars: 500
        case .tenDollars: 1_000
        }
    }

    /// The unit in `currency`, in cents: `unitCents`, times 100 in yen.
    public func unitCentsIn(_ currency: AppCurrency = MoneyFormat.current) -> Int64 { unitCents * currency.roundingScale }

    /// "$1", "5 €", "¥500": the unit in the host's currency.
    public var label: String { FormatUtils.formatMoney(unitCentsIn()) }

    public static let `default`: PayoutRounding = .oneDollar

    public static func fromUnitCents(_ unitCents: Int64) -> PayoutRounding {
        allCases.first { $0.unitCents == unitCents } ?? .default
    }
}

/// How many places to pay.
public enum PayoutPlaces {
    /// The longest table the presets and the editor offer (the 9 default weights).
    public static let max = TournamentConstants.defaultPayoutWeights.count

    private static let playersPerPaidPlace = 3
    /// From this many players, at least two places are paid.
    private static let twoPlacesFrom = 5

    /// About a third of the field, and from 5 players at least two places: 4 -> 1, 5 -> 2, 9 -> 3, 30 -> 9.
    public static func recommended(_ playerCount: Int) -> Int {
        let third = playerCount / playersPerPaidPlace
        let atLeast = playerCount >= twoPlacesFrom ? 2 : 1
        return Swift.max(third, atLeast).clamped(1, max)
    }

    /// Never more places than players, so no money goes to a place nobody can finish in.
    public static func maxFor(_ playerCount: Int) -> Int { playerCount.clamped(1, max) }
}

/// One-tap payout structures: a table of relative weights per number of places paid, 1 to
/// `PayoutPlaces.max`, strictly decreasing and summing to 100 where possible. The raw values are the
/// Android names (saved data).
public enum PayoutPreset: String, CaseIterable, Sendable {
    case topHeavy = "TOP_HEAVY", standard = "STANDARD", flat = "FLAT"

    public var label: String {
        switch self {
        case .topHeavy: "Top-heavy"
        case .standard: "Standard"
        case .flat: "Flat"
        }
    }

    /// Weights for paying `places` places (clamped to 1...`PayoutPlaces.max`).
    public func weightsFor(_ places: Int) -> [Int] { table[places.clamped(1, PayoutPlaces.max) - 1] }

    private var table: [[Int]] {
        switch self {
        case .standard: standardTable
        case .topHeavy: topHeavyTable
        case .flat: flatTable
        }
    }

    public static let `default`: PayoutPreset = .standard

    /// The preset these weights came from, or nil for hand-edited weights.
    public static func matching(_ weights: [Int]) -> PayoutPreset? {
        allCases.first { (1...PayoutPlaces.max).contains(weights.count) && $0.weightsFor(weights.count) == weights }
    }
}

private let standardTable: [[Int]] = (1...TournamentConstants.defaultPayoutWeights.count).map {
    Array(TournamentConstants.defaultPayoutWeights.prefix($0))
}

private let topHeavyTable: [[Int]] = [
    [100],
    [70, 30],
    [60, 30, 10],
    [55, 25, 13, 7],
    [50, 24, 13, 8, 5],
    [47, 23, 13, 8, 5, 4],
    [45, 22, 12, 8, 6, 4, 3],
    [44, 21, 12, 8, 6, 4, 3, 2],
    [43, 21, 12, 8, 6, 4, 3, 2, 1],
]

private let flatTable: [[Int]] = [
    [100],
    [60, 40],
    [45, 32, 23],
    [36, 27, 21, 16],
    [30, 24, 19, 15, 12],
    [26, 21, 17, 14, 12, 10],
    [23, 19, 16, 13, 11, 10, 8],
    [21, 17, 15, 12, 11, 9, 8, 7],
    [19, 16, 14, 12, 10, 9, 8, 7, 5],
]

/// A payout structure as the user picks it: weights, the preset they came from (if any), rounding.
public struct PayoutSettings: Equatable, Sendable {
    public var weights: [Int]
    public var preset: PayoutPreset?
    public var rounding: PayoutRounding

    public init(weights: [Int], preset: PayoutPreset?, rounding: PayoutRounding) {
        self.weights = weights
        self.preset = preset
        self.rounding = rounding
    }

    /// The same structure paying `places` places (clamped to 1...`PayoutPlaces.max`): a preset's own
    /// table, or hand-edited weights cut short or extended. Extended weights keep falling, so the result
    /// is always a valid structure.
    public func withPlaces(_ places: Int) -> PayoutSettings {
        let target = places.clamped(1, PayoutPlaces.max)
        var copy = self
        if let preset {
            copy.weights = preset.weightsFor(target)
        } else if target <= weights.count {
            copy.weights = Array(weights.prefix(target))
        } else {
            copy.weights = Self.extended(weights.isEmpty ? PayoutPreset.default.weightsFor(1) : weights, target)
        }
        return copy
    }

    private static let weightScaleStep = 10

    private static func extended(_ start: [Int], _ target: Int) -> [Int] {
        // Room below the last weight for every new place: scale up (shares unchanged) if needed.
        let room = target - start.count
        let last = start[start.count - 1]
        let scale = last > room ? 1 : (room / last + 1) * weightScaleStep
        var result = start.map { $0 * scale }
        let defaults = TournamentConstants.defaultPayoutWeights
        while result.count < target {
            let suggested = (result.count < defaults.count ? defaults[result.count] : 1) * scale
            result.append(Swift.max(Swift.min(suggested, result[result.count - 1] - 1), 1))
        }
        return result
    }
}

/// One row of the payout table.
public struct PayoutPlace: Equatable, Sendable {
    public var place: Int
    public var amountCents: Int64
    public var weight: Int
    /// This place's share of the weights, in percent (the structure, before rounding).
    public var sharePercent: Double

    public init(place: Int, amountCents: Int64, weight: Int, sharePercent: Double) {
        self.place = place
        self.amountCents = amountCents
        self.weight = weight
        self.sharePercent = sharePercent
    }

    public var ordinal: String { ordinalOf(place) }
}

/// The payout table for one prize pool. `places` always add up to `prizePoolCents` exactly: the pool
/// after the house rake (`rakeCents`), so the places plus the rake add up to the money taken in.
public struct PayoutTable: Equatable, Sendable {
    public var prizePoolCents: Int64
    public var places: [PayoutPlace]
    public var rounding: PayoutRounding
    /// What the house kept off the money taken in before the places were paid; 0 without a rake.
    public var rakeCents: Int64

    public init(prizePoolCents: Int64, places: [PayoutPlace], rounding: PayoutRounding, rakeCents: Int64 = 0) {
        self.prizePoolCents = prizePoolCents
        self.places = places
        self.rounding = rounding
        self.rakeCents = rakeCents
    }

    public var totalCents: Int64 { places.reduce(0) { $0 + $1.amountCents } }

    /// The buy-ins, rebuys and add-ons the table was paid from: the prize pool plus the rake.
    public var takenInCents: Int64 { prizePoolCents + rakeCents }

    /// What `place` pays; 0 for a place outside the table.
    public func amountFor(_ place: Int) -> Int64 { places.indices.contains(place - 1) ? places[place - 1].amountCents : 0 }

    public static let empty = PayoutTable(prizePoolCents: 0, places: [], rounding: .default)
}

/// 1 -> "1st", 2 -> "2nd", 11 -> "11th", 23 -> "23rd".
public func ordinalOf(_ place: Int) -> String {
    let suffixes = ["th", "st", "nd", "rd"]
    let lastTwo = place % 100
    let last = place % 10
    let suffix = (11...13).contains(lastTwo) ? "th" : (suffixes.indices.contains(last) ? suffixes[last] : "th")
    return "\(place)\(suffix)"
}

extension Comparable {
    /// Kotlin's `coerceIn`: the value held between `low` and `high`.
    func clamped(_ low: Self, _ high: Self) -> Self { Swift.min(Swift.max(self, low), high) }
}
