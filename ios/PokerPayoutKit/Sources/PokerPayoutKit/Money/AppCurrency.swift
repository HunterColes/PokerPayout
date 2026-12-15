// Ports core/utils/AppCurrency.kt (SymbolPlacement, DigitStyle, AppCurrency, MoneyFormat).
import Foundation
import Synchronization

/// Holds a symbol to its number and the groups of a number together, so neither breaks across lines.
public let noBreakSpace: Character = "\u{00A0}"

/// Where an amount's symbol goes: "$5" (`.before`), "R$ 5" (`.beforeSpaced`) or "5 €" (`.afterSpaced`).
public enum SymbolPlacement: Sendable { case before, beforeSpaced, afterSpaced }

/// How a currency writes the number itself: the mark between groups of digits, the decimal mark, and
/// whether the groups after the first thousand go in twos (lakhs and crores).
public enum DigitStyle: Sendable {
    /// 1,234,567.50
    case point
    /// 1.234.567,50
    case comma
    /// 1 234 567,50, the groups held together by no-break spaces.
    case space
    /// 1’234’567.50
    case apostrophe
    /// 12,34,567.50
    case lakh

    public var groupSeparator: Character {
        switch self {
        case .point, .lakh: ","
        case .comma: "."
        case .space: noBreakSpace
        case .apostrophe: "’"
        }
    }

    public var decimalMark: Character {
        switch self {
        case .comma, .space: ","
        case .point, .apostrophe, .lakh: "."
        }
    }

    public var indianGroups: Bool { self == .lakh }
}

/// A currency the host can show amounts in. Only the display changes: amounts stay whole cents whatever
/// is picked, and the maths is the same in every currency. Each carries its own conventions, fixed here
/// rather than read from the phone's locale. A minus goes in front of everything: "-$10", "-10 €".
///
/// `decimals` is 0 for a currency whose cents nobody uses (the yen): amounts show in whole units,
/// rounded half up. `roundingScale` sizes the payout rounding steps (¥100, ¥500, ¥1,000 in yen).
/// `key` is what is saved; never rename one. The order is the Android enum's.
public enum AppCurrency: String, CaseIterable, Sendable {
    case dollar, euro, euroFirst = "euro_first", pound, rupee, real, krona, yen, yuan, franc, zloty, ruble
    /// Plain numbers ("1,234.50"), for a game played for points, or a currency not listed.
    case none

    public var key: String { rawValue }

    public var symbol: String {
        switch self {
        case .dollar: "$"
        case .euro, .euroFirst: "€"
        case .pound: "£"
        case .rupee: "₹"
        case .real: "R$"
        case .krona: "kr"
        case .yen, .yuan: "¥"
        case .franc: "CHF"
        case .zloty: "zł"
        case .ruble: "₽"
        case .none: ""
        }
    }

    public var placement: SymbolPlacement {
        switch self {
        case .euro, .krona, .zloty, .ruble: .afterSpaced
        case .real, .franc: .beforeSpaced
        default: .before
        }
    }

    public var digits: DigitStyle {
        switch self {
        case .euro, .real: .comma
        case .krona, .zloty, .ruble: .space
        case .rupee: .lakh
        case .franc: .apostrophe
        default: .point
        }
    }

    public var decimals: Int { self == .yen ? 0 : 2 }
    public var roundingScale: Int64 { self == .yen ? 100 : 1 }

    /// True when cents show and can be typed; false for the yen.
    public var hasCents: Bool { decimals > 0 }

    /// The symbol a money field shows before the amount, or nil.
    public var fieldPrefix: String? { !symbol.isEmpty && placement != .afterSpaced ? symbol : nil }

    /// The symbol a money field shows after the amount ("€"), or nil.
    public var fieldSuffix: String? { !symbol.isEmpty && placement == .afterSpaced ? symbol : nil }

