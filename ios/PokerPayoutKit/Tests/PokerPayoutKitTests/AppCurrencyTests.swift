// Ports core/src/test/.../utils/AppCurrencyTest.kt and FormatUtilsTest.kt.
import Foundation
import Testing
@testable import PokerPayoutKit

/// How each currency writes an amount: one row per currency, the same amounts in each (a big one, one
/// with cents, a whole one, a settle-up debt, zero). `_` stands for the no-break space.
@Suite struct AppCurrencyTests {
    private let alwaysCents: [AppCurrency: [String]] = [
        .dollar: ["$1,234,567.89", "$12.50", "$450.00", "-$47.25", "$0.00"],
        .euro: ["1.234.567,89_€", "12,50_€", "450,00_€", "-47,25_€", "0,00_€"],
        .euroFirst: ["€1,234,567.89", "€12.50", "€450.00", "-€47.25", "€0.00"],
        .pound: ["£1,234,567.89", "£12.50", "£450.00", "-£47.25", "£0.00"],
        .rupee: ["₹12,34,567.89", "₹12.50", "₹450.00", "-₹47.25", "₹0.00"],
        .real: ["R$_1.234.567,89", "R$_12,50", "R$_450,00", "-R$_47,25", "R$_0,00"],
        .krona: ["1_234_567,89_kr", "12,50_kr", "450,00_kr", "-47,25_kr", "0,00_kr"],
        .yen: ["¥1,234,568", "¥13", "¥450", "-¥47", "¥0"],
        .yuan: ["¥1,234,567.89", "¥12.50", "¥450.00", "-¥47.25", "¥0.00"],
        .franc: ["CHF_1’234’567.89", "CHF_12.50", "CHF_450.00", "-CHF_47.25", "CHF_0.00"],
        .zloty: ["1_234_567,89_zł", "12,50_zł", "450,00_zł", "-47,25_zł", "0,00_zł"],
        .ruble: ["1_234_567,89_₽", "12,50_₽", "450,00_₽", "-47,25_₽", "0,00_₽"],
        .none: ["1,234,567.89", "12.50", "450.00", "-47.25", "0.00"],
    ]

    private let centsWhenAny: [AppCurrency: [String]] = [
        .dollar: ["$1,234,567.89", "$12.50", "$450", "-$47.25", "$0"],
        .euro: ["1.234.567,89_€", "12,50_€", "450_€", "-47,25_€", "0_€"],
        .euroFirst: ["€1,234,567.89", "€12.50", "€450", "-€47.25", "€0"],
        .pound: ["£1,234,567.89", "£12.50", "£450", "-£47.25", "£0"],
        .rupee: ["₹12,34,567.89", "₹12.50", "₹450", "-₹47.25", "₹0"],
        .real: ["R$_1.234.567,89", "R$_12,50", "R$_450", "-R$_47,25", "R$_0"],
        .krona: ["1_234_567,89_kr", "12,50_kr", "450_kr", "-47,25_kr", "0_kr"],
        .yen: ["¥1,234,568", "¥13", "¥450", "-¥47", "¥0"],
        .yuan: ["¥1,234,567.89", "¥12.50", "¥450", "-¥47.25", "¥0"],
        .franc: ["CHF_1’234’567.89", "CHF_12.50", "CHF_450", "-CHF_47.25", "CHF_0"],
        .zloty: ["1_234_567,89_zł", "12,50_zł", "450_zł", "-47,25_zł", "0_zł"],
        .ruble: ["1_234_567,89_₽", "12,50_₽", "450_₽", "-47,25_₽", "0_₽"],
        .none: ["1,234,567.89", "12.50", "450", "-47.25", "0"],
    ]

    private let amounts: [Int64] = [123_456_789, 1_250, 45_000, -4_725, 0]

    private func readable(_ text: String) -> String { text.replacingOccurrences(of: "\u{00A0}", with: "_") }

    @Test func everyCurrencyIsInBothTables() {
        #expect(Set(alwaysCents.keys) == Set(AppCurrency.allCases))
        #expect(Set(centsWhenAny.keys) == Set(AppCurrency.allCases))
    }

