// Ports core/utils/FormatUtils.kt.
import Foundation

/// Formatting for display. Amounts show in the currency the host picked (`MoneyFormat.current`), with
/// that currency's grouping and decimal mark, not the device locale's. Every money amount on screen goes
/// through `formatMoney` or `formatCents`; nothing else writes a symbol. Percentages use US symbols
/// ("2.5%"): the app's text is English.
public enum FormatUtils {
    /// A whole number of cents, cents always shown (where the currency has them): 123456 -> "$1,234.56".
    public static func formatCents(_ cents: Int64, currency: AppCurrency = MoneyFormat.current) -> String {
        currency.format(cents, alwaysCents: true)
    }

    /// A whole number of cents, cents only when there are some: 45000 -> "$450", 9550 -> "$95.50".
    public static func formatMoney(_ cents: Int64, currency: AppCurrency = MoneyFormat.current) -> String {
        currency.format(cents, alwaysCents: false)
    }

    /// A percentage (already in percent): 50.0 -> "50%", 33.333333 -> "33.33%". Up to two decimals,
    /// half up, as Java's `DecimalFormat("0.##")` does.
    public static func formatPercent(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 2
        formatter.roundingMode = .halfUp
        return (formatter.string(from: NSNumber(value: value)) ?? "\(value)") + "%"
    }
}