    /// `cents` as this currency shows it: "$1,234.50", "1.234,50 €", "₹1,23,456.50", "¥1,235".
    /// `alwaysCents` false drops cents that are zero ("$450", "$95.50"). Exact for every `Int64`.
    public func format(_ cents: Int64, alwaysCents: Bool = false) -> String {
        let whole = (cents / Money.centsPerDollar).magnitude
        let fraction = (cents % Money.centsPerDollar).magnitude
        let units = !hasCents && fraction * 2 >= UInt64(Money.centsPerDollar) ? whole + 1 : whole
        let showFraction = hasCents && (alwaysCents || fraction != 0)
        let decimalPart = showFraction ? "\(digits.decimalMark)\(String(fraction).leftPadded(to: decimals))" : ""
        let number = group(units) + decimalPart
        let shownAsZero = hasCents ? cents == 0 : units == 0
        let sign = cents < 0 && !shownAsZero ? "-" : ""
        return sign + withSymbol(number)
    }

    private func withSymbol(_ number: String) -> String {
        if symbol.isEmpty { return number }
        switch placement {
        case .before: return symbol + number
        case .beforeSpaced: return "\(symbol)\(noBreakSpace)\(number)"
        case .afterSpaced: return "\(number)\(noBreakSpace)\(symbol)"
        }
    }

    /// "1,234,567", or in lakhs and crores "12,34,567": the last three digits, then threes (or twos).
    private func group(_ units: UInt64) -> String {
        let text = Array(String(units))
        guard text.count > 3 else { return String(text) }
        let size = digits.indianGroups ? 2 : 3
        var head = Array(text.dropLast(3))
        var groups: [String] = []
        while !head.isEmpty {
            groups.insert(String(head.suffix(size)), at: 0)
            head.removeLast(min(size, head.count))
        }
        let separator = String(digits.groupSeparator)
        return groups.joined(separator: separator) + separator + String(text.suffix(3))
    }

    /// What the app always showed, and what an install from before currencies keeps.
    public static let `default`: AppCurrency = .dollar

    /// The amount the picker shows each currency with: 123,456.50.
    public static let sampleCents: Int64 = 12_345_650

    /// The currency saved as `key`, or nil for none or one this version doesn't know.
    public static func byKey(_ key: String?) -> AppCurrency? { key.flatMap(AppCurrency.init(rawValue:)) }

    /// The phone's currency for a new install: its region's currency when the app has it, plain numbers
    /// (`.none`) when it doesn't, and the dollar for a locale with no region. The euro goes after the
    /// amount except in Irish and Maltese English and Irish, which write "€12.50".
    public static func forLocale(_ locale: Locale) -> AppCurrency {
        guard locale.region != nil, let code = locale.currency?.identifier else { return .default }
        let language = locale.language.languageCode?.identifier ?? ""
        if code == "EUR" && euroFirstLanguages.contains(language) { return .euroFirst }
        return byCode[code] ?? .none
    }

    private static let byCode: [String: AppCurrency] = {
        var map: [String: AppCurrency] = [
            "EUR": .euro, "GBP": .pound, "INR": .rupee, "BRL": .real, "JPY": .yen, "CNY": .yuan,
            "CHF": .franc, "PLN": .zloty, "RUB": .ruble,
        ]
        for code in ["USD", "CAD", "AUD", "NZD", "SGD", "HKD", "TWD", "MXN", "ARS", "CLP", "COP"] { map[code] = .dollar }
        for code in ["SEK", "NOK", "DKK", "ISK"] { map[code] = .krona }
        return map
    }()

    /// Languages that put the euro sign first, in the English style ("€12.50").
    private static let euroFirstLanguages: Set<String> = ["en", "ga", "mt"]
}

/// The currency every amount shows in. The app sets `current` when it starts and on each pick; until
/// then, as in tests, it is the dollar. Tests pick a currency for one task with `withCurrency`, so
/// tests running at once don't see each other's pick (Android used Compose state here).
public enum MoneyFormat {
    private static let picked = Mutex<AppCurrency>(.default)
    @TaskLocal static var override: AppCurrency?

    public static var current: AppCurrency {
        get { override ?? picked.withLock { $0 } }
        set { picked.withLock { $0 = newValue } }
    }

    /// Runs `body` with `currency` as the current one, for this task only.
    public static func withCurrency<T>(_ currency: AppCurrency, _ body: () throws -> T) rethrows -> T {
        try $override.withValue(currency, operation: body)
    }
}