    @Test func eachCurrencyWritesAmountsItsOwnWayCentsAlways() {
        for (currency, expected) in alwaysCents {
            #expect(amounts.map { readable(currency.format($0, alwaysCents: true)) } == expected, "\(currency)")
            #expect(amounts.map { readable(FormatUtils.formatCents($0, currency: currency)) } == expected, "\(currency)")
        }
    }

    @Test func eachCurrencyWritesAmountsItsOwnWayCentsOnlyWhenThereAreSome() {
        for (currency, expected) in centsWhenAny {
            #expect(amounts.map { readable(currency.format($0)) } == expected, "\(currency)")
            #expect(amounts.map { readable(FormatUtils.formatMoney($0, currency: currency)) } == expected, "\(currency)")
        }
    }

    @Test func aSymbolIsHeldToItsNumber() {
        for currency in AppCurrency.allCases {
            let text = currency.format(123_456_789)
            #expect(!text.contains(" "), "\(currency): '\(text)' has a breaking space")
        }
    }

    @Test func lakhsAndCroresInRupees() {
        #expect(AppCurrency.rupee.format(99_900) == "₹999")
        #expect(AppCurrency.rupee.format(100_000) == "₹1,000")
        #expect(AppCurrency.rupee.format(9_999_900) == "₹99,999")
        #expect(AppCurrency.rupee.format(10_000_000) == "₹1,00,000")
        #expect(AppCurrency.rupee.format(1_000_000_000) == "₹1,00,00,000")
    }

    @Test func yenRoundHalfUpAndADebtThatRoundsToNothingHasNoMinus() {
        #expect(AppCurrency.yen.format(250) == "¥3")
        #expect(AppCurrency.yen.format(249) == "¥2")
        #expect(AppCurrency.yen.format(-250) == "-¥3")
        #expect(AppCurrency.yen.format(-249) == "-¥2")
        #expect(AppCurrency.yen.format(-49) == "¥0")
        #expect(AppCurrency.yen.format(50) == "¥1")
        #expect(AppCurrency.yen.format(49) == "¥0")
    }

    @Test func aCentOfDebtKeepsItsMinusWhereCentsShow() {
        #expect(AppCurrency.dollar.format(-1) == "-$0.01")
        #expect(AppCurrency.euro.format(-1) == "-0,01\u{00A0}€")
        #expect(AppCurrency.none.format(-1) == "-0.01")
    }

    @Test func theLargestAndSmallestAmountsAreExact() {
        #expect(AppCurrency.dollar.format(.max) == "$92,233,720,368,547,758.07")
        #expect(AppCurrency.dollar.format(.min) == "-$92,233,720,368,547,758.08")
        #expect(AppCurrency.rupee.format(.max) == "₹92,23,37,20,36,85,47,758.07")
        #expect(AppCurrency.yen.format(.max) == "¥92,233,720,368,547,758")
        #expect(AppCurrency.yen.format(.min) == "-¥92,233,720,368,547,758")
    }

    @Test func theFormatterReadsThePickedCurrencyTheDollarUntilOneIsPicked() {
        #expect(MoneyFormat.current == .dollar)
        #expect(FormatUtils.formatMoney(45_000) == "$450")
    }

    @Test func moneyFieldsPutTheSymbolWhereTheCurrencyDoes() {
        #expect(AppCurrency.dollar.fieldPrefix == "$")
        #expect(AppCurrency.dollar.fieldSuffix == nil)
        #expect(AppCurrency.real.fieldPrefix == "R$")
        #expect(AppCurrency.euro.fieldPrefix == nil)
        #expect(AppCurrency.euro.fieldSuffix == "€")
        #expect(AppCurrency.krona.fieldSuffix == "kr")
        #expect(AppCurrency.none.fieldPrefix == nil)
        #expect(AppCurrency.none.fieldSuffix == nil)
    }

