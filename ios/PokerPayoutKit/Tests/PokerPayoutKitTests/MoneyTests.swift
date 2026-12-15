// Ports core/src/test/.../utils/MoneyTest.kt and property/MoneyPropertiesTest.kt.
import Foundation
import Testing
@testable import PokerPayoutKit

private let us = Locale(identifier: "en_US")
private let germany = Locale(identifier: "de_DE")
private let france = Locale(identifier: "fr_FR")
private let uk = Locale(identifier: "en_GB")
private let japan = Locale(identifier: "ja_JP")

@Suite struct MoneyTests {
    // ---- dollars and legacy Floats to cents

    @Test func dollarsConvertToTheNearestCentHalfUp() {
        #expect(Money.centsOf(12.5) == 1250)
        #expect(Money.centsOf(12.345) == 1235)
        #expect(Money.centsOf(0.005) == 1)
        #expect(Money.centsOf(123456.78) == 12345678)
        #expect(Money.centsOf(.nan) == 0)
    }

    @Test func legacyFloatAmountsBelow131072DollarsComeBackToTheExactCent() {
        #expect(Money.centsOfLegacyFloat(12.5) == 1250)
        #expect(Money.centsOfLegacyFloat(0.1) == 10)
        #expect(Money.centsOfLegacyFloat(33.33) == 3333)
        #expect(Money.centsOfLegacyFloat(99999.99) == 9999999)
        #expect(Money.centsOfLegacyFloat(123456.78) == 12345678) // stored as 123456.78125
        for cents in Int64(0)...100_000 {
            #expect(Money.centsOfLegacyFloat(Float(Double(cents) / 100.0)) == cents, "for \(cents) cents")
        }
    }

    // ---- what money fields accept

    @Test func typing1250KeystrokeByKeystrokeIsAccepted() {
        for text in ["1", "12", "12.", "12.5", "12.50", "12,", "12,5", "12,50", ",5", ""] {
            #expect(MoneyInput.isAcceptable(text), "'\(text)'")
        }
    }

    @Test func groupingSignsLettersASecondSeparatorAndAThirdDecimalAreRejected() {
        for text in ["1,234.56", "1.234,56", "-5", "+5", "12a", "1 000", "12.505", "12,505", "1.2.3", "1234567890"] {
            #expect(!MoneyInput.isAcceptable(text), "'\(text)'")
        }
    }

    @Test func parsingReadsCommaAndDotDecimalsTheSame() {
        #expect(MoneyInput.parseCents("12,50") == 1250)
        #expect(MoneyInput.parseCents("12.50") == 1250)
        #expect(MoneyInput.parseCents("12,5") == 1250)
        #expect(MoneyInput.parseCents("12,") == 1200)
        #expect(MoneyInput.parseCents(",5") == 50)
        #expect(MoneyInput.parseCents("25") == 2500)
        #expect(MoneyInput.parseCents("999999999,99") == 99_999_999_999)
    }

    @Test func anEmptyOrSeparatorOnlyFieldHasNoAmountYet() {
        #expect(MoneyInput.parseCents("") == nil)
        #expect(MoneyInput.parseCents(" ") == nil)
        #expect(MoneyInput.parseCents(",") == nil)
        #expect(MoneyInput.parseCents(".") == nil)
        #expect(MoneyInput.parseCents("1.234,5") == nil)
    }

    @Test func fieldsShowTheLocalesDecimalSeparatorAndParseBack() {
        #expect(MoneyInput.format(1250, locale: us) == "12.50")
        #expect(MoneyInput.format(1250, locale: germany) == "12,50")
        #expect(MoneyInput.format(1250, locale: france) == "12,50")
        #expect(MoneyInput.format(2500, locale: germany) == "25")
        #expect(MoneyInput.format(5, locale: france) == "0,05")
        for locale in [us, germany, france] {
            for cents: Int64 in [0, 1, 10, 99, 100, 1250, 123456, 99_999_999_999] {
                #expect(MoneyInput.parseCents(MoneyInput.format(cents, locale: locale)) == cents, "\(cents) in \(locale.identifier)")
            }
        }
        #expect(MoneyInput.decimalSeparator(germany) == ",")
        #expect(MoneyInput.decimalSeparator(uk) == ".")
    }

    // ---- display

    @Test func amountsDisplayAsDollarsWithUSGrouping() {
        #expect(FormatUtils.formatCents(123456) == "$1,234.56")
        #expect(FormatUtils.formatCents(-1050) == "-$10.50")
        #expect(FormatUtils.formatCents(5) == "$0.05")
        #expect(FormatUtils.formatCents(100_000_000) == "$1,000,000.00")
        #expect(FormatUtils.formatPercent(33.333333) == "33.33%")
        #expect(FormatUtils.formatPercent(12.5) == "12.5%")
    }

    @Test func negativeCurrencyHasTheSignBeforeTheDollarSign() {
        #expect(FormatUtils.formatCents(-1050) == "-$10.50")
        #expect(FormatUtils.formatCents(-1) == "-$0.01")
        #expect(FormatUtils.formatCents(0) == "$0.00")
        #expect(FormatUtils.formatMoney(-1000) == "-$10")
    }

    // ---- money fields in a currency without cents (the yen)

