// Ports core/utils/Money.kt (Money and MoneyInput).
import Foundation

/// Money is a whole number of cents in an `Int64`. That is exact for any amount a home game sees, and
/// sums can't drift the way `Double` sums do. Dollars appear only at the edges: legacy data, tests and
/// display. "Cents" are a hundredth of whatever currency the host shows (`AppCurrency`); the currency
/// changes how amounts look, never what is saved.
public enum Money {
    public static let centsPerDollar: Int64 = 100

    /// The nearest cent to `dollars`, half up (away from zero): 12.345 -> 1235. Non-finite input gives 0.
    /// Like Kotlin's `BigDecimal.valueOf`, it reads the shortest decimal that names the Double.
    public static func centsOf(_ dollars: Double) -> Int64 {
        guard dollars.isFinite, var value = Decimal(string: "\(dollars)", locale: Locale(identifier: "en_US_POSIX")) else {
            return 0
        }
        value *= 100
        var rounded = Decimal()
        NSDecimalRound(&rounded, &value, 0, .plain)
        return NSDecimalNumber(decimal: rounded).int64Value
    }

    /// The nearest cent to a `Float` that v1.1.x stored, from the Float's exact binary value, half up.
    /// Every amount below $131,072 converts back exactly (12.5 -> 1250, 0.1 -> 10, 123456.78 -> 12345678).
    public static func centsOfLegacyFloat(_ value: Float) -> Int64 {
        guard value.isFinite, value != 0 else { return 0 }
        let isNormal = value.exponentBitPattern != 0
        let significand = Int64(value.significandBitPattern) | (isNormal ? (1 << 23) : 0)
        let exponent = (isNormal ? Int(value.exponentBitPattern) - 127 : -126) - 23
        let hundredFold = significand * 100 // < 2^31
        let magnitude: Int64
        if exponent >= 0 {
            let shifted = exponent >= 32 ? nil : Optional(hundredFold << Int64(exponent))
            magnitude = shifted ?? Int64.max
        } else {
            let shift = -exponent
            magnitude = shift >= 40 ? 0 : (hundredFold + (Int64(1) << Int64(shift - 1))) >> Int64(shift)
        }
        return value.sign == .minus ? -magnitude : magnitude
    }
}

/// The text of a money input field.
///
/// Parsing doesn't depend on the device locale: both '.' and ',' are decimal separators, because a
/// comma-decimal keyboard offers only ',' and a US one only '.'. Grouping separators, signs and more
/// than two decimals are rejected while typing. The field shows amounts with the locale's decimal
/// separator ("12,50" in Germany). In a currency without cents (the yen) the field takes whole numbers
/// only. `decimals` is the currency's: 2, or 0 for whole units.
public enum MoneyInput {
    /// At most 999,999,999.99.
    public static let maxWholeDigits = 9
    private static let maxFractionDigits = 2

    /// True if `text` may stand in the field while the user types; "" and "12," are fine.
    public static func isAcceptable(_ text: String, decimals: Int = MoneyFormat.current.decimals) -> Bool {
        let separatorCount = text.filter(isSeparator).count
        let maxSeparators = decimals > 0 ? 1 : 0
        let wellFormed = separatorCount <= maxSeparators && text.allSatisfy { isDigit($0) || isSeparator($0) }
        let whole = text.prefix { !isSeparator($0) }
        let fraction = text.drop { !isSeparator($0) }.dropFirst()
        return wellFormed && whole.count <= maxWholeDigits && fraction.count <= min(decimals, maxFractionDigits)
    }

    /// The amount in `text`, in cents; nil when there is no amount yet ("", ",").
    public static func parseCents(_ text: String, decimals: Int = MoneyFormat.current.decimals) -> Int64? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.contains(where: isDigit), isAcceptable(trimmed, decimals: decimals) else { return nil }
        let wholeText = String(trimmed.prefix { !isSeparator($0) })
        var fractionText = String(trimmed.drop { !isSeparator($0) }.dropFirst())
        while fractionText.count < maxFractionDigits { fractionText += "0" }
        guard let whole = Int64(wholeText.isEmpty ? "0" : wholeText), let fraction = Int64(fractionText) else { return nil }
        return whole * Money.centsPerDollar + fraction
    }

    /// How the field shows `cents`: "25" for whole amounts, else "12.50" or "12,50" by locale. With
    /// `decimals` 0, whole units rounded half up: 1250 is "13".
    public static func format(_ cents: Int64, locale: Locale = .current, decimals: Int = MoneyFormat.current.decimals) -> String {
        let whole = cents / Money.centsPerDollar
        let fraction = cents % Money.centsPerDollar
        if decimals == 0 { return String(fraction * 2 >= Money.centsPerDollar ? whole + 1 : whole) }
        if fraction == 0 { return String(whole) }
        return "\(whole)\(decimalSeparator(locale))\(String(fraction).leftPadded(to: maxFractionDigits))"
    }

    /// ',' for comma-decimal locales, otherwise '.'. Both parse, whatever the locale.
    public static func decimalSeparator(_ locale: Locale = .current) -> Character {
        locale.decimalSeparator == "," ? "," : "."
    }

    private static func isSeparator(_ c: Character) -> Bool { c == "." || c == "," }
    private static func isDigit(_ c: Character) -> Bool { ("0"..."9").contains(c) }
}

extension String {
    /// The string with `pad` in front until it is `length` long (Kotlin's `padStart`).
    func leftPadded(to length: Int, with pad: Character = "0") -> String {
        count >= length ? self : String(repeating: pad, count: length - count) + self
    }
}