    @Test func savedKeysAreUniqueAndEachReadsBack() {
        let keys = AppCurrency.allCases.map(\.key)
        #expect(Set(keys).count == keys.count)
        for currency in AppCurrency.allCases { #expect(AppCurrency.byKey(currency.key) == currency) }
        #expect(AppCurrency.byKey(nil) == nil)
        #expect(AppCurrency.byKey("doubloon") == nil)
    }

    @Test func savedKeysNeverChange() {
        #expect(AppCurrency.allCases.map(\.key) == [
            "dollar", "euro", "euro_first", "pound", "rupee", "real", "krona",
            "yen", "yuan", "franc", "zloty", "ruble", "none",
        ])
    }

    @Test func aNewInstallFollowsThePhonesCountry() {
        let cases: [(String, AppCurrency)] = [
            ("en_US", .dollar), ("en_CA", .dollar), ("es_MX", .dollar), ("en_AU", .dollar),
            ("de_DE", .euro), ("it_IT", .euro), ("fr_FR", .euro), ("nl_NL", .euro),
            ("en_IE", .euroFirst), ("en_GB", .pound), ("en_IN", .rupee), ("hi_IN", .rupee),
            ("pt_BR", .real), ("sv_SE", .krona), ("nb_NO", .krona), ("da_DK", .krona),
            ("ja_JP", .yen), ("zh_CN", .yuan), ("de_CH", .franc), ("pl_PL", .zloty), ("ru_RU", .ruble),
            ("id_ID", .none), // rupiah: not in the list, so plain numbers rather than a wrong sign
            ("tr_TR", .none),
            ("en", .dollar), // no country: the dollar the app always showed
        ]
        for (identifier, currency) in cases {
            #expect(AppCurrency.forLocale(Locale(identifier: identifier)) == currency, "\(identifier)")
        }
    }

    @Test func thePickersSampleShowsEachCurrencysGrouping() {
        #expect(AppCurrency.dollar.format(AppCurrency.sampleCents, alwaysCents: true) == "$123,456.50")
        #expect(AppCurrency.rupee.format(AppCurrency.sampleCents, alwaysCents: true) == "₹1,23,456.50")
        #expect(AppCurrency.yen.format(AppCurrency.sampleCents, alwaysCents: true) == "¥123,457")
    }
}

@Suite struct FormatUtilsTests {
    @Test func formatCents() {
        #expect(FormatUtils.formatCents(10_000) == "$100.00")
        #expect(FormatUtils.formatCents(2_550) == "$25.50")
        #expect(FormatUtils.formatCents(0) == "$0.00")
        #expect(FormatUtils.formatCents(25) == "$0.25")
        #expect(FormatUtils.formatCents(123_456) == "$1,234.56")
        #expect(FormatUtils.formatCents(100_000_000) == "$1,000,000.00")
    }

    @Test func formatMoneyShowsCentsOnlyWhenThereAreSome() {
        #expect(FormatUtils.formatMoney(45_000) == "$450")
        #expect(FormatUtils.formatMoney(9_550) == "$95.50")
        #expect(FormatUtils.formatMoney(-1_000) == "-$10")
        #expect(FormatUtils.formatMoney(0) == "$0")
    }

    @Test func formatMoneyUsesTheCurrencyAskedForOrTheOnePicked() {
        #expect(FormatUtils.formatMoney(45_000, currency: .euro) == "450\u{00A0}€")
        #expect(FormatUtils.formatMoney(9_550, currency: .yen) == "¥96")
        MoneyFormat.withCurrency(.pound) {
            #expect(FormatUtils.formatMoney(9_550) == "£95.50")
            #expect(FormatUtils.formatCents(9_550) == "£95.50")
        }
        #expect(FormatUtils.formatMoney(9_550) == "$95.50")
    }

    @Test func formatPercent() {
        #expect(FormatUtils.formatPercent(50.0) == "50%")
        #expect(FormatUtils.formatPercent(33.333333) == "33.33%")
        #expect(FormatUtils.formatPercent(25.25) == "25.25%")
        #expect(FormatUtils.formatPercent(0.0) == "0%")
        #expect(FormatUtils.formatPercent(100.0) == "100%")
        #expect(FormatUtils.formatPercent(0.5) == "0.5%")
    }
}
