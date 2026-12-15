import PokerPayoutKit
import SwiftUI

/// Currency (S25, Android's CurrencyScreen.kt, PP-114): how amounts show, each with an example. Only the
/// look changes: amounts stay as they were saved, so it can switch back at any time.
struct CurrencyScreen: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        VStack(spacing: 0) {
            PokerTopBar(title: "Currency", subtitle: "How amounts show", back: { store.toolsPath.removeLast() })
            ScrollView {
                VStack(alignment: .leading, spacing: PokerDimens.spacingMedium) {
                    VStack(spacing: 0) {
                        ForEach(Array(AppCurrency.allCases.enumerated()), id: \.element) { index, currency in
                            if index > 0 { PokerDivider() }
                            Button { store.currency = currency } label: {
                                HStack(alignment: .top, spacing: PokerDimens.spacingMedium) {
                                    let picked = store.currency == currency
                                    Image(systemName: picked ? "largecircle.fill.circle" : "circle")
                                        .font(.system(size: 22)).foregroundStyle(picked ? PokerColors.pokerGold : PokerColors.chalk)
                                        .padding(.top, 2)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(currencyName(currency)).font(PokerType.bodyLarge)
                                            .foregroundStyle(picked ? PokerColors.pokerGold : PokerColors.cardWhite)
                                        Text(currency.format(12_345_650)).font(PokerType.numberM).foregroundStyle(PokerColors.cardWhite)
                                        if currency == .none {
                                            Text("Plain numbers, for points or chips").font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                                        } else if !currency.hasCents {
                                            Text("Whole amounts, no cents").font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                                        }
                                    }
                                    Spacer()
                                }
                                .padding(.vertical, 10)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(store.currency == currency ? .isSelected : [])
                        }
                    }
                    .padding(.horizontal, PokerDimens.spacingDefault)
                    .padding(.vertical, 6)
                    .background(PokerColors.feltGreen, in: RoundedRectangle(cornerRadius: PokerDimens.cornerCard))
                    Text("Only the look changes. Amounts stay as they were saved, so you can switch back at any time. Payouts, share texts and the CSV export use the currency picked here.")
                        .font(PokerType.bodySmall).foregroundStyle(PokerColors.chalk)
                }
                .padding(.horizontal, PokerDimens.gutter)
                .padding(.bottom, 90)
            }
        }
        .background(PokerColors.pokerBlack)
        .toolbar(.hidden, for: .navigationBar)
    }
}
