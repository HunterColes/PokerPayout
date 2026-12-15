// Ports core/domain/model/HouseRake.kt.
import Foundation

/// The house rake: the share of the prize pool the host keeps, 0% to 25% in steps of 0.5%, saved in
/// basis points. It comes off the prize pool only (buy-ins, rebuys, add-ons), never bounties or food.
/// `centsOf` rounds down to the cent (whole yen in a currency without cents), so the house never takes
/// more than its percentage, and the payouts plus the rake add up to the money taken in, to the cent.
public struct HouseRake: Hashable, Sendable, CustomStringConvertible {
    public let basisPoints: Int

    private init(_ basisPoints: Int) { self.basisPoints = basisPoints }

    /// No rake: everything taken in for prizes is paid out.
    public var isNone: Bool { basisPoints == 0 }

    /// "5%", "2.5%", "0%".
    public var label: String { FormatUtils.formatPercent(Double(basisPoints) / Double(Self.basisPointsPerPercent)) }

    public var description: String { label }

    /// The rake on `prizeInCents`, in cents: `basisPoints` of it, rounded down to the cent, or to the
    /// whole yen in currencies without cents. Exact for any pool.
    public func centsOf(_ prizeInCents: Int64, currency: AppCurrency = MoneyFormat.current) -> Int64 {
        if basisPoints == 0 || prizeInCents <= 0 { return 0 }
        // prizeIn * bp / 10,000 rounded down, without overflowing for any pool
        let bp = Int64(basisPoints)
        let whole = prizeInCents / Self.basisPointsPerWhole * bp
        let part = prizeInCents % Self.basisPointsPerWhole * bp / Self.basisPointsPerWhole
        let coin: Int64 = currency.hasCents ? 1 : Money.centsPerDollar
        return (whole + part) / coin * coin
    }

    /// What the setup's field shows: "0", "5", "2.5" (or "2,5" with a decimal comma).
    public func fieldText(decimalSeparator: Character = ".") -> String {
        let whole = basisPoints / Self.basisPointsPerPercent
        let half = basisPoints % Self.basisPointsPerPercent
        return half == 0 ? "\(whole)" : "\(whole)\(decimalSeparator)\(half / Self.halfPercentDigit)"
    }

    /// 25%: the most the setup takes.
    public static let maxBasisPoints = 2_500
    /// 0.5%: the setup's step.
    public static let stepBasisPoints = 50

    private static let basisPointsPerPercent = 100
    private static let basisPointsPerWhole: Int64 = 10_000
    private static let halfPercentDigit = 10
    private static let maxWholeDigits = 3
    private static let maxFractionDigits = 2

    public static let none = HouseRake(0)

    /// `basisPoints` on the setup's scale: below 0 is none, above 25% is 25%, and anything between
    /// steps goes to the nearest 0.5% (halves up).
    public static func of(_ basisPoints: Int) -> HouseRake {
        let clamped = basisPoints.clamped(0, maxBasisPoints)
        let snapped = (clamped + stepBasisPoints / 2) / stepBasisPoints * stepBasisPoints
        return HouseRake(min(snapped, maxBasisPoints))
    }

    /// A percentage as typed: "5", "2.5", "2,5", "5%", or nothing (0%). Nil when it isn't a number.
    public static func parse(_ text: String) -> HouseRake? {
        var typed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if typed.hasSuffix("%") { typed.removeLast() }
        typed = typed.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        if typed.isEmpty { return HouseRake.none }
        guard isTypable(typed), typed.contains(where: \.isNumber),
              var value = Decimal(string: typed, locale: Locale(identifier: "en_US_POSIX")) else { return nil }
        value *= 100
        var rounded = Decimal()
        NSDecimalRound(&rounded, &value, 0, .plain)
        return of(NSDecimalNumber(decimal: rounded).intValue)
    }

    /// True when `text` could be on its way to a percentage ("", "2", "2.", "2,5"): up to three digits,
    /// then a decimal mark and up to two more.
    public static func isTypable(_ text: String) -> Bool {
        let normalized = text.replacingOccurrences(of: ",", with: ".")
        let parts = normalized.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        let whole = parts.first.map(String.init) ?? ""
        let fraction = parts.count > 1 ? String(parts[1]) : ""
        let isAsciiDigit: (Character) -> Bool = { ("0"..."9").contains($0) }
        return normalized.filter { $0 == "." }.count <= 1 && (whole + fraction).allSatisfy(isAsciiDigit) &&
            whole.count <= maxWholeDigits && fraction.count <= maxFractionDigits
    }
}