    @Test func inYenAFieldTakesWholeNumbersOnly() {
        for text in ["", "1", "12", "3000", "999999999"] { #expect(MoneyInput.isAcceptable(text, decimals: 0), "'\(text)'") }
        for text in ["12.", "12,", "12.5", ",5", "1,000", "1234567890", "-5"] {
            #expect(!MoneyInput.isAcceptable(text, decimals: 0), "'\(text)'")
        }
        #expect(MoneyInput.parseCents("3000", decimals: 0) == 300_000)
        #expect(MoneyInput.parseCents("12.50", decimals: 0) == nil)
        #expect(MoneyInput.parseCents("", decimals: 0) == nil)
    }

    @Test func inYenAFieldShowsWholeYenRoundedHalfUpAndParsesBack() {
        #expect(MoneyInput.format(300_000, locale: japan, decimals: 0) == "3000")
        #expect(MoneyInput.format(1_250, locale: japan, decimals: 0) == "13")
        #expect(MoneyInput.format(1_249, locale: japan, decimals: 0) == "12")
        #expect(MoneyInput.format(0, locale: japan, decimals: 0) == "0")
        for cents: Int64 in [0, 100, 300_000, 99_999_999_900] {
            let shown = MoneyInput.format(cents, locale: japan, decimals: 0)
            #expect(MoneyInput.parseCents(shown, decimals: 0) == cents, "\(cents)")
        }
    }

    @Test func fieldsFollowThePickedCurrencysCentsByDefault() {
        MoneyFormat.withCurrency(.yen) {
            #expect(!MoneyInput.isAcceptable("12.5"))
            #expect(MoneyInput.format(1_250, locale: us) == "13")
            #expect(MoneyInput.parseCents("12") == 1_200)
        }
        MoneyFormat.withCurrency(.euro) {
            #expect(MoneyInput.isAcceptable("12,5"))
            #expect(MoneyInput.format(1_250, locale: germany) == "12,50")
            #expect(MoneyInput.parseCents("12,50") == 1_250)
        }
    }
}

/// Money at the edges of the app, as properties over seeded draws.
@Suite struct MoneyPropertyTests {
    private static let maxFieldCents = Int64(String(repeating: "9", count: MoneyInput.maxWholeDigits))! * Money.centsPerDollar + 99

    @Test func whatAMoneyFieldShowsTypesBackKeyByKeyInEveryLocale() {
        var random = SeededRandom(seed: 2026_1008_31)
        let locales = Locale.availableIdentifiers.map(Locale.init(identifier:))
        let below: [Int64] = [100, 10_000, 1_000_000, Self.maxFieldCents + 1]
        for _ in 0..<5_000 {
            let cents = Int64.random(in: 0...Self.maxFieldCents, using: &random) % below.randomElement(using: &random)!
            let locale = locales.randomElement(using: &random)!
            let shown = MoneyInput.format(cents, locale: locale)
            #expect(MoneyInput.parseCents(shown) == cents, "\(cents) shows as \"\(shown)\" in \(locale.identifier)")
            for typed in 1...shown.count {
                let prefix = String(shown.prefix(typed))
                #expect(MoneyInput.isAcceptable(prefix), "typing \"\(shown)\" in \(locale.identifier) is refused at \"\(prefix)\"")
            }
        }
    }

    @Test func nothingTypedMakesTheParserReadMoreThanTheFieldAllows() {
        var random = SeededRandom(seed: 2026_1008_32)
        let keys: [Character] = [
            "0", "1", "2", "5", "9", ".", ",", " ", "-", "+", "'", "e", "E", "$",
            "\u{00a0}", "\u{066b}", "\u{0663}", "\u{ff13}", "\u{0967}",
        ]
        for _ in 0..<10_000 {
            let text = String((0..<Int.random(in: 0...14, using: &random)).map { _ in keys.randomElement(using: &random)! })
            let cents = MoneyInput.parseCents(text)
            #expect(cents == nil || (0...Self.maxFieldCents).contains(cents!), "\"\(text)\" reads as \(String(describing: cents))")
            if MoneyInput.isAcceptable(text) && text.contains(where: { ("0"..."9").contains($0) }) {
                #expect(cents != nil, "\"\(text)\" may stand in the field but reads as no amount")
            }
        }
    }

    @Test func theAmountsOnScreenReadBackToTheExactCents() throws {
        var random = SeededRandom(seed: 2026_1008_33)
        let pattern = try Regex(#"^-?\$\d{1,3}(,\d{3})*\.\d{2}$"#)
        func cents(in shown: String) -> Int64? {
            let plain = shown.replacingOccurrences(of: "$", with: "").replacingOccurrences(of: ",", with: "")
            let negative = plain.hasPrefix("-")
            let parts = plain.drop { $0 == "-" }.split(separator: ".", omittingEmptySubsequences: false)
            guard let whole = Int64(parts[0]) else { return nil }
            let fraction = parts.count > 1 ? Int64(String(parts[1]).padding(toLength: 2, withPad: "0", startingAt: 0))! : 0
            return (whole * 100 + fraction) * (negative ? -1 : 1)
        }
        for _ in 0..<5_000 {
            let amount = Int64.random(in: -1_000_000_000_000_000...1_000_000_000_000_000, using: &random)
            let shown = FormatUtils.formatCents(amount)
            #expect(shown.wholeMatch(of: pattern) != nil, "\(amount) shows as \"\(shown)\"")
            #expect(cents(in: shown) == amount, "\(amount) shows as \"\(shown)\"")
            let short = FormatUtils.formatMoney(amount)
            #expect(cents(in: short) == amount, "\(amount) shows as \"\(short)\"")
        }
    }

    @Test func amountsSavedAsFloatsComeBackToTheExactCentBelow131072Dollars() {
        var random = SeededRandom(seed: 2026_1008_34)
        for _ in 0..<10_000 {
            let cents = Int64.random(in: 0..<13_107_200, using: &random)
            // What v1.1 stored: the amount typed, parsed to a Float
            let stored = Float("\(cents / 100).\(String(cents % 100).leftPadded(to: 2))")!
            #expect(Money.centsOfLegacyFloat(stored) == cents, "\(cents) stored as \(stored)")
        }
    }
}
